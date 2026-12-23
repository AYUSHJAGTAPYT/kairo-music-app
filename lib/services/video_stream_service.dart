import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yt_exp;
import 'package:flutter_new_pipe_extractor/flutter_new_pipe_extractor.dart';
import 'playback_proxy_server.dart';

class VideoStreamInfo {
  final String videoId;
  final String title;
  final String videoUrl;
  final String qualityLabel;
  final int width;
  final int height;
  final Duration duration;

  const VideoStreamInfo({
    required this.videoId,
    required this.title,
    required this.videoUrl,
    required this.qualityLabel,
    required this.width,
    required this.height,
    required this.duration,
  });
}

class VideoStreamService {
  static final VideoStreamService _instance = VideoStreamService._internal();
  factory VideoStreamService() => _instance;

  yt_exp.YoutubeExplode? _yt;
  final PlaybackProxyServer _proxyServer = PlaybackProxyServer();
  final Map<String, VideoStreamInfo> _cache = {};

  VideoStreamService._internal();

  String? getCachedVideoId(String title, String artist) {
    for (final key in _cache.keys) {
      if (key.startsWith("${title}_${artist}_".toLowerCase())) {
        return _cache[key]?.videoId;
      }
    }
    return null;
  }

  /// Resolve a global playable video stream for any track by title and artist
  Future<VideoStreamInfo?> resolveVideoStream({
    required String title,
    required String artist,
    String? preferredVideoId,
    String quality = '720p',
  }) async {
    final cacheKey = "${title}_${artist}_$quality".toLowerCase();
    if (_cache.containsKey(cacheKey)) {
      return _cache[cacheKey];
    }

    try {
      await _proxyServer.ensureStarted();
      _yt ??= yt_exp.YoutubeExplode();

      String targetVideoId = preferredVideoId ?? '';

      // If no video ID supplied, search for the official music video / video
      if (targetVideoId.isEmpty) {
        final query = "$title $artist official music video";
        final searchResults = await _yt!.search.search(
          query,
          filter: yt_exp.TypeFilters.video,
        ).timeout(const Duration(seconds: 5));

        if (searchResults.isEmpty) {
          // Fallback query
          final fallbackResults = await _yt!.search.search(
            "$title $artist video",
            filter: yt_exp.TypeFilters.video,
          ).timeout(const Duration(seconds: 4));
          if (fallbackResults.isNotEmpty) {
            targetVideoId = fallbackResults.first.id.value;
          }
        } else {
          targetVideoId = searchResults.first.id.value;
        }
      }

      if (targetVideoId.isEmpty) return null;

      // Fetch stream manifest from YouTube with Android client for maximum stability
      final manifest = await _yt!.videos.streamsClient.getManifest(
        targetVideoId,
        ytClients: [yt_exp.YoutubeApiClient.android, yt_exp.YoutubeApiClient.mweb],
      ).timeout(const Duration(seconds: 6));

      // 1. Prefer muxed streams (contains both video and audio in a single stream)
      final muxedStreams = manifest.muxed.sortByVideoQuality();
      yt_exp.MuxedStreamInfo? chosenMuxed;

      if (muxedStreams.isNotEmpty) {
        // Try finding requested quality or closest lower
        chosenMuxed = muxedStreams.firstWhere(
          (s) => s.qualityLabel.contains('720') || s.qualityLabel.contains('480'),
          orElse: () => muxedStreams.first,
        );
      }

      if (chosenMuxed != null) {
        final proxiedUrl = _proxyServer.getProxiedUrl(chosenMuxed.url.toString());
        final videoInfo = VideoStreamInfo(
          videoId: targetVideoId,
          title: title,
          videoUrl: proxiedUrl,
          qualityLabel: chosenMuxed.qualityLabel,
          width: chosenMuxed.videoResolution.width,
          height: chosenMuxed.videoResolution.height,
          duration: Duration.zero,
        );
        if (_cache.length > 30) _cache.remove(_cache.keys.first);
        _cache[cacheKey] = videoInfo;
        debugPrint("[VideoStreamService] Resolved muxed video stream (${chosenMuxed.qualityLabel}): $proxiedUrl");
        return videoInfo;
      }

      // 2. Fallback to videoOnly streams
      final videoOnlyStreams = manifest.videoOnly.sortByVideoQuality();
      if (videoOnlyStreams.isNotEmpty) {
        final chosenVideo = videoOnlyStreams.firstWhere(
          (s) => s.qualityLabel.contains('720') || s.qualityLabel.contains('480'),
          orElse: () => videoOnlyStreams.first,
        );
        final proxiedUrl = _proxyServer.getProxiedUrl(chosenVideo.url.toString());
        final videoInfo = VideoStreamInfo(
          videoId: targetVideoId,
          title: title,
          videoUrl: proxiedUrl,
          qualityLabel: chosenVideo.qualityLabel,
          width: chosenVideo.videoResolution.width,
          height: chosenVideo.videoResolution.height,
          duration: Duration.zero,
        );
        if (_cache.length > 30) _cache.remove(_cache.keys.first);
        _cache[cacheKey] = videoInfo;
        debugPrint("[VideoStreamService] Resolved video-only stream (${chosenVideo.qualityLabel}): $proxiedUrl");
        return videoInfo;
      }

      // 3. Fallback to NewPipe video streams on Android
      if (defaultTargetPlatform == TargetPlatform.android) {
        try {
          final pipeInfo = await NewPipeExtractor.getVideoInfo(targetVideoId).timeout(const Duration(seconds: 4));
          if (pipeInfo.videoStreams.isNotEmpty) {
            final pipeStream = pipeInfo.videoStreams.first;
            final proxiedUrl = _proxyServer.getProxiedUrl(pipeStream.content);
            final videoInfo = VideoStreamInfo(
              videoId: targetVideoId,
              title: title,
              videoUrl: proxiedUrl,
              qualityLabel: pipeStream.resolution,
              width: 1280,
              height: 720,
              duration: Duration.zero,
            );
            _cache[cacheKey] = videoInfo;
            return videoInfo;
          }
        } catch (_) {}
      }

      return null;
    } catch (e) {
      debugPrint("[VideoStreamService] Error resolving video stream for '$title $artist': $e");
      return null;
    }
  }

  void clearCache() {
    _cache.clear();
  }
}
