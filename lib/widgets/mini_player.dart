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

class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final track = ref.watch(currentTrackProvider);
    if (track == null || track.title.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    final isPlaying = ref.watch(isPlayingProvider);
    final progress = ref.watch(progressProvider);
    final paletteAsync = ref.watch(trackPaletteProvider(track));

    final String? imageAsset = track.assetArtwork;
    final backgroundColor = paletteAsync.value?.miniPlayer ?? const Color(0xFF421014);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
      child: GestureDetector(
        onTap: () {
          HapticFeedback.lightImpact();
          NowPlayingScreen.open(context);
        },
        // Real Spotify gesture: Swipe left/right to skip songs, swipe up to expand
        onHorizontalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0.0;
          if (velocity < -200) {
            // Swipe Left -> Skip Next
            HapticFeedback.mediumImpact();
            ref.read(playbackQueueProvider.notifier).skipNext();
          } else if (velocity > 200) {
            // Swipe Right -> Skip Previous
            HapticFeedback.mediumImpact();
            ref.read(playbackQueueProvider.notifier).skipPrevious();
          }
        },
        onVerticalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0.0;
          if (velocity < -200) {
            // Swipe Up -> Expand Full Player
            HapticFeedback.lightImpact();
            NowPlayingScreen.open(context);
          }
        },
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
                            Text(
                              "In Jam: ${jam.code} • ${jam.members.length} listening",
                              style: const TextStyle(color: Colors.black, fontSize: 10, fontWeight: FontWeight.bold),
                            ),
                            const Spacer(),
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
                      // Album Art
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4.0),
                        child: Hero(
                          tag: 'now_playing_art',
                          child: (track.artworkUrl != null && track.artworkUrl!.isNotEmpty)
                              ? Image.network(
                                  track.artworkUrl!,
                                  width: 38,
                                  height: 38,
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) => (imageAsset != null && imageAsset.isNotEmpty)
                                      ? Image.asset(imageAsset, width: 38, height: 38, fit: BoxFit.cover)
                                      : Container(
                                          width: 38,
                                          height: 38,
                                          color: const Color(0xFF282828),
                                          child: const Icon(Icons.music_note, color: Colors.white38, size: 20),
                                        ),
                                )
                              : (imageAsset != null && imageAsset.isNotEmpty)
                                  ? Image.asset(
                                      imageAsset,
                                      width: 38,
                                      height: 38,
                                      fit: BoxFit.cover,
                                      errorBuilder: (context, error, stackTrace) => Container(
                                        width: 38,
                                        height: 38,
                                        color: const Color(0xFF282828),
                                        child: const Icon(Icons.music_note, color: Colors.white38, size: 20),
                                      ),
                                    )
                                  : Container(
                                      width: 38,
                                      height: 38,
                                      color: const Color(0xFF282828),
                                      child: const Icon(Icons.music_note, color: Colors.white38, size: 20),
                                    ),
                        ),
                      ),
                      const SizedBox(width: 10),

                      // Track Info + Animated EQ Rhythm Bars
                      Expanded(
                        child: Column(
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

                      // Spotify Connect / Devices Icon (opens ListeningOnModal)
                      IconButton(
                        splashRadius: 18,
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

                      // Modern Spotify Plus / Checkmark Button
                      Builder(builder: (context) {
                        final isLiked = ref.watch(isLikedProvider);
                        final currentTrack = ref.watch(currentTrackProvider);
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () async {
                            HapticFeedback.selectionClick();
                            if (!isLiked) {
                              await ref.read(isLikedProvider.notifier).toggle();
                            }
                            if (context.mounted && currentTrack != null) {
                              AddToPlaylistModal.show(context, track: currentTrack);
                            }
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 8.0),
                            child: Container(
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
                        );
                      }),

                      // Play/Pause Button
                      IconButton(
                        splashRadius: 20,
                        icon: Icon(
                          isPlaying ? Icons.pause : Icons.play_arrow,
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

                // Tiny dynamic progress bar at bottom of mini player
                LinearProgressIndicator(
                  value: progress.clamp(0.0, 1.0),
                  backgroundColor: Colors.white10,
                  valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                  minHeight: 2.0,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
