import 'services/spotify_audio_handler.dart';
import 'services/audio_device_service.dart';
import 'services/lyrics_service.dart';
import 'services/playback_effects_service.dart';
import 'services/sleep_timer_service.dart';
import 'services/download_manager_service.dart';
import 'widgets/listening_on_modal.dart';
import 'dart:async';
import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'services/audio_player_service.dart';
import 'services/search_service.dart';
import 'services/subscription_service.dart';
import 'widgets/subscription_paywall_modal.dart';
import 'main.dart';
import 'providers/user_session_provider.dart';

final audioPlayerServiceProvider = Provider<AudioPlayerService>((ref) {
  return AudioPlayerService();
});

final searchEngineServiceProvider = Provider<SearchEngineService>((ref) {
  return SearchEngineService();
});

final subscriptionServiceProvider = Provider<SubscriptionService>((ref) {
  return SubscriptionService.instance;
});

class CurrentTrackNotifier extends Notifier<TrackMetadata?> {
  StreamSubscription<TrackMetadata>? _sub;

  @override
  TrackMetadata? build() {
    final service = ref.watch(audioPlayerServiceProvider);
    _sub?.cancel();
    _sub = service.trackUpdateStream.listen((track) {
      state = track;
    });

    ref.onDispose(() {
      _sub?.cancel();
    });

    // If audio player already has an active track in memory, use it; otherwise null
    return service.currentTrack;
  }

  void setTrack(TrackMetadata? track) {
    state = track;
  }
}

final currentTrackProvider = NotifierProvider<CurrentTrackNotifier, TrackMetadata?>(CurrentTrackNotifier.new);

class IsPlayingNotifier extends Notifier<bool> {
  StreamSubscription<PlayerState>? _sub;

  @override
  bool build() {
    final service = ref.watch(audioPlayerServiceProvider);
    _sub?.cancel();
    _sub = service.playerStateStream.listen((state) {
      this.state = state.playing;
    });
    ref.onDispose(() {
      _sub?.cancel();
    });
    return service.player.playing;
  }

  void toggle() {
    final service = ref.read(audioPlayerServiceProvider);
    if (state) {
      service.pause();
    } else {
      final sub = SubscriptionService.instance.currentSubscription;
      if (sub == null || !sub.isActive) {
        service.player.stop();
        final ctx = MyApp.navigatorKey.currentContext;
        if (ctx != null && ctx.mounted) {
          SubscriptionPaywallModal.show(ctx);
        }
        return;
      }
      if (service.player.audioSource == null) {
        ref.read(playbackQueueProvider.notifier).playCurrent();
      } else {
        service.resume();
      }
    }
  }

  void setPlaying(bool playing) {
    state = playing;
  }
}

final isPlayingProvider = NotifierProvider<IsPlayingNotifier, bool>(IsPlayingNotifier.new);

class ProgressNotifier extends Notifier<double> {
  StreamSubscription<Duration>? _sub;

  @override
  double build() {
    final service = ref.watch(audioPlayerServiceProvider);
    _sub?.cancel();
    _sub = service.positionStream.listen((pos) {
      final dur = service.player.duration;
      if (dur != null && dur.inMilliseconds > 0) {
        state = (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0);
      }
    });
    ref.onDispose(() {
      _sub?.cancel();
    });

    final dur = service.player.duration;
    if (dur != null && dur.inMilliseconds > 0) {
      return (service.player.position.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0);
    }
    return 0.0;
  }

  void setProgress(double value) {
    state = value;
    final service = ref.read(audioPlayerServiceProvider);
    final dur = service.player.duration;
    if (dur != null) {
      final targetMs = (dur.inMilliseconds * value).round();
      service.seek(Duration(milliseconds: targetMs));
    }
  }
}

final progressProvider = NotifierProvider<ProgressNotifier, double>(ProgressNotifier.new);

