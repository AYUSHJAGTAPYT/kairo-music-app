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

  void _onDoubleTapSeek(bool isForward, Duration currentPos, Duration totalDuration) {
    HapticFeedback.mediumImpact();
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
    final minutes = d.inMinutes.remainder(60).toString();
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return "$minutes:$seconds";
  }

  Widget _buildArtPlaceholder() {
    return Container(
      color: const Color(0xFF282828),
      child: const Center(
        child: Icon(Icons.music_note, color: Colors.white38, size: 80),
      ),
    );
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

    final positionStream = audioPlayerService.positionStream;
    final durationStream = audioPlayerService.durationStream;

    final imageAsset = track.assetArtwork;

    final gradientTop = paletteAsync.value?.gradientTop ?? const Color(0xFF381216);
    final lyricsCardColor = paletteAsync.value?.lyricsCard ?? const Color(0xFFC85A27);

    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      body: StreamBuilder<Duration?>(
        stream: durationStream,
        builder: (context, durationSnap) {
          final duration = durationSnap.data ?? track.duration ?? const Duration(minutes: 3);

          return StreamBuilder<Duration>(
            stream: positionStream,
            builder: (context, positionSnap) {
              final position = positionSnap.data ?? Duration.zero;

              return GestureDetector(
                onVerticalDragEnd: (details) {
                  if (details.primaryVelocity != null && details.primaryVelocity! > 300) {
                    HapticFeedback.lightImpact();
                    Navigator.of(context, rootNavigator: true).pop();
                  }
                },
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
                            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                IconButton(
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
                                        "PLAYING FROM PLAYLIST",
                                        style: TextStyle(
                                          color: AppTheme.textSecondary,
                                          fontSize: 10,
                                          letterSpacing: 1.2,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        ref.watch(playbackQueueProvider.notifier).sourceTitle,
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
                                    // Sound Studio / Audio FX Equalizer Button
                                    IconButton(
                                      icon: const Icon(Icons.tune, color: Colors.white70, size: 22),
                                      tooltip: "Sound Studio & Equalizer",
                                      onPressed: () {
                                        HapticFeedback.lightImpact();
                                        AudioFxModal.show(context);
                                      },
                                    ),
                                    // Sleep Timer Chip (if active)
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
                                            margin: const EdgeInsets.only(right: 6),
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
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                    IconButton(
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
                                  Text(
                                    "Skipped ${_lastSkipEvent!.segment.skippedDuration.inSeconds}s non-music intro",
                                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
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

                          // Large Square Album Artwork with Double-Tap 10s Seek Gesture
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24.0),
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                AspectRatio(
                                  aspectRatio: 1.0,
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: ((track.artworkUrl != null && track.artworkUrl!.isNotEmpty)
                                        ? Image.network(
                                            track.artworkUrl!,
                                            fit: BoxFit.cover,
                                            errorBuilder: (context, error, stackTrace) => (imageAsset != null && imageAsset.isNotEmpty)
                                                ? Image.asset(imageAsset, fit: BoxFit.cover, errorBuilder: (c, e, s) => _buildArtPlaceholder())
                                                : _buildArtPlaceholder(),
                                          )
                                        : (imageAsset != null && imageAsset.isNotEmpty)
                                            ? Image.asset(
                                                imageAsset,
                                                fit: BoxFit.cover,
                                                errorBuilder: (context, error, stackTrace) => _buildArtPlaceholder(),
                                              )
                                            : _buildArtPlaceholder()),
                                  ),
                                ),

                                // Interactive Left/Right Double-Tap zones for ±10s seek
                                Positioned.fill(
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: GestureDetector(
                                          behavior: HitTestBehavior.translucent,
                                          onDoubleTap: () => _onDoubleTapSeek(false, position, duration),
                                        ),
                                      ),
                                      Expanded(
                                        child: GestureDetector(
                                          behavior: HitTestBehavior.translucent,
                                          onDoubleTap: () => _onDoubleTapSeek(true, position, duration),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                                // Animated 10s Seek Overlay feedback
                                if (_seekOverlayText != null)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.75),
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
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 24),

                          // Title, Artist, Animated EQ Visualizer, and Favorite Heart Row
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24.0),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: Column(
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
                                // Modern Spotify Plus / Checkmark Button
                                GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () async {
                                    HapticFeedback.selectionClick();
                                    if (!isLiked) {
                                      await ref.read(isLikedProvider.notifier).toggle();
                                    }
                                    if (context.mounted) {
                                      AddToPlaylistModal.show(context, track: track);
                                    }
                                  },
                                  child: Container(
                                    width: 32,
                                    height: 32,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: isLiked ? const Color(0xFF1DB954) : Colors.transparent,
                                      border: isLiked ? null : Border.all(color: Colors.white70, width: 2),
                                    ),
                                    child: Center(
                                      child: Icon(
                                        isLiked ? Icons.check : Icons.add,
                                        color: isLiked ? const Color(0xFF121212) : Colors.white,
                                        size: 20,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 12),

                          // Seekbar with live timestamps
                          Padding(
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
                                    value: duration.inMilliseconds > 0
                                        ? (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0)
                                        : 0.0,
                                    onChanged: (val) {
                                      final newMillis = (val * duration.inMilliseconds).toInt();
                                      ref.read(audioPlayerServiceProvider).seek(Duration(milliseconds: newMillis));
                                    },
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 8.0),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        _formatDuration(position),
                                        style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                                      ),
                                      Text(
                                        "-${_formatDuration(duration - position)}",
                                        style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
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
                                // Giant Round Play / Pause Button with tactile haptics
                                GestureDetector(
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
                                    child: Icon(
                                      isPlaying ? Icons.pause : Icons.play_arrow,
                                      color: Colors.black,
                                      size: 38,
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
                                    repeatMode == SpotifyRepeatMode.one
                                        ? Icons.repeat_one
                                        : Icons.repeat,
                                    color: repeatMode != SpotifyRepeatMode.off
                                        ? const Color(0xFF1ED760)
                                        : Colors.white70,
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

                          // Bottom Accessory Bar: Bluetooth Device on left, Share & Queue on right
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24.0),
                            child: Row(
                              children: [
                                Builder(builder: (context) {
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
                                        children: [
                                          Icon(
                                            isBluetooth
                                                ? Icons.bluetooth
                                                : (isWired ? Icons.headphones : Icons.devices_other),
                                            color: const Color(0xFF1ED760),
                                            size: 18,
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            displayName.toUpperCase(),
                                            style: const TextStyle(
                                              color: Color(0xFF1ED760),
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              letterSpacing: 0.5,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }),
                                StreamBuilder<JamSession?>(
                                  stream: JamService.instance.sessionStream,
                                  initialData: JamService.instance.currentSession,
                                  builder: (context, snap) {
                                    final jam = snap.data ?? JamService.instance.currentSession;
                                    if (jam == null) return const SizedBox.shrink();
                                    return GestureDetector(
                                      onTap: () => JamSessionModal.show(context),
                                      child: Container(
                                        margin: const EdgeInsets.only(left: 8),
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
                                const Spacer(),
                                IconButton(
                                  icon: const Icon(Icons.forum_outlined, color: Colors.white, size: 22),
                                  onPressed: () {
                                    HapticFeedback.lightImpact();
                                    CommentsSheet.show(context, track);
                                  },
                                ),
                                IconButton(
                                  icon: const Icon(Icons.share_outlined, color: Colors.white, size: 22),
                                  onPressed: () {
                                    HapticFeedback.lightImpact();
                                    SongShareModal.show(context, track);
                                  },
                                ),
                                IconButton(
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
                                child: GestureDetector(
                                  onTap: () {
                                    HapticFeedback.lightImpact();
                                    LyricsModal.show(context, track, backgroundColor: lyricsCardColor);
                                  },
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
                                        if (currentLine != null) ...[
                                          const SizedBox(height: 12),
                                          Text(
                                            currentLine,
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
              );
            },
          );
        },
      ),
    );
  }
}
