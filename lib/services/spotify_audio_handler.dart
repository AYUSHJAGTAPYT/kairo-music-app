import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:audio_service/audio_service.dart';
import 'subscription_service.dart';

/// Production Spotify Audio Handler for System Notification & Bluetooth Headset / Earbuds Controls
class SpotifyAudioHandler extends BaseAudioHandler with SeekHandler {
  static SpotifyAudioHandler? _instance;
  static SpotifyAudioHandler get instance {
    if (_instance == null) {
      throw StateError("SpotifyAudioHandler not initialized yet.");
    }
    return _instance!;
  }

  static bool get isInitialized => _instance != null;

  // External action handlers wired to Riverpod playbackQueueProvider & AudioPlayerService
  VoidCallback? onSkipToNext;
  VoidCallback? onSkipToPrevious;
  Future<void> Function()? onPlay;
  Future<void> Function()? onPause;
  Future<void> Function()? onStop;
  Future<void> Function(Duration)? onSeek;
  VoidCallback? onToggleLike;
  VoidCallback? onOpenDevices;

  static final MediaControl likeControl = MediaControl.custom(
    androidIcon: 'drawable/ic_check_circle',
    label: 'Liked',
    name: 'like',
  );

  static final MediaControl connectControl = MediaControl.custom(
    androidIcon: 'drawable/ic_device_connect',
    label: 'Devices',
    name: 'devices',
  );

  SpotifyAudioHandler() {
    _instance = this;
    // Initial idle state
    _broadcastPlaybackState(
      playing: false,
      processingState: AudioProcessingState.idle,
      position: Duration.zero,
      bufferedPosition: Duration.zero,
    );
  }

  /// Updates active track metadata displayed in Android notification shade and lockscreen
  void updateTrackMetadata({
    required String title,
    required String artist,
    required String album,
    String? artworkUrl,
    Duration? duration,
  }) {
    final uri = (artworkUrl != null && artworkUrl.isNotEmpty) ? Uri.tryParse(artworkUrl) : null;
    mediaItem.add(
      MediaItem(
        id: title,
        album: album.isNotEmpty ? album : 'Kairo',
        title: title,
        artist: artist,
        artUri: uri,
        duration: duration,
      ),
    );
  }

  /// Broadcasts rich playback state with Next/Previous and compact action indices [0, 1, 2]
  void updatePlaybackState({
    required bool playing,
    required AudioProcessingState processingState,
    required Duration position,
    required Duration bufferedPosition,
    double speed = 1.0,
  }) {
    _broadcastPlaybackState(
      playing: playing,
      processingState: processingState,
      position: position,
      bufferedPosition: bufferedPosition,
      speed: speed,
    );
  }

  void _broadcastPlaybackState({
    required bool playing,
    required AudioProcessingState processingState,
    required Duration position,
    required Duration bufferedPosition,
    double speed = 1.0,
  }) {
    playbackState.add(
      PlaybackState(
        // 5 Notification Shade & Lockscreen Controls matching Spotify UI Kit 1:1:
        // [0] Liked (Heart / Circle Checkmark)
        // [1] Previous Track (⏮️)
        // [2] Play / Pause (⏯️)
        // [3] Next Track (⏭️)
        // [4] Connect to Device (((•)))
        controls: [
          likeControl,
          MediaControl.skipToPrevious,
          if (playing) MediaControl.pause else MediaControl.play,
          MediaControl.skipToNext,
          connectControl,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
          MediaAction.skipToNext,
          MediaAction.skipToPrevious,
          MediaAction.play,
          MediaAction.pause,
          MediaAction.stop,
          MediaAction.custom,
        },
        // In compact view (collapsed shade): [Previous (1), Play/Pause (2), Next (3)]
        // In expanded view & lockscreen: All 5 actions are shown
        androidCompactActionIndices: const [1, 2, 3],
        processingState: processingState,
        playing: playing,
        updatePosition: position,
        bufferedPosition: bufferedPosition,
        speed: speed,
      ),
    );
  }

  @override
  Future<void> customAction(String name, [Map<String, dynamic>? extras]) async {
    debugPrint("SpotifyAudioHandler: customAction('$name') received from system notification");
    if (name == 'like') {
      if (onToggleLike != null) {
        onToggleLike!();
      }
    } else if (name == 'devices') {
      if (onOpenDevices != null) {
        onOpenDevices!();
      }
    }
  }

  @override
  Future<void> play() async {
    debugPrint("SpotifyAudioHandler: play() received from system/earbuds");
    final sub = SubscriptionService.instance.currentSubscription;
    if (sub == null || !sub.isActive) {
      debugPrint("SpotifyAudioHandler: Play blocked - Subscription expired");
      await stop();
      return;
    }
    if (onPlay != null) {
      await onPlay!();
    }
  }

  @override
  Future<void> pause() async {
    debugPrint("SpotifyAudioHandler: pause() received from system/earbuds");
    if (onPause != null) {
      await onPause!();
    }
  }

  @override
  Future<void> stop() async {
    debugPrint("SpotifyAudioHandler: stop() received from system");
    if (onStop != null) {
      await onStop!();
    }
    _broadcastPlaybackState(
      playing: false,
      processingState: AudioProcessingState.idle,
      position: Duration.zero,
      bufferedPosition: Duration.zero,
    );
  }

  @override
  Future<void> seek(Duration position) async {
    debugPrint("SpotifyAudioHandler: seek($position) received from system scrubber");
    if (onSeek != null) {
      await onSeek!(position);
    }
  }

  @override
  Future<void> skipToNext() async {
    debugPrint("SpotifyAudioHandler: skipToNext() received (Notification Bar / Bluetooth Earbuds Next Action)");
    final sub = SubscriptionService.instance.currentSubscription;
    if (sub == null || !sub.isActive) {
      debugPrint("SpotifyAudioHandler: skipToNext blocked - Subscription expired");
      await stop();
      return;
    }
    if (onSkipToNext != null) {
      onSkipToNext!();
    } else {
      debugPrint("SpotifyAudioHandler: onSkipToNext callback is not set");
    }
  }

  @override
  Future<void> skipToPrevious() async {
    debugPrint("SpotifyAudioHandler: skipToPrevious() received (Notification Bar / Bluetooth Earbuds Prev Action)");
    final sub = SubscriptionService.instance.currentSubscription;
    if (sub == null || !sub.isActive) {
      debugPrint("SpotifyAudioHandler: skipToPrevious blocked - Subscription expired");
      await stop();
      return;
    }
    if (onSkipToPrevious != null) {
      onSkipToPrevious!();
    } else {
      debugPrint("SpotifyAudioHandler: onSkipToPrevious callback is not set");
    }
  }
}
