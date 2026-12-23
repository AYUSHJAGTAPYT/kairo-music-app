import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'subscription_service.dart';
import 'audio_player_service.dart';

class JamMember {
  final String id;
  final String name;
  final String phone;
  final Color avatarColor;
  final bool isHost;
  final bool isOnline;
  final DateTime joinedAt;

  const JamMember({
    required this.id,
    required this.name,
    this.phone = '',
    required this.avatarColor,
    this.isHost = false,
    this.isOnline = true,
    required this.joinedAt,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'phone': phone,
    'avatarColor': avatarColor.toARGB32(),
    'isHost': isHost,
    'isOnline': isOnline,
    'joinedAt': joinedAt.toIso8601String(),
  };

  factory JamMember.fromJson(Map<String, dynamic> json) => JamMember(
    id: json['id'] as String? ?? 'mem-${DateTime.now().millisecondsSinceEpoch}',
    name: json['name'] as String? ?? 'Member',
    phone: json['phone'] as String? ?? '',
    avatarColor: Color(json['avatarColor'] as int? ?? 0xFF1ED760),
    isHost: json['isHost'] == true,
    isOnline: json['isOnline'] != false,
    joinedAt: DateTime.tryParse(json['joinedAt'] as String? ?? '') ?? DateTime.now(),
  );
}

class JamTrack {
  final String id;
  final String title;
  final String artist;
  final String artworkUrl;
  final String addedBy;
  final Color contributorColor;
  final Duration duration;
  final String? audioUrl;

  const JamTrack({
    required this.id,
    required this.title,
    required this.artist,
    this.artworkUrl = '',
    required this.addedBy,
    this.contributorColor = const Color(0xFF1ED760),
    this.duration = const Duration(minutes: 3),
    this.audioUrl,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'artist': artist,
    'artworkUrl': artworkUrl,
    'addedBy': addedBy,
    'contributorColor': contributorColor.toARGB32(),
    'durationSeconds': duration.inSeconds,
    'audioUrl': audioUrl,
  };

  factory JamTrack.fromJson(Map<String, dynamic> json) => JamTrack(
    id: json['id'] as String? ?? '',
    title: json['title'] as String? ?? 'Unknown Title',
    artist: json['artist'] as String? ?? 'Unknown Artist',
    artworkUrl: json['artworkUrl'] as String? ?? '',
    addedBy: json['addedBy'] as String? ?? 'Host',
    contributorColor: Color(json['contributorColor'] as int? ?? 0xFF1ED760),
    duration: Duration(seconds: json['durationSeconds'] as int? ?? 180),
    audioUrl: json['audioUrl'] as String?,
  );
}

class JamSession {
  final String code;
  final String hostName;
  final String hostDeviceId;
  final String hostPhone;
  final bool isHost;
  final List<JamMember> members;
  final List<JamTrack> queue;
  final JamTrack? currentTrack;
  final bool isPlaying;
  final bool allowGuestControl;
  final DateTime startedAt;

  const JamSession({
    required this.code,
    required this.hostName,
    required this.hostDeviceId,
    this.hostPhone = '',
    this.isHost = true,
    required this.members,
    required this.queue,
    this.currentTrack,
    this.isPlaying = true,
    this.allowGuestControl = true,
    required this.startedAt,
  });

