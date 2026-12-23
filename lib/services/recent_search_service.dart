import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class RecentSearchItem {
  final String id;
  final String title;
  final String subtitle;
  final String type; // 'song', 'artist', 'playlist', 'album'
  final String artworkUrl;
  final String? artist;
  final String? album;
  final String? previewUrl;
  final String? directStreamUrl;
  final Duration? duration;
  final bool isExplicit;
  final DateTime timestamp;

  RecentSearchItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.type,
    required this.artworkUrl,
    this.artist,
    this.album,
    this.previewUrl,
    this.directStreamUrl,
    this.duration,
    this.isExplicit = false,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'subtitle': subtitle,
    'type': type,
    'artworkUrl': artworkUrl,
    'artist': artist,
    'album': album,
    'previewUrl': previewUrl,
    'directStreamUrl': directStreamUrl,
    'durationMs': duration?.inMilliseconds,
    'isExplicit': isExplicit,
    'timestamp': timestamp.toIso8601String(),
  };

  factory RecentSearchItem.fromJson(Map<String, dynamic> json) => RecentSearchItem(
    id: json['id'] as String? ?? '',
    title: json['title'] as String? ?? '',
    subtitle: json['subtitle'] as String? ?? '',
    type: json['type'] as String? ?? 'song',
    artworkUrl: json['artworkUrl'] as String? ?? '',
    artist: json['artist'] as String?,
    album: json['album'] as String?,
    previewUrl: json['previewUrl'] as String?,
    directStreamUrl: json['directStreamUrl'] as String?,
    duration: json['durationMs'] != null ? Duration(milliseconds: json['durationMs'] as int) : null,
    isExplicit: json['isExplicit'] as bool? ?? false,
    timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ?? DateTime.now(),
  );
}

/// Manages real, dynamic user search & play history for the Spotify-style Recents feed.
/// Strictly populated from actual user searches, tapped search results, and plays.
/// Zero static dummy data.
class RecentSearchService {
  RecentSearchService._();
  static final RecentSearchService instance = RecentSearchService._();

  static const String _storageKey = 'kairo_recents_items_v2';
  Future<void>? _initFuture;
  final ValueNotifier<List<RecentSearchItem>> recentsNotifier = ValueNotifier<List<RecentSearchItem>>([]);

  Future<void> init() {
    _initFuture ??= _loadFromDisk();
    return _initFuture!;
  }

