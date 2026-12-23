import 'dart:convert';
import 'package:crypto/crypto.dart';

class UserAccount {
  final String id;
  final String name;
  final String email;
  final String phoneNumber;
  final String? memberId;
  final String passwordHash;
  final String passwordSalt;
  final String gender;
  final int avatarColorValue;
  final String avatarInitial;
  final List<String> favoriteArtists;
  final List<String> favoritePodcasts;
  final List<Map<String, dynamic>> playlists;
  final List<String> likedSongTitles;
  final List<Map<String, dynamic>> likedTracks;
  final int followersCount;
  final int followingCount;

  const UserAccount({
    required this.id,
    required this.name,
    required this.email,
    this.phoneNumber = '',
    this.memberId,
    this.passwordHash = '',
    this.passwordSalt = '',
    this.gender = 'Prefer not to say',
    this.avatarColorValue = 0xFF1ED760,
    required this.avatarInitial,
    this.favoriteArtists = const [],
    this.favoritePodcasts = const [],
    this.playlists = const [],
    this.likedSongTitles = const [],
    this.likedTracks = const [],
    this.followersCount = 0,
    this.followingCount = 0,
  });

  String get displayMemberId {
    if (memberId != null && memberId!.isNotEmpty) return memberId!;
    final clean = id.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toUpperCase();
    final hash = clean.isNotEmpty ? clean : "KAIRO";
    final code = hash.length >= 6 ? hash.substring(0, 6) : hash.padRight(6, '7');
    return "MID-$code";
  }

  String get displayPhoneNumber {
    return phoneNumber.trim();
  }

  /// Computes salted cryptographic SHA-256 hash
  static String hashPassword(String password, String salt) {
    if (password.isEmpty) return '';
    final bytes = utf8.encode("$salt::$password::spotify_pepper_2026");
    return sha256.convert(bytes).toString();
  }

  /// Verifies a password against the stored cryptographic hash
  bool verifyPassword(String attempt) {
    if (passwordHash.isEmpty) return true;
    final testHash = hashPassword(attempt, passwordSalt);
    return testHash == passwordHash;
  }

  UserAccount copyWith({
    String? id,
    String? name,
    String? email,
    String? phoneNumber,
    String? memberId,
    String? passwordHash,
    String? passwordSalt,
    String? gender,
    int? avatarColorValue,
    String? avatarInitial,
    List<String>? favoriteArtists,
    List<String>? favoritePodcasts,
    List<Map<String, dynamic>>? playlists,
    List<String>? likedSongTitles,
    List<Map<String, dynamic>>? likedTracks,
    int? followersCount,
    int? followingCount,
  }) {
    return UserAccount(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      memberId: memberId ?? this.memberId,
      passwordHash: passwordHash ?? this.passwordHash,
      passwordSalt: passwordSalt ?? this.passwordSalt,
      gender: gender ?? this.gender,
      avatarColorValue: avatarColorValue ?? this.avatarColorValue,
      avatarInitial: avatarInitial ?? this.avatarInitial,
      favoriteArtists: favoriteArtists ?? this.favoriteArtists,
      favoritePodcasts: favoritePodcasts ?? this.favoritePodcasts,
      playlists: playlists ?? this.playlists,
      likedSongTitles: likedSongTitles ?? this.likedSongTitles,
      likedTracks: likedTracks ?? this.likedTracks,
      followersCount: followersCount ?? this.followersCount,
      followingCount: followingCount ?? this.followingCount,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'phoneNumber': phoneNumber,
      'memberId': memberId,
      'passwordHash': passwordHash,
      'passwordSalt': passwordSalt,
      'gender': gender,
      'avatarColorValue': avatarColorValue,
      'avatarInitial': avatarInitial,
      'favoriteArtists': favoriteArtists,
      'favoritePodcasts': favoritePodcasts,
      'playlists': playlists,
      'likedSongTitles': likedSongTitles,
      'likedTracks': likedTracks,
      'followersCount': followersCount,
      'followingCount': followingCount,
    };
  }

