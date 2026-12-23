import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show ScaffoldMessenger, SnackBar, Text;
import 'package:just_audio/just_audio.dart';
import 'package:audio_service/audio_service.dart';
import 'spotify_audio_handler.dart';
import 'subscription_service.dart';
import '../widgets/subscription_paywall_modal.dart';
import '../main.dart';
import 'package:flutter_new_pipe_extractor/flutter_new_pipe_extractor.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yt_exp;
import 'playback_proxy_server.dart';
import 'saavn_audio_service.dart';
import 'sponsorblock_service.dart';
import 'playback_effects_service.dart';
import 'download_manager_service.dart';

class TrackMetadata {
  final String title;
  final String artist;
  final String album;
  final String? artworkUrl;
  final String? assetArtwork;
  final String? previewUrl;
  final String? directStreamUrl;
  final Duration? duration;

  const TrackMetadata({
    required this.title,
    required this.artist,
    this.album = '',
    this.artworkUrl,
    this.assetArtwork,
    this.previewUrl,
    this.directStreamUrl,
    this.duration,
  });
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TrackMetadata &&
          runtimeType == other.runtimeType &&
          title == other.title &&
          artist == other.artist &&
          album == other.album &&
          artworkUrl == other.artworkUrl &&
          assetArtwork == other.assetArtwork &&
          directStreamUrl == other.directStreamUrl;

  @override
  int get hashCode => Object.hash(title, artist, album, artworkUrl, assetArtwork, directStreamUrl);
}

class AudioPlayerService {
  static final AudioPlayerService _instance = AudioPlayerService._internal();
  factory AudioPlayerService() => _instance;

  final AndroidEqualizer? _androidEqualizer;
  late final AudioPlayer _player;
  final PlaybackProxyServer _proxyServer = PlaybackProxyServer();
  yt_exp.YoutubeExplode? _yt;

  TrackMetadata? _currentTrack;
  bool _isLoading = false;
  bool _newPipeInitialized = false;
  int _playRequestId = 0;
  StreamSubscription<PlayerState>? _stateSyncSub;
  StreamSubscription<Duration>? _posSyncSub;
  StreamSubscription<Duration>? _bufSyncSub;
  final StreamController<TrackMetadata> _trackUpdateController = StreamController<TrackMetadata>.broadcast();
  final StreamController<String> _playbackNoticeController = StreamController<String>.broadcast();

  static final RegExp _officialMusicRegex = RegExp(
    r"official\s(video|audio|music\svideo|lyric\svideo|visualizer)",
    caseSensitive: false,
  );

  AudioPlayerService._internal()
      : _androidEqualizer = Platform.isAndroid ? AndroidEqualizer() : null {
    _player = _androidEqualizer != null
        ? AudioPlayer(audioPipeline: AudioPipeline(androidAudioEffects: [_androidEqualizer]))
        : AudioPlayer();
    _initBackend();
    _initAudioServiceSync();
  }

  AndroidEqualizer? get androidEqualizer => _androidEqualizer;
  Stream<String> get playbackNoticeStream => _playbackNoticeController.stream;

  void _initAudioServiceSync() {
    _stateSyncSub = _player.playerStateStream.listen((_) => _syncPlaybackStateToHandler());
    _posSyncSub = _player.positionStream.listen((_) => _syncPlaybackStateToHandler());
    _bufSyncSub = _player.bufferedPositionStream.listen((_) => _syncPlaybackStateToHandler());
  }

  void _syncPlaybackStateToHandler() {
    if (!SpotifyAudioHandler.isInitialized) return;
    final processingState = switch (_player.processingState) {
      ProcessingState.idle => AudioProcessingState.idle,
      ProcessingState.loading => AudioProcessingState.loading,
      ProcessingState.buffering => AudioProcessingState.buffering,
      ProcessingState.ready => AudioProcessingState.ready,
      ProcessingState.completed => AudioProcessingState.completed,
    };
    SpotifyAudioHandler.instance.updatePlaybackState(
      playing: _player.playing,
      processingState: processingState,
      position: _player.position,
      bufferedPosition: _player.bufferedPosition,
      speed: _player.speed,
    );
  }