  JamSession copyWith({
    String? code,
    String? hostName,
    String? hostDeviceId,
    String? hostPhone,
    bool? isHost,
    List<JamMember>? members,
    List<JamTrack>? queue,
    JamTrack? currentTrack,
    bool? isPlaying,
    bool? allowGuestControl,
    DateTime? startedAt,
  }) {
    return JamSession(
      code: code ?? this.code,
      hostName: hostName ?? this.hostName,
      hostDeviceId: hostDeviceId ?? this.hostDeviceId,
      hostPhone: hostPhone ?? this.hostPhone,
      isHost: isHost ?? this.isHost,
      members: members ?? this.members,
      queue: queue ?? this.queue,
      currentTrack: currentTrack ?? this.currentTrack,
      isPlaying: isPlaying ?? this.isPlaying,
      allowGuestControl: allowGuestControl ?? this.allowGuestControl,
      startedAt: startedAt ?? this.startedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'code': code,
    'hostName': hostName,
    'hostDeviceId': hostDeviceId,
    'hostPhone': hostPhone,
    'isHost': isHost,
    'members': members.map((m) => m.toJson()).toList(),
    'queue': queue.map((t) => t.toJson()).toList(),
    'currentTrack': currentTrack?.toJson(),
    'isPlaying': isPlaying,
    'allowGuestControl': allowGuestControl,
    'startedAt': startedAt.toIso8601String(),
  };

  factory JamSession.fromJson(Map<String, dynamic> json) => JamSession(
    code: json['code'] as String? ?? 'JAM-1000',
    hostName: json['hostName'] as String? ?? 'Host',
    hostDeviceId: json['hostDeviceId'] as String? ?? 'DEV-001',
    hostPhone: json['hostPhone'] as String? ?? '',
    isHost: json['isHost'] != false,
    members: (json['members'] as List<dynamic>? ?? [])
        .map((m) => JamMember.fromJson(m as Map<String, dynamic>))
        .toList(),
    queue: (json['queue'] as List<dynamic>? ?? [])
        .map((t) => JamTrack.fromJson(t as Map<String, dynamic>))
        .toList(),
    currentTrack: json['currentTrack'] != null
        ? JamTrack.fromJson(json['currentTrack'] as Map<String, dynamic>)
        : null,
    isPlaying: json['isPlaying'] != false,
    allowGuestControl: json['allowGuestControl'] != false,
    startedAt: DateTime.tryParse(json['startedAt'] as String? ?? '') ?? DateTime.now(),
  );
}

class JamService {
  JamService._();
  static final JamService instance = JamService._();

  JamSession? _currentSession;
  final _sessionController = StreamController<JamSession?>.broadcast();
  Timer? _syncTimer;
  int _sessionGen = 0;

  Stream<JamSession?> get sessionStream => _sessionController.stream;
  JamSession? get currentSession => _currentSession;
  bool get isInJam => _currentSession != null;
  bool get canControlPlayback => _currentSession != null && (_currentSession!.isHost || _currentSession!.allowGuestControl);

  static const List<Color> _avatarColors = [
    Color(0xFF1ED760), // Spotify Green
    Color(0xFFE91429), // Red
    Color(0xFF1E3264), // Blue
    Color(0xFFE8115B), // Pink
    Color(0xFF8C1932), // Dark Red
    Color(0xFFBA5D07), // Orange
    Color(0xFF509BF5), // Light Blue
    Color(0xFFB02897), // Purple
  ];

  Map<String, String> get _supabaseHeaders => {
    'apikey': SubscriptionService.kSupabaseAnonKey,
    'Authorization': 'Bearer ${SubscriptionService.kSupabaseAnonKey}',
    'Content-Type': 'application/json',
  };

  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString('kairo_active_jam_session');
      if (jsonStr != null && jsonStr.isNotEmpty) {
        final data = jsonDecode(jsonStr) as Map<String, dynamic>;
        _currentSession = JamSession.fromJson(data);
        _sessionController.add(_currentSession);
        _startAutoSync();
        // Background verify with Supabase
        _syncFromSupabase();
      }
    } catch (e) {
      debugPrint('[JamService] Error restoring session: $e');
    }
  }