final positionProvider = StreamProvider<Duration>((ref) {
  final service = ref.watch(audioPlayerServiceProvider);
  return service.positionStream;
});

final durationProvider = StreamProvider<Duration?>((ref) {
  final service = ref.watch(audioPlayerServiceProvider);
  return service.durationStream;
});

class IsLikedNotifier extends Notifier<bool> {
  @override
  bool build() {
    final track = ref.watch(currentTrackProvider);
    if (track == null) return false;
    final user = ref.watch(currentUserProvider).value;
    if (user != null) {
      final lower = track.title.trim().toLowerCase();
      return user.likedTracks.any((t) => (t['title'] as String? ?? '').trim().toLowerCase() == lower);
    }
    return false;
  }

  Future<bool> toggleTrack({
    required String title,
    required String artist,
    String? album,
    String? artworkUrl,
    int? durationSeconds,
    String? fullStreamUrl,
    String? previewUrl,
  }) async {
    final service = ref.read(userSessionServiceProvider);
    final nowLiked = await service.toggleLikeTrack(
      title: title,
      artist: artist,
      album: album,
      artworkUrl: artworkUrl,
      durationSeconds: durationSeconds,
      fullStreamUrl: fullStreamUrl,
      previewUrl: previewUrl,
    );
    ref.invalidate(currentUserProvider);
    final current = ref.read(currentTrackProvider);
    if (current != null && current.title.trim().toLowerCase() == title.trim().toLowerCase()) {
      state = nowLiked;
    }
    return nowLiked;
  }

  Future<bool> toggle() async {
    final track = ref.read(currentTrackProvider);
    if (track == null) return false;
    return toggleTrack(
      title: track.title,
      artist: track.artist,
      album: track.album,
      artworkUrl: track.artworkUrl,
      durationSeconds: track.duration?.inSeconds,
      fullStreamUrl: track.directStreamUrl,
      previewUrl: track.previewUrl,
    );
  }

  void setLiked(bool value) => state = value;
}
final isLikedProvider = NotifierProvider<IsLikedNotifier, bool>(IsLikedNotifier.new);

class IsShuffleNotifier extends Notifier<bool> {
  @override
  bool build() => false;
  void toggle() => state = !state;
}
final isShuffleProvider = NotifierProvider<IsShuffleNotifier, bool>(IsShuffleNotifier.new);

enum SpotifyRepeatMode { off, all, one }

class RepeatModeNotifier extends Notifier<SpotifyRepeatMode> {
  @override
  SpotifyRepeatMode build() => SpotifyRepeatMode.off;

  void cycle() {
    // Keep ExoPlayer LoopMode.off so PlaybackQueueNotifier handles Repeat One & Repeat All reliably across queue
    final service = ref.read(audioPlayerServiceProvider);
    service.player.setLoopMode(LoopMode.off);
    switch (state) {
      case SpotifyRepeatMode.off:
        state = SpotifyRepeatMode.all;
        break;
      case SpotifyRepeatMode.all:
        state = SpotifyRepeatMode.one;
        break;
      case SpotifyRepeatMode.one:
        state = SpotifyRepeatMode.off;
        break;
    }
  }
}
final repeatModeProvider = NotifierProvider<RepeatModeNotifier, SpotifyRepeatMode>(RepeatModeNotifier.new);

// Active Playback Queue Notifier (handles Next, Previous, Auto-Advance, Reorder, and Autoplay)
class PlaybackQueueNotifier extends Notifier<List<TrackMetadata>> {
  int _currentIndex = 0;
  String _sourceTitle = "Liked Songs";
  StreamSubscription<PlayerState>? _playerSub;
  StreamSubscription<Duration>? _crossfadeSub;
  bool _isAutoAdvancing = false;
  int _userQueuedCount = 0;
  int _queueVersion = 0;

  int get currentIndex => _currentIndex;
  String get sourceTitle => _sourceTitle;
  int get userQueuedCount => _userQueuedCount;

