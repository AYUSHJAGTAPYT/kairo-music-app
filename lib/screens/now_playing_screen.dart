import 'dart:async';
import '../widgets/add_to_playlist_modal.dart';
import '../services/audio_device_service.dart';
import '../services/sponsorblock_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../theme.dart';
import '../providers.dart';
import '../widgets/listening_on_modal.dart';
import '../widgets/song_share_modal.dart';
import '../widgets/track_control_modal.dart';
import '../widgets/queue_modal.dart';
import '../widgets/lyrics_modal.dart';
import '../services/subscription_service.dart';
import '../widgets/subscription_paywall_modal.dart';
import '../services/sleep_timer_service.dart';
import '../widgets/sleep_timer_modal.dart';
import '../widgets/comments_sheet.dart';
import '../widgets/audio_fx_modal.dart';
import '../services/jam_service.dart';
import '../widgets/jam_session_modal.dart';
import '../widgets/audio_visualizer.dart';
import '../services/palette_service.dart';
import '../widgets/kairo_ui.dart';

class NowPlayingScreen extends ConsumerStatefulWidget {
  const NowPlayingScreen({super.key});

  static void open(BuildContext context) {
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 300),
        reverseTransitionDuration: const Duration(milliseconds: 250),
        pageBuilder: (context, animation, secondaryAnimation) => const NowPlayingScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          const begin = Offset(0.0, 1.0);
          const end = Offset.zero;
          final curve = Curves.fastOutSlowIn;
          final tween = Tween(begin: begin, end: end).chain(CurveTween(curve: curve));
          return SlideTransition(position: animation.drive(tween), child: child);
        },
      ),
    );
  }

  @override
  ConsumerState<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends ConsumerState<NowPlayingScreen> {
  SponsorSkipEvent? _lastSkipEvent;
  Timer? _skipBannerTimer;
  StreamSubscription? _sponsorSub;

  String? _seekOverlayText;
  Timer? _seekOverlayTimer;
  double _dragOffsetY = 0.0;
  double? _sliderDragValue;

  @override
  void initState() {
    super.initState();
    _sponsorSub = SponsorBlockService().onSkipStream.listen((event) {
      if (!mounted) return;
      setState(() {
        _lastSkipEvent = event;
      });
      _skipBannerTimer?.cancel();
      _skipBannerTimer = Timer(const Duration(seconds: 4), () {
        if (mounted) {
          setState(() {
            _lastSkipEvent = null;
          });
        }
      });
    });
  }

  @override
  void dispose() {
    _sponsorSub?.cancel();
    _skipBannerTimer?.cancel();
    _seekOverlayTimer?.cancel();
    super.dispose();
  }

  void _onDoubleTapSeek(bool isForward) {
    HapticFeedback.mediumImpact();
    final player = ref.read(audioPlayerServiceProvider).player;
    final currentPos = player.position;
    final totalDuration = player.duration ?? const Duration(minutes: 3);
    final delta = isForward ? const Duration(seconds: 10) : const Duration(seconds: -10);
    final newMillis = (currentPos.inMilliseconds + delta.inMilliseconds)
        .clamp(0, totalDuration.inMilliseconds);
    ref.read(audioPlayerServiceProvider).seek(Duration(milliseconds: newMillis));

    setState(() {
      _seekOverlayText = isForward ? "+10s »" : "« -10s";
    });
    _seekOverlayTimer?.cancel();
    _seekOverlayTimer = Timer(const Duration(milliseconds: 800), () {
      if (mounted) {
        setState(() => _seekOverlayText = null);
      }
    });
  }

  String _formatDuration(Duration d) {
    final safe = d.isNegative ? Duration.zero : d;
    final minutes = safe.inMinutes.toString();
    final seconds = safe.inSeconds.remainder(60).toString().padLeft(2, '0');
    return "$minutes:$seconds";
  }

  @override
  Widget build(BuildContext context) {
    final track = ref.watch(currentTrackProvider);
    if (track == null || track.title.trim().isEmpty) {
      return const Scaffold(backgroundColor: Color(0xFF121212));
    }
    final isPlaying = ref.watch(isPlayingProvider);
    final isShuffle = ref.watch(isShuffleProvider);
    final repeatMode = ref.watch(repeatModeProvider);
    final isLiked = ref.watch(isLikedProvider);
    final audioPlayerService = ref.watch(audioPlayerServiceProvider);
    final paletteAsync = ref.watch(trackPaletteProvider(track));
    final sourceTitle = ref.watch(playbackQueueProvider.notifier).sourceTitle;

    final imageAsset = track.assetArtwork;
    final gradientTop = paletteAsync.value?.gradientTop ?? const Color(0xFF381216);
    final lyricsCardColor = paletteAsync.value?.lyricsCard ?? const Color(0xFF8B2B1E);
    final dragRatio = (_dragOffsetY / 300).clamp(0.0, 1.0);

    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      body: GestureDetector(
        onVerticalDragUpdate: (details) {
          if (details.delta.dy > 0 || _dragOffsetY > 0) {
            setState(() {
              _dragOffsetY = (_dragOffsetY + details.delta.dy).clamp(0.0, 320.0);
            });
          }
        },
        onVerticalDragEnd: (details) {
          if ((details.primaryVelocity != null && details.primaryVelocity! > 320) || _dragOffsetY > 130) {
            HapticFeedback.lightImpact();
            Navigator.of(context, rootNavigator: true).pop();
          } else {
            setState(() => _dragOffsetY = 0.0);
          }
        },
        onVerticalDragCancel: () => setState(() => _dragOffsetY = 0.0),
        child: Transform.translate(
          offset: Offset(0, _dragOffsetY),
          child: Transform.scale(
            scale: 1.0 - (dragRatio * 0.06),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(dragRatio * 24.0),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 500),
                curve: Curves.easeInOut,
                width: double.infinity,
                height: double.infinity,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      gradientTop,
                      Color.lerp(gradientTop, const Color(0xFF121212), 0.7)!,
                      const Color(0xFF121212),
                    ],
                    stops: const [0.0, 0.50, 1.0],
                  ),
                ),
                child: SafeArea(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // Header Bar matching Track View.png
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              IconButton(
                                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                                icon: const Icon(Icons.keyboard_arrow_down, color: Colors.white, size: 30),
                                onPressed: () {
                                  HapticFeedback.lightImpact();
                                  Navigator.of(context, rootNavigator: true).pop();
                                },
                              ),
                              Expanded(
                                child: Column(
                                  children: [
                                    const Text(
                                      "PLAYING FROM",
                                      style: TextStyle(
                                        color: AppTheme.textSecondary,
                                        fontSize: 10,
                                        letterSpacing: 1.2,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      sourceTitle,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                                    icon: const Icon(Icons.tune, color: Colors.white70, size: 22),
                                    tooltip: "Sound Studio & Equalizer",
                                    onPressed: () {
                                      HapticFeedback.lightImpact();
                                      AudioFxModal.show(context);
                                    },
                                  ),
                                  StreamBuilder<Duration?>(
                                    stream: SleepTimerService().remainingStream,
                                    builder: (context, timerSnap) {
                                      final remaining = timerSnap.data ?? SleepTimerService().remaining;
                                      final isActive = SleepTimerService().isActive;
                                      if (!isActive) return const SizedBox.shrink();

                                      final text = remaining != null
                                          ? "${remaining.inMinutes}:${(remaining.inSeconds % 60).toString().padLeft(2, '0')}"
                                          : "End";

                                      return GestureDetector(
                                        onTap: () => SleepTimerModal.show(context),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          margin: const EdgeInsets.only(right: 4),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF1ED760).withValues(alpha: 0.2),
                                            borderRadius: BorderRadius.circular(12),
                                            border: Border.all(color: const Color(0xFF1ED760), width: 1),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(Icons.nightlight_round, size: 12, color: Color(0xFF1ED760)),
                                              const SizedBox(width: 4),
                                              Text(
                                                text,
                                                style: const TextStyle(
                                                  color: Color(0xFF1ED760),
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                  fontFeatures: [FontFeature.tabularFigures()],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                  IconButton(
                                    constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                                    icon: const Icon(Icons.more_vert, color: Colors.white, size: 24),
                                    onPressed: () {
                                      HapticFeedback.lightImpact();
                                      TrackControlModal.show(context, track);
                                    },
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 12),

                        if (_lastSkipEvent != null) ...[
                          Container(
                            margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 2),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xFF282828),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: const Color(0xFF1ED760).withValues(alpha: 0.6), width: 1),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.4),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.bolt, color: Color(0xFF1ED760), size: 16),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    "Skipped ${_lastSkipEvent!.segment.skippedDuration.inSeconds}s non-music intro",
                                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                GestureDetector(
                                  onTap: () {
                                    final ev = _lastSkipEvent;
                                    setState(() => _lastSkipEvent = null);
                                    if (ev != null) {
                                      SponsorBlockService().undoSkip(ev);
                                    }
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF1ED760).withValues(alpha: 0.25),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Text(
                                      "Undo",
                                      style: TextStyle(color: Color(0xFF1ED760), fontSize: 11, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],

                        // Large Square Album Artwork with soft depth & Double-Tap ±10s Seek Gesture
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24.0),
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final artSize = constraints.maxWidth;
                              return Stack(
                                alignment: Alignment.center,
                                children: [
                                  AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 280),
                                    child: Container(
                                      key: ValueKey('${track.title}_${track.artist}_${track.artworkUrl ?? ''}'),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(12),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(alpha: 0.48),
                                            blurRadius: 24,
                                            offset: const Offset(0, 10),
                                          ),
                                        ],
                                      ),
                                      child: KairoArtworkImage(
                                        networkUrl: track.artworkUrl,
                                        assetPath: imageAsset,
                                        width: artSize,
                                        height: artSize,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                  ),

                                  // Interactive Left/Right Double-Tap zones for ±10s seek
                                  Positioned.fill(
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: GestureDetector(
                                            behavior: HitTestBehavior.translucent,
                                            onDoubleTap: () => _onDoubleTapSeek(false),
                                          ),
                                        ),
                                        Expanded(
                                          child: GestureDetector(
                                            behavior: HitTestBehavior.translucent,
                                            onDoubleTap: () => _onDoubleTapSeek(true),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),

                                  if (_seekOverlayText != null)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.78),
                                        borderRadius: BorderRadius.circular(30),
                                        border: Border.all(color: const Color(0xFF1ED760), width: 1.5),
                                      ),
                                      child: Text(
                                        _seekOverlayText!,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 20,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 1.0,
                                          fontFeatures: [FontFeature.tabularFigures()],
                                        ),
                                      ),
                                    ),
                                ],
                              );
                            },
                          ),
                        ),

                        const SizedBox(height: 24),

                        // Title, Artist, Animated EQ Visualizer, and Authentic Like / Add-to-Playlist Row
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24.0),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 220),
                                  child: Column(
                                    key: ValueKey('meta_${track.title}_${track.artist}'),
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              track.title,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 20,
                                                fontWeight: FontWeight.bold,
                                                fontFamily: 'Montserrat',
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          if (isPlaying) ...[
                                            const SizedBox(width: 8),
                                            AudioVisualizer(
                                              isPlaying: isPlaying,
                                              barCount: 5,
                                              maxHeight: 16.0,
                                              barWidth: 2.5,
                                              barSpacing: 2.0,
                                              color: const Color(0xFF1ED760),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        track.artist,
                                        style: const TextStyle(
                                          color: AppTheme.textSecondary,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w500,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              // Single-tap Like/Unlike toggle with 44x44 hitbox + scale pop
                              PressableScale(
                                pressedScale: 0.90,
                                enableHaptic: true,
                                onLongPress: () => AddToPlaylistModal.show(context, track: track),
                                onTap: () async {
                                  final nowLiked = await ref.read(isLikedProvider.notifier).toggle();
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context)
                                    ..hideCurrentSnackBar()
                                    ..showSnackBar(
                                      SnackBar(
                                        content: Text(nowLiked ? 'Added to Liked Songs' : 'Removed from Liked Songs'),
                                        duration: const Duration(seconds: 2),
                                        action: nowLiked
                                            ? SnackBarAction(
                                                label: 'Add to playlist',
                                                textColor: const Color(0xFF1ED760),
                                                onPressed: () => AddToPlaylistModal.show(context, track: track),
                                              )
                                            : null,
                                      ),
                                    );
                                },
                                child: SizedBox(
                                  width: 44,
                                  height: 44,
                                  child: Center(
                                    child: AnimatedSwitcher(
                                      duration: const Duration(milliseconds: 220),
                                      transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
                                      child: Container(
                                        key: ValueKey(isLiked),
                                        width: 30,
                                        height: 30,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: isLiked ? const Color(0xFF1DB954) : Colors.transparent,
                                          border: isLiked ? null : Border.all(color: Colors.white70, width: 2),
                                        ),
                                        child: Center(
                                          child: Icon(
                                            isLiked ? Icons.check : Icons.add,
                                            color: isLiked ? const Color(0xFF121212) : Colors.white,
                                            size: 19,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 12),

                        // Isolated Seekbar StreamBuilder so full screen does NOT rebuild 5x/sec
                        StreamBuilder<Duration?>(
                          stream: audioPlayerService.durationStream,
                          builder: (context, durationSnap) {
                            final duration = durationSnap.data ?? track.duration ?? const Duration(minutes: 3);
                            return StreamBuilder<Duration>(
                              stream: audioPlayerService.positionStream,
                              builder: (context, positionSnap) {
                                final livePosition = positionSnap.data ?? Duration.zero;
                                final totalMs = duration.inMilliseconds;
                                final double liveValue = totalMs > 0
                                    ? (livePosition.inMilliseconds / totalMs).clamp(0.0, 1.0)
                                    : 0.0;
                                final double sliderValue = _sliderDragValue ?? liveValue;
                                final Duration shownPos = _sliderDragValue != null
                                    ? Duration(milliseconds: (_sliderDragValue! * totalMs).round())
                                    : livePosition;
                                final Duration remaining = (duration - shownPos).isNegative
                                    ? Duration.zero
                                    : (duration - shownPos);

                                return Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 24.0),
                                  child: Column(
                                    children: [
                                      SliderTheme(
                                        data: SliderTheme.of(context).copyWith(
                                          trackHeight: 4,
                                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                                          overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                                          activeTrackColor: Colors.white,
                                          inactiveTrackColor: Colors.white24,
                                          thumbColor: Colors.white,
                                          overlayColor: Colors.white.withValues(alpha: 0.2),
                                        ),
                                        child: Slider(
                                          value: sliderValue,
                                          onChangeStart: (_) => setState(() => _sliderDragValue = liveValue),
                                          onChanged: (val) => setState(() => _sliderDragValue = val),
                                          onChangeEnd: (val) {
                                            final target = Duration(milliseconds: (val * totalMs).round());
                                            ref.read(audioPlayerServiceProvider).seek(target);
                                            setState(() => _sliderDragValue = null);
                                          },
                                        ),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 8.0),
                                        child: Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              _formatDuration(shownPos),
                                              style: const TextStyle(
                                                color: AppTheme.textSecondary,
                                                fontSize: 11,
                                                fontFeatures: [FontFeature.tabularFigures()],
                                              ),
                                            ),
                                            Text(
                                              "-${_formatDuration(remaining)}",
                                              style: const TextStyle(
                                                color: AppTheme.textSecondary,
                                                fontSize: 11,
                                                fontFeatures: [FontFeature.tabularFigures()],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            );
                          },
                        ),

                        const SizedBox(height: 8),

                        // Playback Controls Row: Shuffle, Previous, Giant Play/Pause, Next, Repeat
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24.0),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              IconButton(
                                icon: Icon(
                                  Icons.shuffle,
                                  color: isShuffle ? const Color(0xFF1ED760) : Colors.white70,
                                  size: 24,
                                ),
                                onPressed: () {
                                  HapticFeedback.lightImpact();
                                  ref.read(isShuffleProvider.notifier).toggle();
                                },
                              ),
                              IconButton(
                                icon: const Icon(Icons.skip_previous, color: Colors.white, size: 36),
                                onPressed: () {
                                  HapticFeedback.mediumImpact();
                                  ref.read(playbackQueueProvider.notifier).skipPrevious();
                                },
                              ),
                              PressableScale(
                                pressedScale: 0.94,
                                onTap: () {
                                  HapticFeedback.mediumImpact();
                                  if (!isPlaying) {
                                    final sub = SubscriptionService.instance.currentSubscription;
                                    if (sub == null || !sub.isActive) {
                                      SubscriptionPaywallModal.show(context);
                                      return;
                                    }
                                  }
                                  ref.read(isPlayingProvider.notifier).toggle();
                                },
                                child: Container(
                                  width: 64,
                                  height: 64,
                                  decoration: const BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Center(
                                    child: PlayPauseAnimatedIcon(
                                      isPlaying: isPlaying,
                                      color: Colors.black,
                                      size: 38,
                                    ),
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.skip_next, color: Colors.white, size: 36),
                                onPressed: () {
                                  HapticFeedback.mediumImpact();
                                  ref.read(playbackQueueProvider.notifier).skipNext();
                                },
                              ),
                              IconButton(
                                icon: Icon(
                                  repeatMode == SpotifyRepeatMode.one ? Icons.repeat_one : Icons.repeat,
                                  color: repeatMode != SpotifyRepeatMode.off ? const Color(0xFF1ED760) : Colors.white70,
                                  size: 24,
                                ),
                                onPressed: () {
                                  HapticFeedback.lightImpact();
                                  ref.read(repeatModeProvider.notifier).cycle();
                                },
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 12),

                        // Bottom Accessory Bar: Flexible Bluetooth Device on left, Share & Queue on right
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20.0),
                          child: Row(
                            children: [
                              Flexible(
                                child: Builder(builder: (context) {
                                  final hwAsync = ref.watch(audioHardwareInfoProvider);
                                  final hw = hwAsync.value ?? AudioDeviceService.instance.currentDevice;
                                  final isBluetooth = hw.isBluetooth;
                                  final isWired = hw.deviceType == 'wired';
                                  final displayName = isBluetooth
                                      ? hw.deviceName
                                      : (isWired ? 'HEADPHONES' : 'THIS PHONE');

                                  return GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () {
                                      HapticFeedback.lightImpact();
                                      ListeningOnModal.show(context);
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            isBluetooth
                                                ? Icons.bluetooth
                                                : (isWired ? Icons.headphones : Icons.devices_other),
                                            color: const Color(0xFF1ED760),
                                            size: 18,
                                          ),
                                          const SizedBox(width: 6),
                                          Flexible(
                                            child: Text(
                                              displayName.toUpperCase(),
                                              style: const TextStyle(
                                                color: Color(0xFF1ED760),
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                                letterSpacing: 0.5,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }),
                              ),
                              StreamBuilder<JamSession?>(
                                stream: JamService.instance.sessionStream,
                                initialData: JamService.instance.currentSession,
                                builder: (context, snap) {
                                  final jam = snap.data ?? JamService.instance.currentSession;
                                  if (jam == null) return const SizedBox.shrink();
                                  return GestureDetector(
                                    onTap: () => JamSessionModal.show(context),
                                    child: Container(
                                      margin: const EdgeInsets.only(left: 6),
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF1ED760).withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: const Color(0xFF1ED760), width: 1),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.speaker_group, size: 12, color: Color(0xFF1ED760)),
                                          const SizedBox(width: 4),
                                          Text(
                                            "Jam: ${jam.code}",
                                            style: const TextStyle(color: Color(0xFF1ED760), fontSize: 10, fontWeight: FontWeight.bold),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                              const SizedBox(width: 4),
                              IconButton(
                                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                                icon: const Icon(Icons.forum_outlined, color: Colors.white, size: 22),
                                onPressed: () {
                                  HapticFeedback.lightImpact();
                                  CommentsSheet.show(context, track);
                                },
                              ),
                              IconButton(
                                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                                icon: const Icon(Icons.share_outlined, color: Colors.white, size: 22),
                                onPressed: () {
                                  HapticFeedback.lightImpact();
                                  SongShareModal.show(context, track);
                                },
                              ),
                              IconButton(
                                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                                icon: const Icon(Icons.queue_music, color: Colors.white, size: 24),
                                onPressed: () {
                                  HapticFeedback.lightImpact();
                                  QueueModal.show(context);
                                },
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 10),

                        // Dynamic Lyrics Preview Card matching Track View.png
                        Consumer(
                          builder: (context, ref, child) {
                            final lyricsAsync = ref.watch(trackLyricsProvider(track));
                            final rawPos = ref.watch(positionProvider).value ?? Duration.zero;
                            final pos = rawPos + const Duration(milliseconds: 100);

                            String? currentLine;
                            if (lyricsAsync.value != null && lyricsAsync.value!.lines.isNotEmpty) {
                              for (final line in lyricsAsync.value!.lines) {
                                if (pos >= line.time) {
                                  currentLine = line.text;
                                } else {
                                  break;
                                }
                              }
                              currentLine ??= lyricsAsync.value!.lines.first.text;
                            }

                            return Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16.0),
                              child: PressableScale(
                                pressedScale: 0.98,
                                enableHaptic: true,
                                onTap: () => LyricsModal.show(context, track, backgroundColor: lyricsCardColor),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 500),
                                  curve: Curves.easeInOut,
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(16.0),
                                  decoration: BoxDecoration(
                                    color: lyricsCardColor,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          const Text(
                                            "Lyrics",
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
                                              fontFamily: 'Montserrat',
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: Colors.black.withValues(alpha: 0.35),
                                              borderRadius: BorderRadius.circular(20),
                                            ),
                                            child: const Row(
                                              children: [
                                                Text(
                                                  "MORE",
                                                  style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.bold,
                                                    letterSpacing: 0.5,
                                                  ),
                                                ),
                                                SizedBox(width: 4),
                                                Icon(Icons.open_in_full, color: Colors.white, size: 12),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (lyricsAsync.isLoading) ...[
                                        const SizedBox(height: 12),
                                        const KairoShimmerBox(width: 220, height: 18),
                                      ] else if (currentLine != null) ...[
                                        const SizedBox(height: 12),
                                        AnimatedSwitcher(
                                          duration: const Duration(milliseconds: 220),
                                          child: Text(
                                            currentLine,
                                            key: ValueKey(currentLine),
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 17,
                                              fontWeight: FontWeight.bold,
                                              fontFamily: 'Montserrat',
                                              height: 1.3,
                                            ),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),

                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