  /// Starts a real live Jam session synced across Supabase (rejects offline starts cleanly)
  Future<JamSession> startJam({
    required String hostName,
    required String hostDeviceId,
    String? hostPhone,
    Map<String, dynamic>? initialTrack,
  }) async {
    final rand = Random.secure();
    final safeHost = hostName.trim().isNotEmpty ? hostName.trim() : 'You (Host)';

    final hostMember = JamMember(
      id: 'host-$hostDeviceId',
      name: safeHost,
      phone: hostPhone ?? '',
      avatarColor: const Color(0xFF1ED760),
      isHost: true,
      joinedAt: DateTime.now(),
    );

    JamTrack? current;
    final initialQueue = <JamTrack>[];
    if (initialTrack != null && initialTrack.isNotEmpty) {
      current = JamTrack(
        id: initialTrack['id']?.toString() ?? 'init-1',
        title: initialTrack['title']?.toString() ?? '',
        artist: initialTrack['artist']?.toString() ?? '',
        artworkUrl: initialTrack['artworkUrl']?.toString() ?? '',
        audioUrl: initialTrack['audioUrl']?.toString() ?? initialTrack['fullStreamUrl']?.toString(),
        addedBy: safeHost,
        contributorColor: const Color(0xFF1ED760),
      );
      // Do NOT duplicate currentTrack in upcoming queue so "Next" advances cleanly
    }

    String jamCode = 'JAM-${1000 + rand.nextInt(9000)}';
    JamSession newSession = JamSession(
      code: jamCode,
      hostName: safeHost,
      hostDeviceId: hostDeviceId,
      hostPhone: hostPhone ?? '',
      isHost: true,
      members: [hostMember],
      queue: initialQueue,
      currentTrack: current,
      isPlaying: true,
      allowGuestControl: true,
      startedAt: DateTime.now(),
    );

    // Push atomically with conflict check so active Jam sessions cannot collide/overwrite
    bool pushed = false;
    for (int attempt = 0; attempt < 5; attempt++) {
      final res = await _pushToSupabase(newSession);
      if (res == 201 || res == 200) {
        pushed = true;
        break;
      }
      if (res == 409) {
        jamCode = 'JAM-${1000 + rand.nextInt(9000)}';
        newSession = newSession.copyWith(code: jamCode);
        continue;
      }
      throw Exception('Unable to start live Jam. Please check your internet connection.');
    }
    if (!pushed) {
      throw Exception('Could not reserve a unique Jam code. Please try again.');
    }

    _sessionGen++;
    _currentSession = newSession;
    _sessionController.add(_currentSession);
    await _persist();
    _startAutoSync();

    return newSession;
  }

  /// Joins an existing live Jam session using its 4-digit code (e.g. "4821" or "JAM-4821")
  Future<JamSession> joinJam({
    required String code,
    required String memberName,
    required String memberDeviceId,
    String? memberPhone,
    Color? avatarColor,
  }) async {
    var cleanCode = code.trim().toUpperCase();
    if (RegExp(r'^\d{4}$').hasMatch(cleanCode)) {
      cleanCode = 'JAM-$cleanCode';
    }

    final url = Uri.parse(
      '${SubscriptionService.kSupabaseUrl}/rest/v1/jam_sessions'
      '?code=eq.${Uri.encodeQueryComponent(cleanCode)}&is_active=eq.true&limit=1',
    );

    final resp = await http.get(url, headers: _supabaseHeaders).timeout(const Duration(seconds: 6));
    if (resp.statusCode != 200) {
      throw Exception('Could not connect to server. Check your internet connection.');
    }

    final list = jsonDecode(resp.body) as List<dynamic>? ?? [];
    if (list.isEmpty) {
      throw Exception('Jam session "$cleanCode" not found or has ended.');
    }

    final remoteData = list.first as Map<String, dynamic>;
    final sessionFromDb = _parseSupabaseRow(remoteData, isHost: false);

    final color = avatarColor ?? _avatarColors[Random().nextInt(_avatarColors.length)];
    final myMember = JamMember(
      id: memberDeviceId,
      name: memberName.trim().isNotEmpty ? memberName.trim() : 'Friend',
      phone: memberPhone ?? '',
      avatarColor: color,
      isHost: false,
      joinedAt: DateTime.now(),
    );

    final updatedMembers = List<JamMember>.from(sessionFromDb.members);
    final existingIdx = updatedMembers.indexWhere((m) => m.id == memberDeviceId);
    if (existingIdx != -1) {
      updatedMembers[existingIdx] = myMember;
    } else {
      updatedMembers.add(myMember);
    }

    final joinedSession = sessionFromDb.copyWith(
      members: updatedMembers,
      isHost: false,
    );

    _sessionGen++;
    _currentSession = joinedSession;
    _sessionController.add(_currentSession);
    await _persist();
    _startAutoSync();

    await _patchMembersInSupabase(cleanCode, updatedMembers);

    // Sync guest audio playback immediately if Jam has a track
    if (joinedSession.currentTrack != null && joinedSession.isPlaying) {
      _syncLocalPlayer(null, joinedSession);
    }

    return joinedSession;
  }

