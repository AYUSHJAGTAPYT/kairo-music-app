import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../screens/now_playing_screen.dart';
import '../providers.dart';
import 'listening_on_modal.dart';
import 'add_to_playlist_modal.dart';
import '../services/subscription_service.dart';
import 'subscription_paywall_modal.dart';
import '../services/palette_service.dart';
import 'audio_visualizer.dart';
import '../services/jam_service.dart';
import 'jam_session_modal.dart';
import 'kairo_ui.dart';

class MiniPlayer extends ConsumerStatefulWidget {
  const MiniPlayer({super.key});

  @override
  ConsumerState<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends ConsumerState<MiniPlayer> {
  double _dragOffsetX = 0.0;

  @override
  Widget build(BuildContext context) {
    final track = ref.watch(currentTrackProvider);
    if (track == null || track.title.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    final isPlaying = ref.watch(isPlayingProvider);
    final progress = ref.watch(progressProvider);
    final paletteAsync = ref.watch(trackPaletteProvider(track));
    final isLiked = ref.watch(isLikedProvider);

    final backgroundColor = paletteAsync.value?.miniPlayer ?? const Color(0xFF421014);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
      child: GestureDetector(
        onTap: () {
          HapticFeedback.lightImpact();
          NowPlayingScreen.open(context);
        },
        onHorizontalDragUpdate: (details) {
          setState(() {
            _dragOffsetX = (_dragOffsetX + details.delta.dx).clamp(-64.0, 64.0);
          });
        },
        onHorizontalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0.0;
          if (velocity < -200 || _dragOffsetX < -42) {
            HapticFeedback.mediumImpact();
            ref.read(playbackQueueProvider.notifier).skipNext();
          } else if (velocity > 200 || _dragOffsetX > 42) {
            HapticFeedback.mediumImpact();
            ref.read(playbackQueueProvider.notifier).skipPrevious();
          }
          setState(() => _dragOffsetX = 0.0);
        },
        onHorizontalDragCancel: () => setState(() => _dragOffsetX = 0.0),
        onVerticalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0.0;
          if (velocity < -200) {
            HapticFeedback.lightImpact();
            NowPlayingScreen.open(context);
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(_dragOffsetX, 0, 0),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8.0),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 400),
              curve: Curves.easeInOut,
              decoration: BoxDecoration(
                color: backgroundColor,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  StreamBuilder<JamSession?>(
                    stream: JamService.instance.sessionStream,
                    initialData: JamService.instance.currentSession,
                    builder: (context, snap) {
                      final jam = snap.data ?? JamService.instance.currentSession;
                      if (jam == null) return const SizedBox.shrink();
                      return GestureDetector(
                        onTap: () => JamSessionModal.show(context),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          color: const Color(0xFF1ED760),
                          child: Row(
                            children: [
                              const Icon(Icons.speaker_group, size: 12, color: Colors.black),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  "In Jam: ${jam.code} • ${jam.members.length} listening",
                                  style: const TextStyle(color: Colors.black, fontSize: 10, fontWeight: FontWeight.bold),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Text("Tap to view", style: TextStyle(color: Colors.black87, fontSize: 10)),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 6.0),
                    child: Row(
                      children: [
                        // Album Art without colliding Hero tags across stacked MiniPlayers
                        KairoArtworkImage(
                          networkUrl: track.artworkUrl,
                          assetPath: track.assetArtwork,
                          width: 38,
                          height: 38,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        const SizedBox(width: 10),

                        // Track Info + Animated EQ Rhythm Bars
                        Expanded(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 220),
                            transitionBuilder: (child, anim) => FadeTransition(opacity: anim, child: child),
                            child: Column(
                              key: ValueKey('${track.title}_${track.artist}'),
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        track.title,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                          fontFamily: 'Montserrat',
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (isPlaying) ...[
                                      const SizedBox(width: 6),
                                      AudioVisualizer(
                                        isPlaying: isPlaying,
                                        barCount: 3,
                                        maxHeight: 10.0,
                                        barWidth: 2.0,
                                        barSpacing: 1.5,
                                        color: const Color(0xFF1ED760),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  track.artist,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ),

                        // Spotify Connect / Devices Icon (opens ListeningOnModal)
                        IconButton(
                          splashRadius: 20,
                          constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                          icon: const Icon(
                            Icons.devices_other,
                            color: Color(0xFF1ED760),
                            size: 20,
                          ),
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            ListeningOnModal.show(context);
                          },
                        ),

                        // Authentic Spotify Like / Add-to-Playlist Toggle (Long press or snackbar adds to playlist)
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
                            width: 40,
                            height: 40,
                            child: Center(
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 200),
                                transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
                                child: Container(
                                  key: ValueKey(isLiked),
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: isLiked ? const Color(0xFF1DB954) : Colors.transparent,
                                    border: isLiked ? null : Border.all(color: Colors.white70, width: 1.8),
                                  ),
                                  child: Center(
                                    child: Icon(
                                      isLiked ? Icons.check : Icons.add,
                                      color: isLiked ? const Color(0xFF121212) : Colors.white,
                                      size: 15,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),

                        // Play/Pause Button with optically centered morph
                        IconButton(
                          splashRadius: 20,
                          constraints: const BoxConstraints(minWidth: 42, minHeight: 42),
                          icon: PlayPauseAnimatedIcon(
                            isPlaying: isPlaying,
                            color: Colors.white,
                            size: 28,
                          ),
                          onPressed: () {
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
                        ),
                      ],
                    ),
                  ),

                  // Smooth tweened progress bar at bottom of mini player
                  TweenAnimationBuilder<double>(
                    tween: Tween<double>(begin: 0, end: progress.clamp(0.0, 1.0)),
                    duration: const Duration(milliseconds: 180),
                    builder: (context, value, _) {
                      return LinearProgressIndicator(
                        value: value,
                        backgroundColor: Colors.white10,
                        valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                        minHeight: 2.0,
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