  @override
  List<TrackMetadata> build() {
    final service = ref.watch(audioPlayerServiceProvider);
    _playerSub?.cancel();

    if (SpotifyAudioHandler.isInitialized) {
      SpotifyAudioHandler.instance.onSkipToNext = () {
        skipNext();
      };
      SpotifyAudioHandler.instance.onSkipToPrevious = () {
        skipPrevious();
      };
      SpotifyAudioHandler.instance.onPlay = () async {
        await ref.read(audioPlayerServiceProvider).resume();
      };
      SpotifyAudioHandler.instance.onPause = () async {
        await ref.read(audioPlayerServiceProvider).pause();
      };
      SpotifyAudioHandler.instance.onStop = () async {
        await ref.read(audioPlayerServiceProvider).stop();
      };
      SpotifyAudioHandler.instance.onSeek = (pos) async {
        await ref.read(audioPlayerServiceProvider).seek(pos);
      };
      SpotifyAudioHandler.instance.onToggleLike = () {
        ref.read(isLikedProvider.notifier).toggle();
      };
      SpotifyAudioHandler.instance.onOpenDevices = () {
        final ctx = MyApp.navigatorKey.currentContext;
        if (ctx != null && ctx.mounted) {
          ListeningOnModal.show(ctx);
        }
      };
    }

    _playerSub = service.player.playerStateStream.listen((playerState) {
      if (playerState.processingState == ProcessingState.completed && !_isAutoAdvancing) {
        if (SleepTimerService().isEndOfTrack) {
          SleepTimerService().consumeEndOfTrackPause();
          return;
        }
        _isAutoAdvancing = true;
        final ver = _queueVersion;
        _handleAutoAdvance(ver).whenComplete(() {
          Future.delayed(const Duration(milliseconds: 600), () {
            _isAutoAdvancing = false;
          });
        });
      }
    });

    _crossfadeSub?.cancel();
    _crossfadeSub = service.player.positionStream.listen((pos) {
      final crossfadeSec = PlaybackEffectsService().crossfadeSeconds;
      if (crossfadeSec <= 0 || _isAutoAdvancing || !service.player.playing) return;
      if (SleepTimerService().isEndOfTrack) return;

      final duration = service.player.duration;
      if (duration != null && duration > Duration(seconds: crossfadeSec + 5)) {
        final remaining = duration - pos;
        if (remaining <= Duration(seconds: crossfadeSec) && remaining > const Duration(milliseconds: 300)) {
          _isAutoAdvancing = true;
          final ver = _queueVersion;
          PlaybackEffectsService().fadeOut(service.player, remaining).then((_) {
            if (ver != _queueVersion) return Future.value();
            return _handleAutoAdvance(ver);
          }).whenComplete(() {
            Future.delayed(const Duration(milliseconds: 600), () {
              _isAutoAdvancing = false;
            });
          });
        }
      }
    });

    ref.onDispose(() {
      _playerSub?.cancel();
      _crossfadeSub?.cancel();
    });

    return const <TrackMetadata>[];
  }

  void setQueue(List<TrackMetadata> newQueue, {int startIndex = 0, String sourceTitle = "Playlist"}) {
    _queueVersion++;
    _isAutoAdvancing = false;
    state = newQueue;
    _currentIndex = startIndex;
    _sourceTitle = sourceTitle;
    _userQueuedCount = 0;
    if (newQueue.isNotEmpty && startIndex >= 0 && startIndex < newQueue.length) {
      _playIndex(startIndex);
    }
  }