  factory UserAccount.fromMap(Map<String, dynamic> map) {
    List<Map<String, dynamic>> parsedLiked = [];
    if (map['likedTracks'] is List) {
      parsedLiked = List<Map<String, dynamic>>.from(
        (map['likedTracks'] as List).map((e) => Map<String, dynamic>.from(e as Map)),
      );
    } else {
      parsedLiked = const [];
    }

    // Secure password migration: convert legacy plaintext password to salted hash if present
    String hash = map['passwordHash'] as String? ?? '';
    String salt = map['passwordSalt'] as String? ?? '';
    if (hash.isEmpty && map['password'] != null && (map['password'] as String).isNotEmpty) {
      salt = DateTime.now().microsecondsSinceEpoch.toRadixString(16);
      hash = hashPassword(map['password'] as String, salt);
    }

    final rawPlaylists = (map['playlists'] is List)
        ? (map['playlists'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : <Map<String, dynamic>>[];
    final sanitizedPlaylists = rawPlaylists.map((pl) {
      final item = Map<String, dynamic>.from(pl);
      var sub = (item['subtitle'] as String? ?? '');
      if (sub.toLowerCase().contains('spotify')) {
        sub = sub.replaceAll(RegExp(r'Spotify\s*User', caseSensitive: false), 'Kairo User')
                 .replaceAll(RegExp(r'Spotify', caseSensitive: false), 'Kairo');
      }
      final titleStr = (item['title'] as String? ?? '').toLowerCase();
      if (titleStr == 'liked songs' || item['isLiked'] == true) {
        item['subtitle'] = 'Playlist • ${parsedLiked.length} ${parsedLiked.length == 1 ? 'song' : 'songs'}';
      } else {
        item['subtitle'] = sub;
      }
      return item;
    }).toList();

    final cleanName = (map['name'] as String? ?? 'Kairo User')
        .replaceAll(RegExp(r'Spotify\s*User', caseSensitive: false), 'Kairo User')
        .replaceAll(RegExp(r'Spotify', caseSensitive: false), 'Kairo');

    String calculatedInitial = 'K';
    if (map['avatarInitial'] != null && map['avatarInitial'] != 'S' && (map['avatarInitial'] as String).isNotEmpty) {
      calculatedInitial = map['avatarInitial'] as String;
    } else if (cleanName.isNotEmpty && cleanName[0].toUpperCase() != 'S') {
      calculatedInitial = cleanName[0].toUpperCase();
    }

    return UserAccount(
      id: map['id'] as String? ?? 'user_${DateTime.now().millisecondsSinceEpoch}',
      name: cleanName,
      email: (map['email'] as String? ?? 'user@kairo.app').replaceAll(RegExp(r'spotify\.com', caseSensitive: false), 'kairo.app'),
      phoneNumber: map['phoneNumber'] as String? ?? '',
      memberId: map['memberId'] as String?,
      passwordHash: hash,
      passwordSalt: salt,
      gender: map['gender'] as String? ?? 'Prefer not to say',
      avatarColorValue: (map['avatarColorValue'] as num?)?.toInt() ?? 0xFFA855F7,
      avatarInitial: calculatedInitial,
      favoriteArtists: (map['favoriteArtists'] is List) ? (map['favoriteArtists'] as List).map((e) => e.toString()).toList() : const [],
      favoritePodcasts: (map['favoritePodcasts'] is List) ? (map['favoritePodcasts'] as List).map((e) => e.toString()).toList() : const [],
      playlists: sanitizedPlaylists,
      likedSongTitles: (map['likedSongTitles'] is List) ? (map['likedSongTitles'] as List).map((e) => e.toString()).toList() : const [],
      likedTracks: parsedLiked,
      followersCount: (map['followersCount'] as num?)?.toInt() ?? 0,
      followingCount: (map['followingCount'] as num?)?.toInt() ?? 0,
    );
  }

  String toJson() => json.encode(toMap());

  factory UserAccount.fromJson(String source) =>
      UserAccount.fromMap(json.decode(source) as Map<String, dynamic>);
}
