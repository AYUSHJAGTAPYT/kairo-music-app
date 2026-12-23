import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'audio_player_service.dart';

class SponsorSegment {
  final double start;
  final double end;
  final String category;
  final String uuid;

  const SponsorSegment({
    required this.start,
    required this.end,
    required this.category,
    required this.uuid,
  });

  Duration get startDuration => Duration(milliseconds: (start * 1000).toInt());
  Duration get endDuration => Duration(milliseconds: (end * 1000).toInt());
  Duration get skippedDuration => endDuration - startDuration;
}

class SponsorSkipEvent {
  final SponsorSegment segment;
  final Duration previousPosition;
  final String songTitle;

  const SponsorSkipEvent({
    required this.segment,
    required this.previousPosition,
    required this.songTitle,
  });
}

class SponsorBlockService {
  static final SponsorBlockService _instance = SponsorBlockService._internal();
  factory SponsorBlockService() => _instance;
  SponsorBlockService._internal();

  static const String _prefEnabledKey = "kairo_sponsorblock_enabled";
  static const String _legacyPrefEnabledKey = "spotify_sponsorblock_enabled";

  bool _enabled = true;
  final Map<String, List<SponsorSegment>> _cache = {};
  String? _activeVideoId;
  String? _activeTitle;
  List<SponsorSegment> _activeSegments = [];
  final Set<String> _ignoredUuids = {};
  StreamSubscription? _posSub;

  final StreamController<SponsorSkipEvent> _skipController = StreamController<SponsorSkipEvent>.broadcast();
  Stream<SponsorSkipEvent> get onSkipStream => _skipController.stream;

  bool get isEnabled => _enabled;
  String? get activeVideoId => _activeVideoId;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _enabled = prefs.getBool(_prefEnabledKey) ?? prefs.getBool(_legacyPrefEnabledKey) ?? true;

    // Listen to position stream to trigger in-track skips
    final audioService = AudioPlayerService();
    _posSub?.cancel();
    _posSub = audioService.player.positionStream.listen((pos) {
      if (!_enabled || _activeSegments.isEmpty) return;
      _checkPosition(pos, audioService);
    });
  }

  Future<void> setEnabled(bool value) async {
    _enabled = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefEnabledKey, value);
    debugPrint("[SponsorBlock] Enabled set to: $value");
  }

  /// Sets the active track and fetches skip segments
  Future<void> onTrackChanged({
    required String title,
    required String? videoId,
  }) async {
    _activeTitle = title;
    _activeVideoId = videoId;
    _activeSegments = [];
    _ignoredUuids.clear();

    if (!_enabled || videoId == null || videoId.isEmpty) return;

    final segments = await getSegments(videoId);
    if (_activeVideoId != videoId) return;
    _activeSegments = segments;

    // If an intro segment starts at 0.0, skip immediately before sound begins
    if (_activeSegments.isNotEmpty) {
      final intro = _activeSegments.firstWhere(
        (s) => s.start <= 1.0 && s.end > 2.0 && !_ignoredUuids.contains(s.uuid),
        orElse: () => const SponsorSegment(start: -1, end: -1, category: '', uuid: ''),
      );

      if (intro.start >= 0 && _activeVideoId == videoId) {
        debugPrint("[SponsorBlock] Skipping intro dialogue (${intro.start}s -> ${intro.end}s) on '$title'");
        _triggerSkip(intro, AudioPlayerService(), Duration.zero);
      }
    }
  }

  Future<List<SponsorSegment>> getSegments(String videoId) async {
    if (_cache.containsKey(videoId)) {
      return _cache[videoId]!;
    }

    try {
      final uri = Uri.https('sponsor.ajay.app', '/api/skipSegments', {
        'videoID': videoId,
        'categories': '["music_offtopic"]',
      });
      final resp = await http.get(uri, headers: {
        "User-Agent": "Kairo-Player-SponsorBlock/1.0",
      }).timeout(const Duration(seconds: 3));

      if (resp.statusCode == 200) {
        final List<dynamic> list = jsonDecode(resp.body);
        final segments = <SponsorSegment>[];
        for (final item in list) {
          final seg = item['segment'] as List<dynamic>?;
          if (seg != null && seg.length >= 2) {
            final start = (seg[0] as num).toDouble();
            final end = (seg[1] as num).toDouble();
            final uuid = (item['UUID'] ?? item['uuid'] ?? '').toString();
            segments.add(SponsorSegment(
              start: start,
              end: end,
              category: item['category']?.toString() ?? 'music_offtopic',
              uuid: uuid,
            ));
          }
        }
        _cache[videoId] = segments;
        return segments;
      } else if (resp.statusCode == 404) {
        // Explicit 404 means no segments exist for this video
        _cache[videoId] = [];
      }
    } catch (_) {
      // Do not cache transient offline / network failures
    }

    return [];
  }

  void _checkPosition(Duration pos, AudioPlayerService audioService) {
    final posSec = pos.inMilliseconds / 1000.0;
    for (final seg in _activeSegments) {
      if (_ignoredUuids.contains(seg.uuid)) continue;
      // If position is within the segment (with 0.3s tolerance)
      if (posSec >= seg.start && posSec < seg.end - 0.5) {
        _triggerSkip(seg, audioService, pos);
        break;
      }
    }
  }

  void _triggerSkip(SponsorSegment seg, AudioPlayerService audioService, Duration prevPos) {
    _ignoredUuids.add(seg.uuid);
    final target = seg.endDuration;
    audioService.seek(target);

    _skipController.add(SponsorSkipEvent(
      segment: seg,
      previousPosition: prevPos,
      songTitle: _activeTitle ?? 'Track',
    ));
    debugPrint("[SponsorBlock] Auto-skipped to ${target.inSeconds}s (saved ${seg.skippedDuration.inSeconds}s of dialogue)");
  }

  /// Undo the last skip if the user taps "Undo"
  void undoSkip(SponsorSkipEvent event) {
    _ignoredUuids.add(event.segment.uuid);
    AudioPlayerService().seek(event.previousPosition);
    debugPrint("[SponsorBlock] User undid skip, returned to ${event.previousPosition.inSeconds}s");
  }

  void dispose() {
    _posSub?.cancel();
    _skipController.close();
  }
}