  Future<void> playSingleWithAutoplay(TrackMetadata track, {List<TrackMetadata>? initialRelated, String sourceTitle = "Song Radio"}) async {
    final ver = ++_queueVersion;
    _isAutoAdvancing = false;
    _currentIndex = 0;
    _sourceTitle = sourceTitle;
    _userQueuedCount = 0;
    if (initialRelated != null && initialRelated.isNotEmpty) {
      final filtered = initialRelated.where((t) => t.title.toLowerCase() != track.title.toLowerCase()).toList();
      state = [track, ...filtered];
    } else {
      state = [track];
    }

    _playIndex(0);

    // Asynchronously pre-fetch 8 related tracks only if online & queue wasn't replaced
    if (SubscriptionService.instance.isOffline) return;
    try {
      final searchEngine = ref.read(searchEngineServiceProvider);
      final artistTracks = await searchEngine.fetchArtistTopTracks(track.artist);
      if (ver != _queueVersion) return;

      final additional = artistTracks
          .where((cand) =>
              cand.title.trim().toLowerCase() != track.title.trim().toLowerCase() &&
              !state.any((s) => s.title.trim().toLowerCase() == cand.title.trim().toLowerCase()))
          .take(8)
          .map((t) => TrackMetadata(
                title: t.title,
                artist: t.artist,
                album: t.album.isNotEmpty ? t.album : "Song Radio",
                artworkUrl: t.artworkUrl,
                previewUrl: t.previewUrl,
                directStreamUrl: t.fullStreamUrl,
                duration: t.duration,
              ))
          .toList();

      if (additional.isNotEmpty && ver == _queueVersion) {
        state = [...state, ...additional];
      }
    } catch (_) {}
  }

  void addToQueue(TrackMetadata track) {
    if (state.isEmpty) {
      _queueVersion++;
      state = [track];
      _currentIndex = 0;
      _userQueuedCount = 0;
      _playIndex(0);
      return;
    }
    final insertIdx = (_currentIndex + 1 + _userQueuedCount).clamp(0, state.length);
    final list = List<TrackMetadata>.from(state);
    list.insert(insertIdx, track);
    _userQueuedCount++;
    state = list;
  }

  void playNext(TrackMetadata track) => addToQueue(track);

  void reorderUpcoming(int oldRelIndex, int newRelIndex) {
    final start = _currentIndex + 1;
    if (start >= state.length) return;
    final absOld = start + oldRelIndex;
    var absNew = start + newRelIndex;
    if (absOld < start || absOld >= state.length) return;
    final list = List<TrackMetadata>.from(state);
    final item = list.removeAt(absOld);
    if (absNew > absOld) absNew--;
    absNew = absNew.clamp(start, list.length);
    list.insert(absNew, item);
    state = list;
  }

  void removeUpcomingAt(int relIndex) {
    final absIdx = _currentIndex + 1 + relIndex;
    if (absIdx < 0 || absIdx >= state.length) return;
    final list = List<TrackMetadata>.from(state);
    list.removeAt(absIdx);
    if (relIndex < _userQueuedCount && _userQueuedCount > 0) {
      _userQueuedCount--;
    }
    state = list;
  }

  void playCurrent() {
    if (state.isNotEmpty && _currentIndex >= 0 && _currentIndex < state.length) {
      _playIndex(_currentIndex);
    }
  }

  void playIndex(int index) {
    if (index >= 0 && index < state.length) {
      _queueVersion++;
      final diff = index - _currentIndex;
      if (diff > 0 && diff <= _userQueuedCount) {
        _userQueuedCount -= diff;
      } else {
        _userQueuedCount = 0;
      }
      _currentIndex = index;
      _playIndex(index);
    }
  }

  void skipNext() {
    if (state.isEmpty) return;
    _queueVersion++;
    if (_userQueuedCount > 0 && _currentIndex + 1 < state.length) {
      _userQueuedCount--;
      _currentIndex++;
      _playIndex(_currentIndex);
      return;
    }
    final isShuffle = ref.read(isShuffleProvider);
    if (isShuffle && state.length > 1) {
      int nextIdx = _currentIndex;
      final rand = Random();
      while (nextIdx == _currentIndex) {
        nextIdx = rand.nextInt(state.length);
      }
      _currentIndex = nextIdx;
    } else {
      _currentIndex = (_currentIndex + 1) % state.length;
    }
    _playIndex(_currentIndex);
  }

