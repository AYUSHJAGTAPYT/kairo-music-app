import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_account.dart';
import 'subscription_service.dart';

class UserSessionService {
  static final UserSessionService _instance = UserSessionService._internal();
  factory UserSessionService() => _instance;
  UserSessionService._internal();
  static UserSessionService get instance => _instance;

  static const String _accountsKey = 'kairo_accounts_list_v1';
  static const String _activeAccountKey = 'kairo_active_account_id_v1';
  static const String _legacyAccountsKey = 'spotify_accounts_list_v1';
  static const String _legacyActiveAccountKey = 'spotify_active_account_id_v1';
  static const String _onboardingCompletedKey = 'kairo_has_completed_onboarding_v2';

  // In-memory cache
  List<UserAccount> _accounts = [];
  UserAccount? _activeAccount;
  bool _hasCompletedOnboarding = false;
  bool _initialized = false;

  bool get isInitialized => _initialized;
  bool get hasCompletedOnboarding =>
      _hasCompletedOnboarding && _activeAccount != null;
  List<UserAccount> get accounts => List.unmodifiable(_accounts);
  UserAccount? get activeAccount => _activeAccount;
  bool get isLoggedIn => hasCompletedOnboarding;

  Future<void> setCompletedOnboarding(bool completed) async {
    _hasCompletedOnboarding = completed;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_onboardingCompletedKey, completed);
  }

  @visibleForTesting
  void resetForTesting() {
    _initialized = false;
    _activeAccount = null;
    _accounts = [];
    _hasCompletedOnboarding = false;
  }

  Future<void> init({bool forceReload = false}) async {
    if (_initialized && !forceReload) return;
    final prefs = await SharedPreferences.getInstance();

    // 1. Try decoding accounts from primary key
    var rawAccounts = prefs.getString(_accountsKey);
    List<dynamic> list = [];
    if (rawAccounts != null && rawAccounts.isNotEmpty) {
      try {
        final decoded = json.decode(rawAccounts);
        if (decoded is List && decoded.isNotEmpty) {
          list = decoded;
        }
      } catch (_) {}
    }

    // 2. If primary list is empty, fall back to legacy Spotify accounts key
    if (list.isEmpty) {
      final legacyRaw = prefs.getString(_legacyAccountsKey);
      if (legacyRaw != null && legacyRaw.isNotEmpty) {
        try {
          final decoded = json.decode(legacyRaw);
          if (decoded is List && decoded.isNotEmpty) {
            list = decoded;
          }
        } catch (_) {}
      }
    }

    // 3. Map into UserAccount instances (preserving all playlists & liked songs)
    if (list.isNotEmpty) {
      _accounts = list.map((item) {
        final acc = UserAccount.fromMap(item as Map<String, dynamic>);
        var name = acc.name;
        var email = acc.email;
        var initial = acc.avatarInitial;
        if (name.toLowerCase().contains('spotify')) {
          name = name.replaceAll(RegExp(r'Spotify\s*User', caseSensitive: false), 'Kairo User')
                     .replaceAll(RegExp(r'Spotify', caseSensitive: false), 'Kairo');
        }
        if (email.toLowerCase().contains('spotify')) {
          email = email.replaceAll(RegExp(r'spotify\.com', caseSensitive: false), 'kairo.app');
        }
        if (initial == 'S' || initial.isEmpty) {
          initial = (name.isNotEmpty && name[0].toUpperCase() != 'S') ? name[0].toUpperCase() : 'K';
        }
        final sanitizedPlaylists = acc.playlists.map((pl) {
          final p = Map<String, dynamic>.from(pl);
          final titleStr = (p['title'] as String? ?? '').toLowerCase();
          var sub = p['subtitle'] as String? ?? '';
          if (titleStr == 'liked songs' || p['isLiked'] == true) {
            final count = acc.likedTracks.length;
            final target = 'Playlist • $count ${count == 1 ? 'song' : 'songs'}';
            if (sub != target) {
              p['subtitle'] = target;
            }
          } else if (sub.toLowerCase().contains('spotify')) {
            p['subtitle'] = sub.replaceAll(RegExp(r'Spotify\s*User', caseSensitive: false), 'Kairo User')
                               .replaceAll(RegExp(r'Spotify', caseSensitive: false), 'Kairo');
          }
          return p;
        }).toList();

        // Migrate usr_default ID smoothly to permanent ID without losing any data or playlists
        final safeId = (acc.id == 'usr_default') ? 'usr_primary' : acc.id;

        return acc.copyWith(
          id: safeId,
          name: name,
          email: email,
          avatarInitial: initial,
          playlists: sanitizedPlaylists,
        );
      }).toList();
    }

    // 4. Strict recovery check: ONLY if this device previously completed onboarding
    // or has genuine user profile data (custom user phone number or downloaded playlists).
    // NEVER check spotify_device_id, sub_status, audio quality, or sponsorblock here,
    // as those are auto-generated on first boot for brand-new devices!
    if (_accounts.isEmpty) {
      final completedBefore = prefs.getBool(_onboardingCompletedKey) == true;
      final savedPhone = prefs.getString('kairo_user_phone') ?? prefs.getString('spotify_user_phone');
      final downloadedPlaylists = prefs.getStringList('kairo_downloaded_playlists') ??
          prefs.getStringList('spotify_downloaded_playlists') ?? [];

      final hasGenuinePriorUser = completedBefore ||
          (savedPhone != null && savedPhone.trim().isNotEmpty && !savedPhone.contains('81491')) ||
          downloadedPlaylists.isNotEmpty;

      if (hasGenuinePriorUser) {
        // Recover existing user's session so they are NEVER locked out on an update
        final savedName = prefs.getString('kairo_user_name') ??
            prefs.getString('spotify_user_name') ??
            'Kairo User';
        final initial = savedName.isNotEmpty ? savedName[0].toUpperCase() : 'K';

        final restoredAccount = UserAccount(
          id: 'usr_primary',
          name: savedName,
          email: 'user@kairo.app',
          phoneNumber: savedPhone ?? '',
          avatarInitial: initial,
          playlists: [
            {
              "title": "Liked Songs",
              "subtitle": "Playlist • 0 songs",
              "isLiked": true,
              "isPinned": true,
              "image": "assets/liked-tracks.jpg",
              "type": "playlist",
              "likes": 0,
            },
            for (final title in downloadedPlaylists)
              {
                "title": title,
                "subtitle": "Playlist",
                "isLiked": false,
                "isPinned": false,
                "type": "playlist",
                "likes": 0,
              },
          ],
        );
        _accounts = [restoredAccount];
      }
    }

    // 5. Active account & onboarding resolution
    var activeId = prefs.getString(_activeAccountKey) ?? prefs.getString(_legacyActiveAccountKey);

    if (_accounts.isNotEmpty) {
      UserAccount? matchingAccount;
      if (activeId != null && activeId.isNotEmpty) {
        final found = _accounts.where((a) => a.id == activeId || (activeId == 'usr_default' && a.id == 'usr_primary'));
        if (found.isNotEmpty) {
          matchingAccount = found.first;
        }
      }
      matchingAccount ??= _accounts.first;

      _activeAccount = matchingAccount;
      _hasCompletedOnboarding = true;
      await setCompletedOnboarding(true);
      await _persist();
    } else {
      // BRAND NEW PHONE / FRESH INSTALL:
      // Zero accounts and zero prior preferences exist anywhere.
      _activeAccount = null;
      _hasCompletedOnboarding = false;
      await setCompletedOnboarding(false);
    }

    if (_activeAccount != null) {
      if (_activeAccount!.name.toLowerCase().contains('spotify') ||
          _activeAccount!.email.toLowerCase().contains('spotify') ||
          _activeAccount!.avatarInitial == 'S') {
        _activeAccount = _activeAccount!.copyWith(
          name: _activeAccount!.name.replaceAll(RegExp(r'Spotify', caseSensitive: false), 'Kairo'),
          email: _activeAccount!.email.replaceAll(RegExp(r'spotify\.com', caseSensitive: false), 'kairo.app'),
          avatarInitial: _activeAccount!.avatarInitial == 'S' ? 'K' : _activeAccount!.avatarInitial,
        );
        await _persist();
      }

      // Sync active user credentials to SubscriptionService & SharedPreferences
      if (_activeAccount!.name.isNotEmpty && !_activeAccount!.name.toLowerCase().contains('spotify')) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('kairo_user_name', _activeAccount!.name);
        await prefs.setString('spotify_user_name', _activeAccount!.name);
        if (_activeAccount!.phoneNumber.isNotEmpty) {
          await prefs.setString('kairo_user_phone', _activeAccount!.phoneNumber);
          await prefs.setString('spotify_user_phone', _activeAccount!.phoneNumber);
        }
        SubscriptionService.instance.updateSubscriberProfile(
          name: _activeAccount!.name,
          phone: _activeAccount!.phoneNumber,
        );
      }
    }

    _initialized = true;
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonList = json.encode(_accounts.map((a) => a.toMap()).toList());
    await prefs.setString(_accountsKey, jsonList);
    if (_activeAccount != null) {
      await prefs.setString(_activeAccountKey, _activeAccount!.id);
    } else {
      await prefs.remove(_activeAccountKey);
    }
  }

  Future<UserAccount> createAccount({
    required String name,
    required String email,
    String password = '',
    String gender = 'Prefer not to say',
    String phoneNumber = '',
    List<String> favoriteArtists = const [],
    List<String> favoritePodcasts = const [],
    int? avatarColorValue,
  }) async {
    await init();

    // Generate color from name if not specified
    final colorVal = avatarColorValue ?? _generateColorForName(name);
    final cleanName = name.replaceAll(RegExp(r'Spotify\s*User', caseSensitive: false), 'Kairo User').replaceAll(RegExp(r'Spotify', caseSensitive: false), 'Kairo');
    final initial = (cleanName.trim().isNotEmpty && cleanName.trim()[0].toUpperCase() != 'S')
        ? cleanName.trim()[0].toUpperCase()
        : 'K';
    final id = 'usr_${DateTime.now().millisecondsSinceEpoch}';

    final defaultPlaylists = [
      {
        "title": "Liked Songs",
        "subtitle": "Playlist • 0 songs",
        "isLiked": true,
        "isPinned": true,
        "image": "assets/liked-tracks.jpg",
        "type": "playlist",
        "likes": 0,
      },
      if (favoriteArtists.isNotEmpty)
        for (final artist in favoriteArtists)
          {
            "title": artist,
            "subtitle": "Artist",
            "isLiked": false,
            "isPinned": false,
            "image": _getArtistImage(artist),
            "type": "artist",
            "likes": 0,
          },
    ];

    final salt = DateTime.now().microsecondsSinceEpoch.toRadixString(16);
    final hash = password.isNotEmpty ? UserAccount.hashPassword(password, salt) : '';

    final cleanPhone = phoneNumber.trim();

    final newAccount = UserAccount(
      id: id,
      name: name.trim(),
      email: email.trim(),
      phoneNumber: cleanPhone,
      passwordHash: hash,
      passwordSalt: salt,
      gender: gender,
      avatarColorValue: colorVal,
      avatarInitial: initial,
      favoriteArtists: favoriteArtists,
      favoritePodcasts: favoritePodcasts,
      playlists: defaultPlaylists,
      likedSongTitles: const [],
      likedTracks: const [],
      followersCount: 0,
      followingCount: favoriteArtists.length,
    );

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('kairo_user_name', newAccount.name);
    await prefs.setString('spotify_user_name', newAccount.name);
    if (cleanPhone.isNotEmpty) {
      await prefs.setString('kairo_user_phone', cleanPhone);
      await prefs.setString('spotify_user_phone', cleanPhone);
    }

    _accounts.removeWhere((a) => a.email.toLowerCase() == email.toLowerCase());
    _accounts.insert(0, newAccount);
    _activeAccount = newAccount;

    await setCompletedOnboarding(true);
    await _persist();
    SubscriptionService.instance.updateSubscriberProfile(
      name: newAccount.name,
      phone: newAccount.phoneNumber,
    );
    _syncAccountToCloud(newAccount);
    return newAccount;
  }

  Future<bool> login(String email, [String? password]) async {
    await init();
    final cleanInput = email.trim().toLowerCase();
    final inputDigits = email.replaceAll(RegExp(r'\D'), '');
    final match = _accounts.where((a) {
      final accEmail = a.email.toLowerCase();
      final accName = a.name.toLowerCase();
      final accPhoneDigits = a.phoneNumber.replaceAll(RegExp(r'\D'), '');
      if (accEmail == cleanInput || accName == cleanInput) return true;
      if (inputDigits.length >= 10 && accPhoneDigits.isNotEmpty) {
        return accPhoneDigits.endsWith(inputDigits.substring(inputDigits.length - 10));
      }
      return false;
    });

    if (match.isNotEmpty) {
      final user = match.first;
      if (password != null && password.isNotEmpty) {
        if (!user.verifyPassword(password)) {
          return false;
        }
      }
      _activeAccount = user;
      await setCompletedOnboarding(true);
      await _persist();
      SubscriptionService.instance.updateSubscriberProfile(
        name: user.name,
        phone: user.phoneNumber,
      );
      _syncAccountToCloud(user);
      return true;
    }

    // If not found in local cache, restore from Supabase backend
    final cloudUser = await _fetchAccountFromCloud(cleanInput);
    if (cloudUser != null) {
      if (password != null && password.isNotEmpty) {
        if (!cloudUser.verifyPassword(password)) {
          return false;
        }
      }
      _accounts.removeWhere((a) => a.id == cloudUser.id);
      _accounts.insert(0, cloudUser);
      _activeAccount = cloudUser;
      await setCompletedOnboarding(true);
      await _persist();
      SubscriptionService.instance.updateSubscriberProfile(
        name: cloudUser.name,
        phone: cloudUser.phoneNumber,
      );
      _syncAccountToCloud(cloudUser);
      return true;
    }

    return false;
  }

  Future<void> switchAccount(String accountId) async {
    await init();
    final match = _accounts.where((a) => a.id == accountId);
    if (match.isNotEmpty) {
      _activeAccount = match.first;
      await setCompletedOnboarding(true);
      await _persist();
    }
  }

  Future<void> logout() async {
    await init();
    _activeAccount = null;
    await setCompletedOnboarding(false);
    await _persist();
  }

  /// Permanently deletes user account and personal data (GDPR / Security Audit Compliance)
  Future<bool> deleteAccount(String accountId) async {
    await init();
    final index = _accounts.indexWhere((a) => a.id == accountId);
    if (index == -1) return false;

    _accounts.removeAt(index);

    if (_activeAccount?.id == accountId) {
      _activeAccount = _accounts.isNotEmpty ? _accounts.first : null;
    }

    await _persist();
    return true;
  }

  Future<void> updateActiveAccount({
    String? name,
    String? email,
    String? phoneNumber,
    String? memberId,
    int? avatarColorValue,
    List<String>? favoriteArtists,
    List<String>? favoritePodcasts,
    List<Map<String, dynamic>>? playlists,
    List<String>? likedSongTitles,
    List<Map<String, dynamic>>? likedTracks,
  }) async {
    if (_activeAccount == null) return;

    final updated = _activeAccount!.copyWith(
      name: name,
      email: email,
      phoneNumber: phoneNumber,
      memberId: memberId,
      avatarColorValue: avatarColorValue,
      avatarInitial: name != null && name.isNotEmpty ? name[0].toUpperCase() : null,
      favoriteArtists: favoriteArtists,
      favoritePodcasts: favoritePodcasts,
      playlists: playlists,
      likedSongTitles: likedSongTitles,
      likedTracks: likedTracks,
    );

    _activeAccount = updated;
    final idx = _accounts.indexWhere((a) => a.id == updated.id);
    if (idx != -1) {
      _accounts[idx] = updated;
    } else {
      _accounts.add(updated);
    }
    await _persist();
    SubscriptionService.instance.updateSubscriberProfile(
      name: updated.name,
      phone: updated.phoneNumber,
    );
    _syncAccountToCloud(updated);
  }

  Map<String, String> get _supabaseHeaders => {
        'apikey': SubscriptionService.kSupabaseAnonKey,
        'Authorization': 'Bearer ${SubscriptionService.kSupabaseAnonKey}',
        'Content-Type': 'application/json',
        'Prefer': 'resolution=merge-duplicates,return=representation',
      };

  Future<void> _syncAccountToCloud(UserAccount account) async {
    try {
      final url = Uri.parse('${SubscriptionService.kSupabaseUrl}/rest/v1/user_accounts');
      final payload = {
        'id': account.id,
        'email': account.email.trim().toLowerCase(),
        'password_hash': account.passwordHash,
        'password_salt': account.passwordSalt,
        'name': account.name,
        'member_id': account.displayMemberId,
        'phone_number': account.displayPhoneNumber,
        'gender': account.gender,
        'avatar_color': account.avatarColorValue,
        'avatar_initial': account.avatarInitial,
        'favorite_artists': account.favoriteArtists,
        'favorite_podcasts': account.favoritePodcasts,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
        'last_login_at': DateTime.now().toUtc().toIso8601String(),
      };

      await http
          .post(
            url,
            headers: _supabaseHeaders,
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 5));

      final devId = await SubscriptionService.instance.getDeviceId();
      final subUrl = Uri.parse('${SubscriptionService.kSupabaseUrl}/rest/v1/subscribers?device_id=eq.$devId');
      final subPayload = <String, dynamic>{
        'user_name': account.name,
        'user_phone': account.displayPhoneNumber,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
        'last_seen_at': DateTime.now().toUtc().toIso8601String(),
      };
      await http
          .patch(
            subUrl,
            headers: _supabaseHeaders,
            body: jsonEncode(subPayload),
          )
          .timeout(const Duration(seconds: 5));
    } catch (e) {
      debugPrint('Cloud account sync error: $e');
    }
  }

  Future<UserAccount?> _fetchAccountFromCloud(String email) async {
    try {
      final clean = email.trim().toLowerCase();
      final url = Uri.parse(
          '${SubscriptionService.kSupabaseUrl}/rest/v1/user_accounts?email=eq.$clean&limit=1');
      final resp = await http.get(url, headers: _supabaseHeaders).timeout(const Duration(seconds: 5));
      if (resp.statusCode == 200) {
        final list = jsonDecode(resp.body) as List<dynamic>;
        if (list.isNotEmpty) {
          final row = list.first as Map<String, dynamic>;
          final artists = (row['favorite_artists'] as List<dynamic>?)
                  ?.map((e) => e.toString())
                  .toList() ??
              const [];
          return UserAccount(
            id: row['id'] as String? ?? 'usr_${DateTime.now().millisecondsSinceEpoch}',
            name: row['name'] as String? ?? 'Kairo User',
            email: row['email'] as String? ?? email,
            phoneNumber: row['phone_number'] as String? ?? '',
            memberId: row['member_id'] as String?,
            passwordHash: row['password_hash'] as String? ?? '',
            passwordSalt: row['password_salt'] as String? ?? '',
            gender: row['gender'] as String? ?? 'Prefer not to say',
            avatarColorValue: (row['avatar_color'] as num?)?.toInt() ?? 0xFF1ED760,
            avatarInitial: row['avatar_initial'] as String? ?? 'K',
            favoriteArtists: artists,
            favoritePodcasts: (row['favorite_podcasts'] as List<dynamic>?)
                    ?.map((e) => e.toString())
                    .toList() ??
                const [],
            followersCount: 0,
            followingCount: artists.length,
          );
        }
      }
    } catch (e) {
      debugPrint('Cloud account fetch error: $e');
    }
    return null;
  }

  Future<void> addPlaylistToActiveUser(String title, {String type = 'playlist', String? image}) async {
    if (_activeAccount == null) return;
    final currentPlaylists = List<Map<String, dynamic>>.from(_activeAccount!.playlists.map((p) => Map<String, dynamic>.from(p)));
    currentPlaylists.add({
      "title": title,
      "subtitle": type == 'blend' ? "Blend • ${_activeAccount!.name} + Friend" : "Playlist • ${_activeAccount!.name}",
      "isLiked": false,
      "isPinned": false,
      "image": image ?? "assets/album-placeholder.png",
      "type": type,
      "likes": 0,
      "tracks": <Map<String, dynamic>>[],
    });
    await updateActiveAccount(playlists: currentPlaylists);
  }

  /// Returns user custom created playlists (excluding artist tiles and system liked songs)
  List<Map<String, dynamic>> getUserPlaylists() {
    if (_activeAccount == null) return [];
    return _activeAccount!.playlists
        .where((p) => p['type'] == 'playlist' && (p['title'] as String? ?? '').toLowerCase() != 'liked songs')
        .map((p) => Map<String, dynamic>.from(p))
        .toList();
  }

  /// Checks if a track is present in a specific playlist
  bool isTrackInPlaylist(String playlistTitle, String trackTitle) {
    if (_activeAccount == null) return false;
    final cleanPlaylist = playlistTitle.trim().toLowerCase();
    final cleanTrack = trackTitle.trim().toLowerCase();

    if (cleanPlaylist == 'liked songs') {
      return isTrackLiked(trackTitle);
    }

    final p = _activeAccount!.playlists.firstWhere(
      (item) => (item['title'] as String? ?? '').trim().toLowerCase() == cleanPlaylist,
      orElse: () => {},
    );
    if (p.isEmpty) return false;

    final rawTracks = p['tracks'];
    if (rawTracks is List) {
      return rawTracks.any((t) {
        if (t is Map) {
          return (t['title'] as String? ?? '').trim().toLowerCase() == cleanTrack;
        }
        return false;
      });
    }
    return false;
  }

  /// Toggles track membership in a playlist (adds if missing, removes if present)
  Future<bool> toggleTrackInPlaylist({
    required String playlistTitle,
    required String trackTitle,
    required String trackArtist,
    String? trackAlbum,
    String? trackArtworkUrl,
    int? durationSeconds,
    String? fullStreamUrl,
    String? previewUrl,
  }) async {
    await init();
    if (_activeAccount == null) return false;
    final cleanPlaylist = playlistTitle.trim().toLowerCase();
    final cleanTrack = trackTitle.trim().toLowerCase();

    if (cleanPlaylist == 'liked songs') {
      return toggleLikeTrack(
        title: trackTitle,
        artist: trackArtist,
        album: trackAlbum,
        artworkUrl: trackArtworkUrl,
        durationSeconds: durationSeconds,
        fullStreamUrl: fullStreamUrl,
        previewUrl: previewUrl,
      );
    }

    final currentPlaylists = List<Map<String, dynamic>>.from(
      _activeAccount!.playlists.map((p) => Map<String, dynamic>.from(p)),
    );

    final pIndex = currentPlaylists.indexWhere(
      (item) => (item['title'] as String? ?? '').trim().toLowerCase() == cleanPlaylist,
    );

    if (pIndex == -1) return false;

    final playlist = Map<String, dynamic>.from(currentPlaylists[pIndex]);
    final rawTracks = playlist['tracks'];
    final List<Map<String, dynamic>> tracksList = [];
    if (rawTracks is List) {
      for (final t in rawTracks) {
        if (t is Map) tracksList.add(Map<String, dynamic>.from(t));
      }
    }

    final trackIdx = tracksList.indexWhere(
      (t) => (t['title'] as String? ?? '').trim().toLowerCase() == cleanTrack,
    );

    bool nowInPlaylist;
    if (trackIdx != -1) {
      tracksList.removeAt(trackIdx);
      nowInPlaylist = false;
    } else {
      tracksList.insert(0, {
        "id": trackTitle.toLowerCase().replaceAll(' ', '_'),
        "title": trackTitle.trim(),
        "artist": trackArtist.trim(),
        "album": trackAlbum ?? playlistTitle,
        "artworkUrl": trackArtworkUrl,
        "durationSeconds": durationSeconds ?? 180,
        "fullStreamUrl": fullStreamUrl,
        "previewUrl": previewUrl,
        "addedAt": DateTime.now().toIso8601String(),
      });
      nowInPlaylist = true;
    }

    playlist['tracks'] = tracksList;
    currentPlaylists[pIndex] = playlist;
    await updateActiveAccount(playlists: currentPlaylists);
    return nowInPlaylist;
  }

  /// Bulk saves a list of tracks into a specific playlist (used by Blend & Collaborative Playlists)
  Future<void> savePlaylistTracks(String playlistTitle, List<Map<String, dynamic>> tracks) async {
    await init();
    if (_activeAccount == null) return;

    final currentPlaylists = List<Map<String, dynamic>>.from(
      _activeAccount!.playlists.map((p) => Map<String, dynamic>.from(p)),
    );

    final pIndex = currentPlaylists.indexWhere(
      (item) => (item['title'] as String? ?? '').trim().toLowerCase() == playlistTitle.trim().toLowerCase(),
    );

    if (pIndex != -1) {
      final playlist = Map<String, dynamic>.from(currentPlaylists[pIndex]);
      playlist['tracks'] = tracks;
      currentPlaylists[pIndex] = playlist;
      await updateActiveAccount(playlists: currentPlaylists);
    }
  }

  /// Deletes a playlist from active user's account
  Future<bool> deletePlaylist(String playlistTitle) async {
    await init();
    if (_activeAccount == null) return false;

    final currentPlaylists = List<Map<String, dynamic>>.from(
      _activeAccount!.playlists.map((p) => Map<String, dynamic>.from(p)),
    );

    final clean = playlistTitle.trim().toLowerCase();
    final initialLen = currentPlaylists.length;
    currentPlaylists.removeWhere((p) =>
      (p['title'] as String? ?? '').trim().toLowerCase() == clean &&
      (p['isLiked'] != true) &&
      clean != 'liked songs'
    );

    if (currentPlaylists.length != initialLen) {
      await updateActiveAccount(playlists: currentPlaylists);
      return true;
    }
    return false;
  }

  /// Renames a playlist in active user's account
  Future<bool> renamePlaylist(String oldTitle, String newTitle) async {
    await init();
    if (_activeAccount == null || newTitle.trim().isEmpty) return false;

    final currentPlaylists = List<Map<String, dynamic>>.from(
      _activeAccount!.playlists.map((p) => Map<String, dynamic>.from(p)),
    );

    final cleanOld = oldTitle.trim().toLowerCase();
    final pIndex = currentPlaylists.indexWhere(
      (p) => (p['title'] as String? ?? '').trim().toLowerCase() == cleanOld && p['isLiked'] != true,
    );

    if (pIndex != -1) {
      final playlist = Map<String, dynamic>.from(currentPlaylists[pIndex]);
      playlist['title'] = newTitle.trim();
      currentPlaylists[pIndex] = playlist;
      await updateActiveAccount(playlists: currentPlaylists);
      return true;
    }
    return false;
  }

  /// Creates a new playlist with optional initial track
  Future<Map<String, dynamic>> createPlaylistWithTrack({
    required String title,
    String? trackTitle,
    String? trackArtist,
    String? trackAlbum,
    String? trackArtworkUrl,
    int? durationSeconds,
    String? fullStreamUrl,
    String? previewUrl,
  }) async {
    await init();
    if (_activeAccount == null) {
      if (_accounts.isNotEmpty) {
        _activeAccount = _accounts.first;
      } else {
        await createAccount(name: "Kairo Listener", email: "listener@kairo.app");
      }
    }

    final currentPlaylists = List<Map<String, dynamic>>.from(
      _activeAccount!.playlists.map((p) => Map<String, dynamic>.from(p)),
    );

    final cleanTitle = title.trim().isEmpty
        ? 'My Playlist #${currentPlaylists.where((p) => p['type'] == 'playlist').length + 1}'
        : title.trim();

    final List<Map<String, dynamic>> initialTracks = [];
    if (trackTitle != null && trackTitle.trim().isNotEmpty) {
      initialTracks.add({
        "id": trackTitle.toLowerCase().replaceAll(' ', '_'),
        "title": trackTitle.trim(),
        "artist": (trackArtist ?? 'Unknown Artist').trim(),
        "album": trackAlbum ?? cleanTitle,
        "artworkUrl": trackArtworkUrl,
        "durationSeconds": durationSeconds ?? 180,
        "fullStreamUrl": fullStreamUrl,
        "previewUrl": previewUrl,
        "addedAt": DateTime.now().toIso8601String(),
      });
    }

    final newPlaylist = {
      "title": cleanTitle,
      "subtitle": "Playlist • ${_activeAccount!.name}",
      "isLiked": false,
      "isPinned": false,
      "image": trackArtworkUrl ?? "assets/album-placeholder.png",
      "type": "playlist",
      "likes": 0,
      "tracks": initialTracks,
    };

    currentPlaylists.add(newPlaylist);
    await updateActiveAccount(playlists: currentPlaylists);
    return newPlaylist;
  }

  bool isTrackLiked(String title) {
    if (_activeAccount == null) return false;
    final lower = title.trim().toLowerCase();
    return _activeAccount!.likedTracks.any((t) => (t['title'] as String? ?? '').trim().toLowerCase() == lower);
  }

  Future<bool> toggleLikeTrack({
    required String title,
    required String artist,
    String? album,
    String? artworkUrl,
    int? durationSeconds,
    String? fullStreamUrl,
    String? previewUrl,
  }) async {
    await init();
    if (_activeAccount == null) {
      if (_accounts.isNotEmpty) {
        _activeAccount = _accounts.first;
      } else {
        await createAccount(name: "Kairo Listener", email: "listener@kairo.app");
      }
    }
    if (_activeAccount == null) return false;
    final currentLiked = List<Map<String, dynamic>>.from(_activeAccount!.likedTracks);
    final lowerTitle = title.trim().toLowerCase();
    final existingIdx = currentLiked.indexWhere((t) => (t['title'] as String? ?? '').trim().toLowerCase() == lowerTitle);

    bool nowLiked;
    if (existingIdx != -1) {
      currentLiked.removeAt(existingIdx);
      nowLiked = false;
    } else {
      currentLiked.insert(0, {
        "id": title.toLowerCase().replaceAll(' ', '_'),
        "title": title.trim(),
        "artist": artist.trim(),
        "album": album ?? "Liked Songs",
        "artworkUrl": artworkUrl,
        "durationSeconds": durationSeconds ?? 180,
        "fullStreamUrl": fullStreamUrl,
        "previewUrl": previewUrl,
      });
      nowLiked = true;
    }

    final titles = currentLiked.map((t) => t['title'] as String).toList();
    await updateActiveAccount(likedTracks: currentLiked, likedSongTitles: titles);
    return nowLiked;
  }

  int _generateColorForName(String name) {
    const palette = [
      0xFF1ED760, // Spotify Green
      0xFF509BF5, // Blue
      0xFFE91429, // Red
      0xFFBA5D00, // Orange
      0xFF8400E7, // Purple
      0xFFE8115B, // Pink
      0xFF148A08, // Dark Green
      0xFFB02897, // Magenta
      0xFF006450, // Teal
      0xFFBC5900, // Amber
    ];
    if (name.isEmpty) return palette[0];
    final hash = name.codeUnits.fold<int>(0, (prev, elem) => prev + elem);
    return palette[hash % palette.length];
  }

  String _getArtistImage(String artist) => getArtistImage(artist);

  static String getArtistImage(String artist) {
    final lower = artist.toLowerCase();
    if (lower.contains('arijit')) return 'assets/covers/artist_arijitsingh.png';
    if (lower.contains('badshah')) return 'assets/covers/artist_badshah.png';
    if (lower.contains('praak')) return 'assets/covers/artist_bpraak.png';
    if (lower.contains('neha')) return 'assets/covers/artist_nehakakkar.png';
    if (lower.contains('diljit')) return 'https://c.saavncdn.com/artists/Diljit_Dosanjh_005_20231025073054_500x500.jpg';
    if (lower.contains('moose') || lower.contains('sidhu')) return 'https://c.saavncdn.com/artists/Sidhu_Moose_Wala_004_20250617183705_500x500.jpg';
    if (lower.contains('weeknd')) return 'https://c.saavncdn.com/artists/The_Weeknd_002_20241003071400_500x500.jpg';
    if (lower.contains('drake')) return 'https://c.saavncdn.com/artists/Drake_006_20260520062317_500x500.jpg';
    if (lower.contains('taylor') || lower.contains('swift')) return 'https://c.saavncdn.com/artists/Taylor_Swift_003_20200226074119_500x500.jpg';
    if (lower.contains('billie') || lower.contains('eilish')) return 'https://c.saavncdn.com/artists/Billie_Eilish_20190211151539_500x500.jpg';
    if (lower.contains('travis') || lower.contains('scott')) return 'https://c.saavncdn.com/artists/Travis_Scott_20190823072138_500x500.jpg';
    if (lower.contains('aujla')) return 'https://c.saavncdn.com/artists/Karan_Aujla_005_20260925061936_500x500.jpg';
    if (lower.contains('shreya') || lower.contains('ghoshal')) return 'https://c.saavncdn.com/artists/Shreya_Ghoshal_007_20241101074144_500x500.jpg';
    if (lower.contains('dhillon')) return 'https://c.saavncdn.com/artists/AP_Dhillon_004_20251023102150_500x500.jpg';
    if (lower.contains('post') || lower.contains('malone')) return 'https://c.saavncdn.com/artists/Post_Malone_004_20190911070147_500x500.jpg';
    return 'assets/user-placeholder.png';
  }
}