  Future<void> _initBackend() async {
    // 0. Initialize SponsorBlock, PlaybackEffects & saved EQ/speed
    try {
      await SponsorBlockService().init();
      await PlaybackEffectsService().init();
      await PlaybackEffectsService().applySavedEffects(_player, _androidEqualizer);
    } catch (e) {
      debugPrint("Effects init error: $e");
    }

    // 1. Initialize Spotube-style local HTTP playback proxy
    try {
      await _proxyServer.ensureStarted();
    } catch (e) {
      debugPrint("Error initializing PlaybackProxyServer: $e");
    }

    // 2. Initialize NewPipeExtractor on Android
    if (Platform.isAndroid && !_newPipeInitialized) {
      try {
        await NewPipeExtractor.init();
        _newPipeInitialized = true;
        debugPrint("NewPipeExtractor initialized successfully");
      } catch (e) {
        debugPrint("NewPipeExtractor init error: $e");
      }
    }
  }

  AudioPlayer get player => _player;
  static final HttpClient _metaClient = HttpClient()..connectionTimeout = const Duration(seconds: 4);

  Future<String?> _resolveOfficialArtwork(String title, String artist) async {
    // 1. Try iTunes Music API (600x600 official label artwork)
    try {
      final itunesUrl = 'https://itunes.apple.com/search?media=music&limit=1&term=${Uri.encodeComponent("$title $artist")}';
      final req = await _metaClient.getUrl(Uri.parse(itunesUrl)).timeout(const Duration(seconds: 2));
      final resp = await req.close().timeout(const Duration(seconds: 3));
      if (resp.statusCode == 200) {
        final body = await resp.transform(utf8.decoder).join().timeout(const Duration(seconds: 3));
        final json = jsonDecode(body);
        final results = json['results'] as List<dynamic>?;
        if (results != null && results.isNotEmpty) {
          final first = results.first as Map<String, dynamic>;
          final img = first['artworkUrl100'] as String?;
          if (img != null && img.isNotEmpty) {
            return img.replaceAll('100x100bb', '600x600bb');
          }
        }
      }
    } catch (_) {}

    // 2. Try JioSaavn CDN
    try {
      final query = Uri.encodeComponent("$title $artist");
      final url = 'https://www.jiosaavn.com/api.php?__call=search.getResults&_format=json&_marker=0&cc=in&includeMetaTags=1&q=$query';
      final req = await _metaClient.getUrl(Uri.parse(url)).timeout(const Duration(seconds: 2));
      final resp = await req.close().timeout(const Duration(seconds: 3));
      if (resp.statusCode == 200) {
        final body = await resp.transform(utf8.decoder).join().timeout(const Duration(seconds: 3));
        final json = jsonDecode(body);
        final results = json['results'] as List<dynamic>?;
        if (results != null && results.isNotEmpty) {
          final first = results.first as Map<String, dynamic>;
          final img = (first['image'] ?? first['more_info']?['image']) as String?;
          if (img != null && img.isNotEmpty) {
            return img.replaceAll('150x150', '500x500');
          }
        }
      }
    } catch (_) {}

    return null;
  }

  TrackMetadata? get currentTrack => _currentTrack;
  bool get isLoading => _isLoading;

  Stream<PlayerState> get playerStateStream => _player.playerStateStream;
  Stream<Duration> get positionStream => _player.positionStream;
  Stream<Duration?> get durationStream => _player.durationStream;
  Stream<TrackMetadata> get trackUpdateStream => _trackUpdateController.stream;