  void skipPrevious() {
    final service = ref.read(audioPlayerServiceProvider);
    final pos = service.player.position;
    if (pos.inSeconds > 3) {
      service.seek(Duration.zero);
      return;
    }
    if (state.isEmpty) return;
    _queueVersion++;
    _currentIndex = (_currentIndex - 1 + state.length) % state.length;
    _playIndex(_currentIndex);
  }

  void clearQueue() {
    if (state.isEmpty) return;
    final safeIdx = _currentIndex.clamp(0, state.length - 1);
    final current = state[safeIdx];
    state = [current];
    _currentIndex = 0;
    _userQueuedCount = 0;
  }

  Future<void> _handleAutoAdvance(int expectedVersion) async {
    if (expectedVersion != _queueVersion) return;
    final repeatMode = ref.read(repeatModeProvider);
    final service = ref.read(audioPlayerServiceProvider);

    // 1. Repeat One
    if (repeatMode == SpotifyRepeatMode.one) {
      PlaybackEffectsService().cancelActiveFade();
      await PlaybackEffectsService().applyVolume(service.player);
      await service.seek(Duration.zero);
      await service.resume();
      return;
    }

    if (state.isEmpty) return;

    // Prioritize manually queued tracks before shuffle
    if (_userQueuedCount > 0 && _currentIndex < state.length - 1) {
      _userQueuedCount--;
      _currentIndex++;
      _playIndex(_currentIndex);
      return;
    }

    final isShuffle = ref.read(isShuffleProvider);
    if (isShuffle && state.length > 1) {
      int nextIdx = _currentIndex;
      final rand = Random();
      while (nextIdx == _currentIndex) {
        nextIdx = rand.nextInt(state.length);
      }
      _currentIndex = nextIdx;
      _playIndex(_currentIndex);
      return;
    }

    // 2. Play next in playlist / queue
    if (_currentIndex < state.length - 1) {
      _currentIndex++;
      _playIndex(_currentIndex);
      return;
    }

    // 3. Reached end of current queue
    if (repeatMode == SpotifyRepeatMode.all) {
      _currentIndex = 0;
      _playIndex(0);
      return;
    }

    // 4. Autoplay recommendations only when online
    if (SubscriptionService.instance.isOffline) {
      return;
    }
    await _triggerAutoplay(expectedVersion);
  }

  Future<void> _triggerAutoplay(int expectedVersion) async {
    final lastTrack = state.isNotEmpty ? state.last : null;
    if (lastTrack != null) {
      try {
        final searchEngine = ref.read(searchEngineServiceProvider);
        final artistTracks = await searchEngine.fetchArtistTopTracks(lastTrack.artist);
        if (expectedVersion != _queueVersion) return;
        final candidates = artistTracks.where((cand) =>
          !state.any((existing) => existing.title.trim().toLowerCase() == cand.title.trim().toLowerCase())
        ).toList();

        if (candidates.isNotEmpty) {
          final newTracks = candidates.map((t) => TrackMetadata(
            title: t.title,
            artist: t.artist,
            album: t.album.isNotEmpty ? t.album : "Song Radio",
            artworkUrl: t.artworkUrl,
            previewUrl: t.previewUrl,
            directStreamUrl: t.fullStreamUrl,
            duration: t.duration,
          )).toList();

          state = [...state, ...newTracks];
          _currentIndex++;
          _playIndex(_currentIndex);
          return;
        }

        final trending = await searchEngine.search("Bollywood Hits");
        if (expectedVersion != _queueVersion) return;
        final trendingCandidates = trending.tracks.where((cand) =>
          !state.any((existing) => existing.title.trim().toLowerCase() == cand.title.trim().toLowerCase())
        ).toList();

        if (trendingCandidates.isNotEmpty) {
          final newTracks = trendingCandidates.map((t) => TrackMetadata(
            title: t.title,
            artist: t.artist,
            album: "Recommended for You",
            artworkUrl: t.artworkUrl,
            previewUrl: t.previewUrl,
            directStreamUrl: t.fullStreamUrl,
            duration: t.duration,
          )).toList();

          state = [...state, ...newTracks];
          _currentIndex++;
          _playIndex(_currentIndex);
          return;
        }
      } catch (_) {}
    }

    // Do not infinitely restart failing song 0 offline
    if (expectedVersion == _queueVersion && !SubscriptionService.instance.isOffline && state.length > 1) {
      _currentIndex = 0;
      _playIndex(0);
    }
  }