  /// Searches real registered Kairo users in Supabase by name or phone (sanitized against PostgREST filter injection)
  Future<List<Map<String, dynamic>>> searchRegisteredUsers(String query) async {
    final clean = query.trim().replaceAll(RegExp(r'[,()*\\]'), '');
    if (clean.isEmpty) return [];

    try {
      final encoded = Uri.encodeQueryComponent(clean);
      final url = Uri.parse(
        '${SubscriptionService.kSupabaseUrl}/rest/v1/user_accounts'
        '?select=id,name,phone_number,avatar_color,avatar_initial,favorite_artists'
        '&or=(name.ilike.*$encoded*,phone_number.ilike.*$encoded*)'
        '&limit=10',
      );

      final resp = await http.get(url, headers: _supabaseHeaders).timeout(const Duration(seconds: 4));
      if (resp.statusCode == 200) {
        final list = jsonDecode(resp.body) as List<dynamic>? ?? [];
        return list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      }
    } catch (e) {
      debugPrint('[JamService] User search error: $e');
    }
    return [];
  }

  /// Adds a verified participant to the current Jam
  Future<void> addParticipant(JamMember member) async {
    if (_currentSession == null) return;
    if (_currentSession!.members.any((m) => m.id == member.id || (member.phone.isNotEmpty && m.phone == member.phone))) {
      return;
    }
    final updatedMembers = [..._currentSession!.members, member];
    _currentSession = _currentSession!.copyWith(members: updatedMembers);
    _sessionController.add(_currentSession);
    await _persist();
    await _patchMembersInSupabase(_currentSession!.code, updatedMembers);
  }

  /// Adds a real song to the Jam queue (respects guest control setting)
  Future<bool> addSongToQueue({
    required String title,
    required String artist,
    String? artworkUrl,
    String? audioUrl,
    String? addedBy,
  }) async {
    if (!canControlPlayback) return false;

    final who = (addedBy != null && addedBy.trim().isNotEmpty) ? addedBy.trim() : _currentSession!.hostName;
    final track = JamTrack(
      id: 'jam-t-${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      artist: artist,
      artworkUrl: artworkUrl ?? '',
      audioUrl: audioUrl,
      addedBy: who,
      contributorColor: _avatarColors[Random().nextInt(_avatarColors.length)],
      duration: const Duration(minutes: 3, seconds: 20),
    );

    final updatedCurrent = _currentSession!.currentTrack ?? track;
    final updatedQueue = _currentSession!.currentTrack == null
        ? _currentSession!.queue
        : [..._currentSession!.queue, track];

    _currentSession = _currentSession!.copyWith(
      queue: updatedQueue,
      currentTrack: updatedCurrent,
    );
    _sessionController.add(_currentSession);
    await _persist();
    await _patchQueueInSupabase(_currentSession!.code, updatedQueue, updatedCurrent);
    return true;
  }

  /// Removes a song from the Jam queue (respects guest control setting)
  Future<bool> removeSongFromQueue(int index) async {
    if (!canControlPlayback || index < 0 || index >= _currentSession!.queue.length) return false;
    final updatedQueue = List<JamTrack>.from(_currentSession!.queue)..removeAt(index);
    _currentSession = _currentSession!.copyWith(queue: updatedQueue);
    _sessionController.add(_currentSession);
    await _persist();
    await _patchQueueInSupabase(_currentSession!.code, updatedQueue, _currentSession!.currentTrack);
    return true;
  }

  /// Toggles playback in Jam (respects guest control setting and syncs local audio player)
  Future<bool> togglePlayPause() async {
    if (!canControlPlayback) return false;
    final nextState = !_currentSession!.isPlaying;
    _currentSession = _currentSession!.copyWith(isPlaying: nextState);
    _sessionController.add(_currentSession);
    await _persist();
    _syncLocalPlayer(_currentSession!.copyWith(isPlaying: !nextState), _currentSession!);
    await _patchPlaybackInSupabase(_currentSession!.code, nextState);
    return true;
  }

  /// Toggles guest controls (Host-only action)
  Future<bool> toggleGuestControl(bool allowed) async {
    if (_currentSession == null || !_currentSession!.isHost) return false;
    _currentSession = _currentSession!.copyWith(allowGuestControl: allowed);
    _sessionController.add(_currentSession);
    await _persist();
    await _patchGuestControlInSupabase(_currentSession!.code, allowed);
    return true;
  }

  /// Advances to next track in queue and plays on local audio engine
  Future<bool> playNextTrack() async {
    if (!canControlPlayback || _currentSession!.queue.isEmpty) return false;
    final prev = _currentSession;
    final queue = List<JamTrack>.from(_currentSession!.queue);
    final next = queue.removeAt(0);
    _currentSession = _currentSession!.copyWith(
      currentTrack: next,
      queue: queue,
      isPlaying: true,
    );
    _sessionController.add(_currentSession);
    await _persist();
    _syncLocalPlayer(prev, _currentSession!);
    await _patchQueueInSupabase(_currentSession!.code, queue, next);
    return true;
  }