  Future<void> _loadFromDisk() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = prefs.getString(_storageKey);
    if (jsonStr != null && jsonStr.isNotEmpty) {
      try {
        final decoded = jsonDecode(jsonStr) as List<dynamic>;
        final items = decoded.map((e) => RecentSearchItem.fromJson(e as Map<String, dynamic>)).toList();

        // Purge any previously saved static mock starter items so only real user searches & plays exist
        final hadMock = items.any((e) => e.id == 'coffin_dance' || e.id == 'pinky_playlist' || e.id == 'ballad_of_blue');
        if (hadMock) {
          items.removeWhere((e) =>
              e.id == 'coffin_dance' ||
              e.id == 'pinky_playlist' ||
              e.id == 'pinky_song' ||
              e.id == 'sajdaa' ||
              e.id == 'slow_motion' ||
              e.id == 'veezha_veera' ||
              e.id == 'barsaat' ||
              e.id == 'ballad_of_blue');
          final cleanedJson = jsonEncode(items.map((e) => e.toJson()).toList());
          await prefs.setString(_storageKey, cleanedJson);
        }

        items.sort((a, b) => b.timestamp.compareTo(a.timestamp));
        recentsNotifier.value = items;
        return;
      } catch (e) {
        debugPrint('[RecentSearchService] Error loading recents: $e');
      }
    }
    recentsNotifier.value = [];
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = jsonEncode(recentsNotifier.value.map((e) => e.toJson()).toList());
    await prefs.setString(_storageKey, jsonStr);
  }

  Future<void> addTrack({
    required String title,
    required String artist,
    String? album,
    required String artworkUrl,
    String? previewUrl,
    String? directStreamUrl,
    Duration? duration,
    bool isExplicit = false,
  }) async {
    await init();
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) return;

    final id = "track_${cleanTitle}_${artist.trim()}".toLowerCase().replaceAll(RegExp(r'\s+'), '_');
    final item = RecentSearchItem(
      id: id,
      title: cleanTitle,
      subtitle: "Song • ${artist.trim()}",
      type: 'song',
      artworkUrl: artworkUrl,
      artist: artist.trim(),
      album: album?.trim(),
      previewUrl: previewUrl,
      directStreamUrl: directStreamUrl,
      duration: duration,
      isExplicit: isExplicit,
      timestamp: DateTime.now(),
    );

    final current = List<RecentSearchItem>.from(recentsNotifier.value);
    final cleanArtist = artist.trim().toLowerCase();
    current.removeWhere((e) =>
        e.id == id ||
        (e.type == 'song' &&
            e.title.toLowerCase() == cleanTitle.toLowerCase() &&
            (e.artist ?? '').trim().toLowerCase() == cleanArtist));
    current.insert(0, item);
    if (current.length > 30) current.removeLast();
    recentsNotifier.value = current;
    await _persist();
  }

  Future<void> addArtist({
    required String name,
    required String artworkUrl,
  }) async {
    await init();
    final cleanName = name.trim();
    if (cleanName.isEmpty) return;

    final id = "artist_$cleanName".toLowerCase().replaceAll(RegExp(r'\s+'), '_');
    final item = RecentSearchItem(
      id: id,
      title: cleanName,
      subtitle: "Artist",
      type: 'artist',
      artworkUrl: artworkUrl,
      artist: cleanName,
      timestamp: DateTime.now(),
    );

    final current = List<RecentSearchItem>.from(recentsNotifier.value);
    current.removeWhere((e) => e.id == id || (e.title.toLowerCase() == cleanName.toLowerCase() && e.type == 'artist'));
    current.insert(0, item);
    if (current.length > 30) current.removeLast();
    recentsNotifier.value = current;
    await _persist();
  }

  Future<void> addAlbum({
    required String title,
    required String artist,
    required String artworkUrl,
    String? releaseYear,
  }) async {
    await init();
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) return;

    final id = "album_${cleanTitle}_${artist.trim()}".toLowerCase().replaceAll(RegExp(r'\s+'), '_');
    final item = RecentSearchItem(
      id: id,
      title: cleanTitle,
      subtitle: releaseYear != null && releaseYear.isNotEmpty ? "Album • ${artist.trim()} • $releaseYear" : "Album • ${artist.trim()}",
      type: 'album',
      artworkUrl: artworkUrl,
      artist: artist.trim(),
      album: cleanTitle,
      timestamp: DateTime.now(),
    );

    final current = List<RecentSearchItem>.from(recentsNotifier.value);
    current.removeWhere((e) => e.id == id || (e.title.toLowerCase() == cleanTitle.toLowerCase() && e.type == 'album'));
    current.insert(0, item);
    if (current.length > 30) current.removeLast();
    recentsNotifier.value = current;
    await _persist();
  }

  Future<void> addPlaylist({
    required String title,
    required String subtitle,
    required String artworkUrl,
  }) async {
    await init();
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) return;

    final id = "playlist_$cleanTitle".toLowerCase().replaceAll(RegExp(r'\s+'), '_');
    final item = RecentSearchItem(
      id: id,
      title: cleanTitle,
      subtitle: subtitle.isNotEmpty ? subtitle : "Playlist",
      type: 'playlist',
      artworkUrl: artworkUrl,
      timestamp: DateTime.now(),
    );

    final current = List<RecentSearchItem>.from(recentsNotifier.value);
    current.removeWhere((e) => e.id == id || (e.title.toLowerCase() == cleanTitle.toLowerCase() && e.type == 'playlist'));
    current.insert(0, item);
    if (current.length > 30) current.removeLast();
    recentsNotifier.value = current;
    await _persist();
  }

  Future<void> removeItem(String id) async {
    await init();
    final current = List<RecentSearchItem>.from(recentsNotifier.value);
    current.removeWhere((e) => e.id == id);
    recentsNotifier.value = current;
    await _persist();
  }

  Future<void> bumpItem(RecentSearchItem item) async {
    await init();
    final current = List<RecentSearchItem>.from(recentsNotifier.value);
    current.removeWhere((e) => e.id == item.id);
    final updatedItem = RecentSearchItem(
      id: item.id,
      title: item.title,
      subtitle: item.subtitle,
      type: item.type,
      artworkUrl: item.artworkUrl,
      artist: item.artist,
      album: item.album,
      previewUrl: item.previewUrl,
      directStreamUrl: item.directStreamUrl,
      duration: item.duration,
      isExplicit: item.isExplicit,
      timestamp: DateTime.now(),
    );
    current.insert(0, updatedItem);
    recentsNotifier.value = current;
    await _persist();
  }

  Future<void> clearAll() async {
    await init();
    recentsNotifier.value = [];
    await _persist();
  }
}