  void _playIndex(int index) {
    if (index < 0 || index >= state.length) return;

    final sub = SubscriptionService.instance.currentSubscription;
    if (sub == null || !sub.isActive) {
      ref.read(audioPlayerServiceProvider).player.stop();
      final ctx = MyApp.navigatorKey.currentContext;
      if (ctx != null && ctx.mounted) {
        SubscriptionPaywallModal.show(ctx, onSubscribed: () {
          _playIndex(index);
        });
      }
      return;
    }

    _currentIndex = index;
    final track = state[index];
    if (SpotifyAudioHandler.isInitialized) {
      SpotifyAudioHandler.instance.updateTrackMetadata(
        title: track.title,
        artist: track.artist,
        album: track.album.isNotEmpty ? track.album : "Kairo",
        artworkUrl: track.artworkUrl,
        duration: track.duration,
      );
    }
    ref.read(currentTrackProvider.notifier).setTrack(track);
    ref.read(audioPlayerServiceProvider).playTrack(
      title: track.title,
      artist: track.artist,
      artworkUrl: track.artworkUrl,
      assetArtwork: track.assetArtwork,
      album: track.album,
      duration: track.duration,
      previewUrl: track.previewUrl,
      directStreamUrl: track.directStreamUrl,
    );

    SubscriptionService.instance.sendPlaybackTelemetry(
      trackTitle: track.title,
      artist: track.artist,
    );
  }
}

final playbackQueueProvider = NotifierProvider<PlaybackQueueNotifier, List<TrackMetadata>>(PlaybackQueueNotifier.new);

// Active Connected Device Provider (matching real hardware state)
class ConnectedDeviceNotifier extends Notifier<String> {
  StreamSubscription<AudioDeviceInfo>? _sub;

  @override
  String build() {
    final service = AudioDeviceService.instance;
    _sub?.cancel();
    _sub = service.deviceStream.listen((info) {
      state = info.deviceName;
    });
    ref.onDispose(() {
      _sub?.cancel();
    });
    service.refreshDeviceInfo().then((info) {
      state = info.deviceName;
    });
    return service.currentDevice.deviceName;
  }
  void selectDevice(String name) => state = name;
}
final connectedDeviceProvider = NotifierProvider<ConnectedDeviceNotifier, String>(ConnectedDeviceNotifier.new);

final audioHardwareInfoProvider = StreamProvider<AudioDeviceInfo>((ref) {
  return AudioDeviceService.instance.deviceStream;
});

// Audio Volume Provider (0.0 to 1.0)
class AudioVolumeNotifier extends Notifier<double> {
  @override
  double build() => 0.85;

  void setVolume(double val) {
    state = val.clamp(0.0, 1.0);
    ref.read(audioPlayerServiceProvider).player.setVolume(state);
  }
}
final audioVolumeProvider = NotifierProvider<AudioVolumeNotifier, double>(AudioVolumeNotifier.new);

// Sleep Timer Notifier
class SleepTimerNotifier extends Notifier<int?> {
  Timer? _timer;

  @override
  int? build() {
    ref.onDispose(() {
      _timer?.cancel();
    });
    return null;
  }