  /// Spotube Candidate Scoring Algorithm:
  /// Evaluates YouTube video candidates to select the exact studio audio matching target track
  double _scoreCandidate({
    required String candidateTitle,
    required String candidateChannel,
    required int candidateDurationSec,
    required String targetTitle,
    required String targetArtist,
    Duration? targetDuration,
  }) {
    double score = 0;
    final cTitle = candidateTitle.toLowerCase();
    final cChannel = candidateChannel.toLowerCase();
    final tTitle = targetTitle.toLowerCase();
    final tArtist = targetArtist.toLowerCase();

    // 1. Channel artist match
    if (cChannel.contains(tArtist) || tArtist.contains(cChannel)) {
      score += 2.0;
    }

    // 2. Title contains artist
    if (cTitle.contains(tArtist)) {
      score += 2.0;
    }

    // 3. Title contains track title
    if (cTitle.contains(tTitle)) {
      score += 4.0;
    }

    // 4. Official audio/video tag
    if (_officialMusicRegex.hasMatch(cTitle)) {
      score += 2.0;
    }

    // 5. Duration tolerance check (penalty if video is excessively long, e.g. 10hr loop or live podcast)
    if (targetDuration != null && targetDuration.inSeconds > 30) {
      final diff = (candidateDurationSec - targetDuration.inSeconds).abs();
      if (diff <= 5) {
        score += 3.0; // Near-perfect match
      } else if (diff <= 15) {
        score += 2.0;
      } else if (diff > 120) {
        score -= 5.0; // Major penalty for full concerts, compilations, or extended cuts
      }
    }

    return score;
  }