  /// Leaves the current Jam session (if guest, keeps Jam alive for others).
  Future<void> leaveJam() => endJam();

  void _startAutoSync() {
    _syncTimer?.cancel();
    _syncTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      _syncFromSupabase();
    });
  }

  void _stopAutoSync() {
    _syncTimer?.cancel();
    _syncTimer = null;
  }

  /// Leaves or ends the Jam session cleanly (only Host ends session for everyone)
  Future<void> endJam() async {
    _sessionGen++;
    if (_currentSession != null) {
      final code = _currentSession!.code;
      final isHost = _currentSession!.isHost;
      if (isHost) {
        await _deactivateInSupabase(code);
      }
    }
    _stopAutoSync();
    _currentSession = null;
    if (!_sessionController.isClosed) {
      _sessionController.add(null);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('kairo_active_jam_session');
    } catch (_) {}
  }

  Future<void> _syncFromSupabase() async {
    final startSession = _currentSession;
    if (startSession == null) return;
    final code = startSession.code;
    final gen = _sessionGen;
    try {
      final url = Uri.parse(
        '${SubscriptionService.kSupabaseUrl}/rest/v1/jam_sessions'
        '?code=eq.${Uri.encodeQueryComponent(code)}&limit=1',
      );
      final resp = await http.get(url, headers: _supabaseHeaders).timeout(const Duration(seconds: 4));
      if (gen != _sessionGen || _currentSession == null || _currentSession!.code != code) return;

      if (resp.statusCode == 200) {
        final list = jsonDecode(resp.body) as List<dynamic>? ?? [];
        if (list.isNotEmpty) {
          final row = list.first as Map<String, dynamic>;
          final isActive = row['is_active'] != false;
          if (!isActive) {
            await endJam();
            return;
          }
          final prev = _currentSession!;
          final remoteSession = _parseSupabaseRow(row, isHost: prev.isHost);
          _currentSession = remoteSession;
          _sessionController.add(_currentSession);
          await _persist();
          _syncLocalPlayer(prev, remoteSession);
        }
      }
    } catch (_) {}
  }

  void _syncLocalPlayer(JamSession? prev, JamSession next) {
    final sub = SubscriptionService.instance.currentSubscription;
    if (sub == null || !sub.isActive) return;

    final nextTrack = next.currentTrack;
    final prevTrack = prev?.currentTrack;
    final audio = AudioPlayerService();

    if (nextTrack != null && (prevTrack == null || prevTrack.title != nextTrack.title || prevTrack.artist != nextTrack.artist)) {
      if (next.isPlaying) {
        audio.playTrack(
          title: nextTrack.title,
          artist: nextTrack.artist,
          artworkUrl: nextTrack.artworkUrl,
          album: 'Jam ${next.code}',
          directStreamUrl: nextTrack.audioUrl,
          duration: nextTrack.duration,
        );
      }
    } else if (prev != null && prev.isPlaying != next.isPlaying) {
      if (next.isPlaying) {
        audio.resume();
      } else {
        audio.pause();
      }
    }
  }

  JamSession _parseSupabaseRow(Map<String, dynamic> row, {required bool isHost}) {
    final rawMembers = row['members'];
    final membersList = <JamMember>[];
    if (rawMembers is List) {
      for (final m in rawMembers) {
        if (m is Map) membersList.add(JamMember.fromJson(Map<String, dynamic>.from(m)));
      }
    }

    final rawQueue = row['queue'];
    final queueList = <JamTrack>[];
    if (rawQueue is List) {
      for (final t in rawQueue) {
        if (t is Map) queueList.add(JamTrack.fromJson(Map<String, dynamic>.from(t)));
      }
    }

    JamTrack? current;
    if (row['current_track'] is Map) {
      current = JamTrack.fromJson(Map<String, dynamic>.from(row['current_track'] as Map));
    }

    return JamSession(
      code: row['code'] as String? ?? 'JAM-1000',
      hostName: row['host_name'] as String? ?? 'Host',
      hostDeviceId: row['host_device_id'] as String? ?? 'DEV-001',
      hostPhone: row['host_phone'] as String? ?? '',
      isHost: isHost,
      members: membersList,
      queue: queueList,
      currentTrack: current,
      isPlaying: row['is_playing'] != false,
      allowGuestControl: row['allow_guest_control'] != false,
      startedAt: DateTime.tryParse(row['created_at'] as String? ?? '') ?? DateTime.now(),
    );
  }

  Future<int> _pushToSupabase(JamSession s) async {
    try {
      final url = Uri.parse('${SubscriptionService.kSupabaseUrl}/rest/v1/jam_sessions');
      final payload = {
        'code': s.code,
        'host_name': s.hostName,
        'host_device_id': s.hostDeviceId,
        'host_phone': s.hostPhone,
        'is_active': true,
        'members': s.members.map((m) => m.toJson()).toList(),
        'queue': s.queue.map((t) => t.toJson()).toList(),
        'current_track': s.currentTrack?.toJson(),
        'is_playing': s.isPlaying,
        'allow_guest_control': s.allowGuestControl,
      };
      final resp = await http.post(
        url,
        headers: _supabaseHeaders,
        body: jsonEncode(payload),
      ).timeout(const Duration(seconds: 5));
      return resp.statusCode;
    } catch (e) {
      debugPrint('[JamService] Error pushing to Supabase: $e');
      return 0;
    }
  }

  Future<void> _patchMembersInSupabase(String code, List<JamMember> members) async {
    try {
      final url = Uri.parse('${SubscriptionService.kSupabaseUrl}/rest/v1/jam_sessions?code=eq.${Uri.encodeQueryComponent(code)}');
      await http.patch(
        url,
        headers: _supabaseHeaders,
        body: jsonEncode({
          'members': members.map((m) => m.toJson()).toList(),
          'updated_at': DateTime.now().toIso8601String(),
        }),
      ).timeout(const Duration(seconds: 4));
    } catch (_) {}
  }

  Future<void> _patchQueueInSupabase(String code, List<JamTrack> queue, JamTrack? currentTrack) async {
    try {
      final url = Uri.parse('${SubscriptionService.kSupabaseUrl}/rest/v1/jam_sessions?code=eq.${Uri.encodeQueryComponent(code)}');
      await http.patch(
        url,
        headers: _supabaseHeaders,
        body: jsonEncode({
          'queue': queue.map((t) => t.toJson()).toList(),
          'current_track': currentTrack?.toJson(),
          'updated_at': DateTime.now().toIso8601String(),
        }),
      ).timeout(const Duration(seconds: 4));
    } catch (_) {}
  }

  Future<void> _patchPlaybackInSupabase(String code, bool isPlaying) async {
    try {
      final url = Uri.parse('${SubscriptionService.kSupabaseUrl}/rest/v1/jam_sessions?code=eq.${Uri.encodeQueryComponent(code)}');
      await http.patch(
        url,
        headers: _supabaseHeaders,
        body: jsonEncode({
          'is_playing': isPlaying,
          'updated_at': DateTime.now().toIso8601String(),
        }),
      ).timeout(const Duration(seconds: 4));
    } catch (_) {}
  }

  Future<void> _patchGuestControlInSupabase(String code, bool allowed) async {
    try {
      final url = Uri.parse('${SubscriptionService.kSupabaseUrl}/rest/v1/jam_sessions?code=eq.${Uri.encodeQueryComponent(code)}');
      await http.patch(
        url,
        headers: _supabaseHeaders,
        body: jsonEncode({
          'allow_guest_control': allowed,
          'updated_at': DateTime.now().toIso8601String(),
        }),
      ).timeout(const Duration(seconds: 4));
    } catch (_) {}
  }

  Future<void> _deactivateInSupabase(String code) async {
    try {
      final url = Uri.parse('${SubscriptionService.kSupabaseUrl}/rest/v1/jam_sessions?code=eq.${Uri.encodeQueryComponent(code)}');
      await http.patch(
        url,
        headers: _supabaseHeaders,
        body: jsonEncode({
          'is_active': false,
          'updated_at': DateTime.now().toIso8601String(),
        }),
      ).timeout(const Duration(seconds: 4));
    } catch (_) {}
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_currentSession != null) {
        await prefs.setString('kairo_active_jam_session', jsonEncode(_currentSession!.toJson()));
      } else {
        await prefs.remove('kairo_active_jam_session');
      }
    } catch (_) {}
  }
}

final jamSessionProvider = StreamProvider<JamSession?>((ref) {
  return JamService.instance.sessionStream;
});