  void setTimerMinutes(int minutes) {
    _timer?.cancel();
    state = minutes;
    _timer = Timer.periodic(const Duration(minutes: 1), (t) {
      if (state == null || state! <= 1) {
        t.cancel();
        state = null;
        ref.read(audioPlayerServiceProvider).pause();
      } else {
        state = state! - 1;
      }
    });
  }

  void cancelTimer() {
    _timer?.cancel();
    state = null;
  }
}
final sleepTimerProvider = NotifierProvider<SleepTimerNotifier, int?>(SleepTimerNotifier.new);

// Offline Downloaded Playlists State
class DownloadedPlaylistsNotifier extends Notifier<Set<String>> {
  static const _prefKey = 'kairo_downloaded_playlists';
  static const _legacyPrefKey = 'spotify_downloaded_playlists';

  @override
  Set<String> build() {
    _loadFromPrefs();
    return <String>{};
  }

  Future<void> _loadFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_prefKey) ?? prefs.getStringList(_legacyPrefKey);
      if (list != null) {
        // Keep only entries that actually have downloaded audio files on disk
        if (DownloadManagerService.instance.currentState.completedDownloads.isEmpty) {
          state = <String>{};
        } else {
          state = list.toSet();
        }
      }
    } catch (_) {}
  }

  Future<void> setDownloaded(String playlistTitle, bool downloaded) async {
    final newState = {...state};
    if (downloaded) {
      newState.add(playlistTitle);
    } else {
      newState.remove(playlistTitle);
    }
    state = newState;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefKey, newState.toList());
    } catch (_) {}
  }

  Future<void> rename(String oldTitle, String newTitle) async {
    if (!state.contains(oldTitle)) return;
    final newState = {...state}..remove(oldTitle)..add(newTitle);
    state = newState;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefKey, newState.toList());
    } catch (_) {}
  }

  Future<void> toggleDownload(String playlistTitle) async {
    await setDownloaded(playlistTitle, !state.contains(playlistTitle));
  }
}
final downloadedPlaylistsProvider = NotifierProvider<DownloadedPlaylistsNotifier, Set<String>>(DownloadedPlaylistsNotifier.new);

class UserPlaylistsNotifier extends Notifier<List<Map<String, dynamic>>> {
  @override
  List<Map<String, dynamic>> build() {
    // Sync with active user account
    final userAsync = ref.watch(currentUserProvider);
    final user = userAsync.value;

    if (user != null && user.playlists.isNotEmpty) {
      return user.playlists.map((rawItem) {
        final item = Map<String, dynamic>.from(rawItem);
        final title = (item["title"] as String? ?? "").toLowerCase();
        final isLiked = item["isLiked"] == true || title == "liked songs";
        var subtitle = item["subtitle"] as String? ?? "";

        if (isLiked) {
          final count = user.likedTracks.length;
          subtitle = "Playlist • $count ${count == 1 ? 'song' : 'songs'}";
        } else {
          if (subtitle.toLowerCase().contains("spotify")) {
            subtitle = subtitle.replaceAll(RegExp(r'Spotify\s*User', caseSensitive: false), 'Kairo User')
                               .replaceAll(RegExp(r'Spotify', caseSensitive: false), 'Kairo');
          }
        }
        item["subtitle"] = subtitle;
        return item;
      }).toList();
    }

    // Clean, fresh slate for any new user install or initial session:
    // Only Liked Songs, zero hardcoded foreign data!
    return [
      {
        "title": "Liked Songs",
        "subtitle": "Playlist • 0 songs",
        "isLiked": true,
        "isPinned": true,
        "image": "assets/liked-tracks.jpg",
        "type": "playlist",
        "addedAt": 0,
      },
    ];
  }