  /// Plays a track using Spotube's professional multi-source audio pipeline:
  /// 1. Direct 320kbps CD lossless stream (if present from JioSaavn CDN)
  /// 2. SaavnAudioService lookup (Indian/South Asian catalog)
  /// 3. Spotube SourcedTrack Candidate Matcher via NewPipe (scored against artist, title, duration)
  /// 4. YoutubeExplode proxied audio stream with Android mobile headers
  /// 5. NEVER cuts off at 30 seconds — 100% full duration guarantee
  Future<bool> _hasInternetConnection() async {
    try {
      final result = await InternetAddress.lookup('dns.google').timeout(const Duration(milliseconds: 1200));
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<bool> playTrack({
    required String title,
    required String artist,
    String? artworkUrl,
    String? assetArtwork,
    String album = '',
    String? videoId,
    String? previewUrl,
    String? directStreamUrl,
    Duration? duration,
  }) async {
    // Hard Engine Paywall Shield: Downloaded & online tracks BOTH require an active membership
    final sub = SubscriptionService.instance.currentSubscription;
    if (sub == null || !sub.isActive) {
      debugPrint("ENGINE PAYWALL SHIELD: Playback blocked for '$title'. Subscription is not active.");
      final ctx = MyApp.navigatorKey.currentContext;
      await _player.stop();
      _isLoading = false;
      if (ctx != null && ctx.mounted) {
        SubscriptionPaywallModal.show(ctx);
      }
      return false;
    }

    final requestId = ++_playRequestId;

    try {
      _isLoading = true;
      _currentTrack = TrackMetadata(
        title: title,
        artist: artist,
        album: album,
        artworkUrl: artworkUrl,
        assetArtwork: assetArtwork,
        previewUrl: previewUrl,
        directStreamUrl: directStreamUrl,
        duration: duration,
      );
      if (!_trackUpdateController.isClosed) {
        _trackUpdateController.add(_currentTrack!);
      }

      String? chosenStreamUrl;
      String? resolvedVideoId = videoId;

      // -1. Offline Cache Check FIRST: If downloaded locally (valid > 1KB file), play immediately with zero network wait
      final offlineFile = DownloadManagerService.instance.getOfflineAudioFile(title, artist);
      if (offlineFile != null && offlineFile.existsSync()) {
        chosenStreamUrl = offlineFile.path;
        debugPrint("Spotube Engine: [OFFLINE HIT] Playing local audio file for '$title': $chosenStreamUrl");
      }

      // If not cached offline, check fast connectivity before running 25s+ online extraction waterfall
      if (chosenStreamUrl == null) {
        final hasNet = await _hasInternetConnection();
        if (requestId != _playRequestId) return false;

        if (!hasNet) {
          _isLoading = false;
          if (!_playbackNoticeController.isClosed) {
            _playbackNoticeController.add("You're offline. Only downloaded tracks can play without internet.");
          }
          try {
            final ctx = MyApp.navigatorKey.currentContext;
            if (ctx != null && ctx.mounted) {
              ScaffoldMessenger.of(ctx)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  const SnackBar(
                    content: Text("You're offline — download songs first to listen without internet."),
                    duration: Duration(seconds: 3),
                  ),
                );
            }
          } catch (_) {}
          return false;
        }

        // Resolve official 1:1 HD studio artwork asynchronously only when online & missing
        if (artworkUrl == null || artworkUrl.isEmpty) {
          _resolveOfficialArtwork(title, artist).then((resolved) {
            if (requestId != _playRequestId) return;
            if (resolved != null && resolved.isNotEmpty && _currentTrack?.title == title) {
              _currentTrack = TrackMetadata(
                title: _currentTrack!.title,
                artist: _currentTrack!.artist,
                album: _currentTrack!.album,
                artworkUrl: resolved,
                assetArtwork: _currentTrack!.assetArtwork,
                previewUrl: _currentTrack!.previewUrl,
                directStreamUrl: _currentTrack!.directStreamUrl,
                duration: _currentTrack!.duration,
              );
              if (!_trackUpdateController.isClosed) {
                _trackUpdateController.add(_currentTrack!);
              }
            }
          }).catchError((_) {});
        }

        // Ensure local proxy server is running for streamed tracks
        await _proxyServer.ensureStarted();
        if (requestId != _playRequestId) return false;
      }

      // 0. Use Direct Spotube 320kbps Lossless Stream if provided
      if (chosenStreamUrl == null && directStreamUrl != null && directStreamUrl.isNotEmpty) {
        chosenStreamUrl = directStreamUrl;
      }

      // 1. High-Fidelity Full-Length Stream via JioSaavn CDN
      if (chosenStreamUrl == null) {
        try {
          final saavnStream = await SaavnAudioService.findFullTrack(title, artist);
          if (requestId != _playRequestId) return false;
          if (saavnStream != null) {
            chosenStreamUrl = saavnStream.streamUrl;
            final resolvedArtwork = (artworkUrl != null && artworkUrl.isNotEmpty) ? artworkUrl : saavnStream.artworkUrl;
            _currentTrack = TrackMetadata(
              title: title,
              artist: artist,
              album: saavnStream.album ?? album,
              artworkUrl: resolvedArtwork,
              assetArtwork: assetArtwork,
              previewUrl: previewUrl,
              directStreamUrl: saavnStream.streamUrl,
              duration: saavnStream.duration,
            );
            if (!_trackUpdateController.isClosed) {
              _trackUpdateController.add(_currentTrack!);
            }
          }
        } catch (e) {
          debugPrint("Spotube Engine: JioSaavn provider check error: $e");
        }
      }

      // 2. Spotube Candidate Scoring & Extraction via NewPipe on Android
      if (chosenStreamUrl == null && Platform.isAndroid) {
        try {
          if (!_newPipeInitialized) {
            await _initBackend();
            if (requestId != _playRequestId) return false;
          }

          String? targetId = videoId;

          if (targetId == null || targetId.isEmpty) {
            final query = "$title $artist audio";
            debugPrint("Spotube Engine: Querying NewPipe candidate pool for '$query'...");
            final searchResults = await NewPipeExtractor.search(
              query,
              contentFilters: [SearchContentFilters.videos],
            ).timeout(const Duration(seconds: 4));
            if (requestId != _playRequestId) return false;

            final videoItems = searchResults.whereType<VideoSearchResultItem>().toList();

            if (videoItems.isNotEmpty) {
              // Apply Spotube candidate ranking
              final scoredCandidates = videoItems.map((item) {
                final score = _scoreCandidate(
                  candidateTitle: item.name,
                  candidateChannel: item.uploaderName,
                  candidateDurationSec: item.duration,
                  targetTitle: title,
                  targetArtist: artist,
                  targetDuration: duration,
                );
                return {'item': item, 'score': score};
              }).toList();

              scoredCandidates.sort((a, b) => (b['score'] as double).compareTo(a['score'] as double));
              final bestCandidate = scoredCandidates.first['item'] as VideoSearchResultItem;

              final uri = Uri.tryParse(bestCandidate.url);
              if (uri != null && uri.queryParameters.containsKey("v")) {
                targetId = uri.queryParameters["v"];
              } else if (bestCandidate.url.contains("v=")) {
                targetId = bestCandidate.url.split("v=").last.split("&").first;
              } else {
                targetId = bestCandidate.url.split("/").last;
              }
              debugPrint("Spotube Engine: Best candidate scored ${scoredCandidates.first['score']}: '${bestCandidate.name}' ($targetId)");
            }
          }

          if (targetId != null && targetId.isNotEmpty) {
            resolvedVideoId = targetId;
            debugPrint("Spotube Engine: Fetching high-bitrate stream for video ID $targetId");
            final videoInfo = await NewPipeExtractor.getVideoInfo(targetId).timeout(const Duration(seconds: 5));
            if (requestId != _playRequestId) return false;
            if (videoInfo.audioStreams.isNotEmpty) {
              final audioStreams = List<AudioStream>.from(videoInfo.audioStreams);
              audioStreams.sort((a, b) => b.bitrate.compareTo(a.bitrate));
              final rawStreamUrl = audioStreams.first.content;
              // Route through local proxy to prevent GoogleVideo HTTP 403 Forbidden
              chosenStreamUrl = _proxyServer.getProxiedUrl(rawStreamUrl);
              debugPrint("Spotube Engine: Routing NewPipe stream via proxy (${audioStreams.first.bitrate} bps): $chosenStreamUrl");
            }
          }
        } catch (e) {
          debugPrint("Spotube Engine: NewPipe extraction error: $e");
        }
      }

      // 3. Fallback to YoutubeExplode Candidate Ranking
      if (chosenStreamUrl == null) {
        try {
          _yt ??= yt_exp.YoutubeExplode();
          final results = await _yt!.search.search(
            "$title $artist audio",
            filter: yt_exp.TypeFilters.video,
          ).timeout(const Duration(seconds: 4));
          if (requestId != _playRequestId) return false;

          if (results.isNotEmpty) {
            // Rank YouTubeExplode results
            final scored = results.map((v) {
              final score = _scoreCandidate(
                candidateTitle: v.title,
                candidateChannel: v.author,
                candidateDurationSec: v.duration?.inSeconds ?? 180,
                targetTitle: title,
                targetArtist: artist,
                targetDuration: duration,
              );
              return {'video': v, 'score': score};
            }).toList();

            scored.sort((a, b) => (b['score'] as double).compareTo(a['score'] as double));
            final bestVideo = scored.first['video'] as yt_exp.Video;
            resolvedVideoId = bestVideo.id.value;

            final manifest = await _yt!.videos.streamsClient.getManifest(
              bestVideo.id,
              ytClients: [yt_exp.YoutubeApiClient.android],
            ).timeout(const Duration(seconds: 4));
            if (requestId != _playRequestId) return false;

            final audioInfo = manifest.audioOnly.withHighestBitrate();
            chosenStreamUrl = _proxyServer.getProxiedUrl(audioInfo.url.toString());
            debugPrint("Spotube Engine: Routing YoutubeExplode stream via proxy: $chosenStreamUrl");
          }
        } catch (e) {
          debugPrint("Spotube Engine: YoutubeExplode fallback error: $e");
        }
      }

      // 4. Secondary Cleaned YouTube Search Fallback
      if (chosenStreamUrl == null) {
        try {
          _yt ??= yt_exp.YoutubeExplode();
          final results = await _yt!.search.search(
            "$title audio",
            filter: yt_exp.TypeFilters.video,
          ).timeout(const Duration(seconds: 3));

          if (results.isNotEmpty) {
            final manifest = await _yt!.videos.streamsClient.getManifest(
              results.first.id,
              ytClients: [yt_exp.YoutubeApiClient.android],
            ).timeout(const Duration(seconds: 4));

            final audioInfo = manifest.audioOnly.withHighestBitrate();
            chosenStreamUrl = _proxyServer.getProxiedUrl(audioInfo.url.toString());
            debugPrint("Spotube Engine: Resolved alternate YouTube stream: $chosenStreamUrl");
          }
        } catch (_) {}
      }

      if (requestId != _playRequestId) return false;

      if (chosenStreamUrl == null) {
        debugPrint("Spotube Engine: No full-length stream found for '$title $artist'");
        if (requestId == _playRequestId) _isLoading = false;
        return false;
      }

      // Apply ReplayGain Volume Normalization & cancel any stale fade
      PlaybackEffectsService().cancelActiveFade();
      await PlaybackEffectsService().applyVolume(_player);
      if (requestId != _playRequestId) return false;

      // Update System Notification, Lock Screen & Bluetooth Earbud metadata
      final current = _currentTrack;
      final resolvedAlbum = (current?.album.isNotEmpty == true) ? current!.album : (album.isNotEmpty ? album : 'Kairo');
      final currentArt = current?.artworkUrl;
      final resolvedArtwork = (currentArt != null && currentArt.isNotEmpty)
          ? currentArt
          : (artworkUrl ?? '');

      if (SpotifyAudioHandler.isInitialized) {
        SpotifyAudioHandler.instance.updateTrackMetadata(
          title: current?.title ?? title,
          artist: current?.artist ?? artist,
          album: resolvedAlbum,
          artworkUrl: resolvedArtwork,
          duration: duration,
        );
      }

      // Set audio source (support both remote URI and offline local storage file)
      if (chosenStreamUrl.startsWith('http://') || chosenStreamUrl.startsWith('https://')) {
        await _player.setAudioSource(
          AudioSource.uri(
            Uri.parse(chosenStreamUrl),
          ),
        );
      } else {
        await _player.setAudioSource(
          AudioSource.file(chosenStreamUrl),
        );
      }
      if (requestId != _playRequestId) return false;

      // Crossfade fade-in if enabled
      final crossfadeSec = PlaybackEffectsService().crossfadeSeconds;
      if (crossfadeSec > 0) {
        unawaited(PlaybackEffectsService().fadeIn(_player, Duration(seconds: crossfadeSec.clamp(1, 3))));
      }

      await _player.play();

      // Trigger SponsorBlock detection for active track
      SponsorBlockService().onTrackChanged(
        title: title,
        videoId: resolvedVideoId,
      );
      _isLoading = false;
      return true;
    } catch (e) {
      debugPrint("Fatal error in playTrack: $e");
      _isLoading = false;
      return false;
    }
  }

  Future<void> pause() async {
    await _player.pause();
  }

  Future<void> resume() async {
    final sub = SubscriptionService.instance.currentSubscription;
    if (sub == null || !sub.isActive) {
      debugPrint("ENGINE PAYWALL SHIELD: Resume blocked. Subscription is not active.");
      final ctx = MyApp.navigatorKey.currentContext;
      await _player.stop();
      if (ctx != null && ctx.mounted) {
        SubscriptionPaywallModal.show(ctx);
      }
      return;
    }
    await _player.play();
  }

  Future<void> seek(Duration position) async {
    await _player.seek(position);
  }

  Future<void> stop() async {
    await _player.stop();
  }

  void dispose() {
    _stateSyncSub?.cancel();
    _posSyncSub?.cancel();
    _bufSyncSub?.cancel();
    _player.dispose();
    _proxyServer.stop();
    _yt?.close();
    _trackUpdateController.close();
    _playbackNoticeController.close();
  }
}