  void addArtist(String name, String image) {
    if (state.any((item) => item["title"] == name && item["type"] == "artist")) {
      return;
    }
    final newItem = {
      "title": name,
      "subtitle": "Artist",
      "isLiked": false,
      "isPinned": false,
      "image": image,
      "type": "artist",
      "addedAt": DateTime.now().millisecondsSinceEpoch,
    };
    state = [...state, newItem];
    ref.read(currentUserProvider.notifier).addPlaylist(name, type: "artist", image: image);
  }

  Future<void> addPlaylist(String name, {String type = "playlist", String? image, String? userName}) async {
    final owner = userName ?? "You";
    final newItem = {
      "title": name,
      "subtitle": type == "blend" ? "Blend • $owner + Friend" : "Playlist • $owner",
      "isLiked": false,
      "isPinned": false,
      "image": image ?? "assets/album-placeholder.png",
      "type": type,
      "addedAt": DateTime.now().millisecondsSinceEpoch,
    };
    state = [...state, newItem];
    await ref.read(currentUserProvider.notifier).addPlaylist(name, type: type, image: image);
  }

  Future<void> togglePin(String title) async {
    final clean = title.trim().toLowerCase();
    final updatedPlaylists = state.map((item) {
      if ((item["title"] as String? ?? '').trim().toLowerCase() == clean) {
        return {...item, "isPinned": !(item["isPinned"] == true)};
      }
      return item;
    }).toList();
    state = updatedPlaylists;
    await ref.read(userSessionServiceProvider).updateActiveAccount(playlists: updatedPlaylists);
    ref.invalidate(currentUserProvider);
  }

  Future<void> removeArtist(String name) async {
    final clean = name.trim().toLowerCase();
    final updatedPlaylists = state
        .where((item) => !((item["title"] as String? ?? '').trim().toLowerCase() == clean && item["type"] == "artist"))
        .toList();
    state = updatedPlaylists;
    await ref.read(userSessionServiceProvider).updateActiveAccount(playlists: updatedPlaylists);
    ref.invalidate(currentUserProvider);
  }

  void deletePlaylist(String title) {
    final clean = title.trim().toLowerCase();
    if (clean == 'liked songs') return;
    state = state.where((item) => (item['title'] as String? ?? '').trim().toLowerCase() != clean).toList();
    ref.read(currentUserProvider.notifier).deletePlaylist(title);
  }

  void renamePlaylist(String oldTitle, String newTitle) {
    if (newTitle.trim().isEmpty) return;
    final cleanOld = oldTitle.trim().toLowerCase();
    state = state.map((item) {
      if ((item['title'] as String? ?? '').trim().toLowerCase() == cleanOld) {
        return {...item, 'title': newTitle.trim()};
      }
      return item;
    }).toList();
    ref.read(currentUserProvider.notifier).renamePlaylist(oldTitle, newTitle);
  }
}

final userPlaylistsProvider = NotifierProvider<UserPlaylistsNotifier, List<Map<String, dynamic>>>(UserPlaylistsNotifier.new);

// Active Search Term Provider
class SearchTermNotifier extends Notifier<String> {
  @override
  String build() => "";
  void setQuery(String q) => state = q;
}
final searchTermProvider = NotifierProvider<SearchTermNotifier, String>(SearchTermNotifier.new);

// Search Results Future Provider (queries SearchEngineService)
final searchResultsProvider = FutureProvider.family<SearchResults, String>((ref, query) async {
  if (query.trim().isEmpty) return const SearchResults();
  final service = ref.watch(searchEngineServiceProvider);
  return await service.search(query);
});


// Live Synchronized Lyrics Future Provider (queries LyricsService via LRCLIB)
final trackLyricsProvider = FutureProvider.family<SongLyrics?, TrackMetadata?>((ref, track) async {
  if (track == null || track.title.trim().isEmpty) return null;
  return await LyricsService.instance.getLyrics(
    title: track.title,
    artist: track.artist,
    duration: track.duration,
  );
});
