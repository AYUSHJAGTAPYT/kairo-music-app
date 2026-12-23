import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers.dart';
import '../services/audio_player_service.dart';
import 'kairo_ui.dart';

class QueueModal extends ConsumerWidget {
  const QueueModal({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const QueueModal(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(playbackQueueProvider);
    final currentTrack = ref.watch(currentTrackProvider);
    final isPlaying = ref.watch(isPlayingProvider);
    final isShuffle = ref.watch(isShuffleProvider);
    final repeatMode = ref.watch(repeatModeProvider);

    final currentIndex = ref.watch(playbackQueueProvider.notifier).currentIndex;
    final sourceTitle = ref.watch(playbackQueueProvider.notifier).sourceTitle;

    final upcomingTracks = (currentIndex + 1 < queue.length)
        ? queue.sublist(currentIndex + 1)
        : <TrackMetadata>[];

    return Container(
      height: MediaQuery.of(context).size.height * 0.90,
      decoration: const BoxDecoration(
        color: Color(0xFF121212),
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Bar: 'X' on left, 'Album radio based on...' header matching Album Radio.png
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white, size: 28),
                    onPressed: () => Navigator.pop(context),
                  ),
                  Expanded(
                    child: Center(
                      child: Text(
                        "Up Next: ${currentTrack?.title ?? 'No Track Playing'}",
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Montserrat',
                        ),
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 48), // Balance 'X'
                ],
              ),
            ),

            Expanded(
              child: ListView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  // Now Playing Header
                  const Text(
                    "Now Playing",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Montserrat',
                    ),
                  ),
                  const SizedBox(height: 12),

                  if (currentTrack != null)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: KairoArtworkImage(
                        networkUrl: currentTrack.artworkUrl,
                        assetPath: currentTrack.assetArtwork,
                        width: 48,
                        height: 48,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      title: Text(
                        currentTrack.title,
                        style: const TextStyle(
                          color: Color(0xFF1ED760),
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        currentTrack.artist,
                        style: const TextStyle(color: Colors.white70, fontSize: 13),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const Icon(Icons.graphic_eq, color: Color(0xFF1ED760), size: 22),
                    )
                  else
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8.0),
                      child: Text(
                        "No song currently playing",
                        style: TextStyle(color: Colors.white54, fontSize: 14),
                      ),
                    ),

                  const SizedBox(height: 24),

                  // Next In Queue Header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          "Next From: $sourceTitle",
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Montserrat',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          ref.read(playbackQueueProvider.notifier).clearQueue();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text("Queue cleared")),
                          );
                        },
                        child: const Text("Clear queue", style: TextStyle(color: Colors.white54, fontSize: 12)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Interactive Drag-Reorderable Upcoming Queue List
                  if (upcomingTracks.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Text(
                        "No upcoming tracks queued",
                        style: TextStyle(color: Colors.white54, fontSize: 13),
                      ),
                    )
                  else
                    ReorderableListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      buildDefaultDragHandles: false,
                      onReorderStart: (_) => HapticFeedback.lightImpact(),
                      onReorderItem: (oldIndex, newIndex) {
                        HapticFeedback.selectionClick();
                        ref.read(playbackQueueProvider.notifier).reorderUpcoming(oldIndex, newIndex);
                      },
                      itemCount: upcomingTracks.length,
                      itemBuilder: (context, subIdx) {
                        final track = upcomingTracks[subIdx];
                        return Dismissible(
                          key: ValueKey('queue_${track.title}_${track.artist}_$subIdx'),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 16),
                            color: const Color(0xFFE91429).withValues(alpha: 0.25),
                            child: const Icon(Icons.delete_outline, color: Color(0xFFE91429)),
                          ),
                          onDismissed: (_) {
                            HapticFeedback.lightImpact();
                            ref.read(playbackQueueProvider.notifier).removeUpcomingAt(subIdx);
                          },
                          child: ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: KairoArtworkImage(
                              networkUrl: track.artworkUrl,
                              assetPath: track.assetArtwork,
                              width: 44,
                              height: 44,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            title: Text(
                              track.title,
                              style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              track.artist,
                              style: const TextStyle(color: Colors.white54, fontSize: 13),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: ReorderableDragStartListener(
                              index: subIdx,
                              child: const Padding(
                                padding: EdgeInsets.all(8.0),
                                child: Icon(Icons.drag_handle, color: Colors.white54, size: 22),
                              ),
                            ),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              ref.read(playbackQueueProvider.notifier).playIndex(currentIndex + 1 + subIdx);
                            },
                          ),
                        );
                      },
                    ),

                  const SizedBox(height: 24),
                ],
              ),
            ),

            // Bottom Mini Controls matching Album Radio.png
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: const BoxDecoration(
                color: Color(0xFF181818),
                border: Border(top: BorderSide(color: Colors.white12, width: 0.5)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  IconButton(
                    icon: Icon(
                      Icons.shuffle,
                      color: isShuffle ? const Color(0xFF1ED760) : Colors.white54,
                      size: 24,
                    ),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      ref.read(isShuffleProvider.notifier).toggle();
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.skip_previous, color: Colors.white, size: 30),
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      ref.read(playbackQueueProvider.notifier).skipPrevious();
                    },
                  ),
                  PressableScale(
                    pressedScale: 0.94,
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      ref.read(isPlayingProvider.notifier).toggle();
                    },
                    child: Container(
                      width: 52,
                      height: 52,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: PlayPauseAnimatedIcon(
                          isPlaying: isPlaying,
                          color: Colors.black,
                          size: 32,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.skip_next, color: Colors.white, size: 30),
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      ref.read(playbackQueueProvider.notifier).skipNext();
                    },
                  ),
                  IconButton(
                    icon: Icon(
                      repeatMode == SpotifyRepeatMode.one ? Icons.repeat_one : Icons.repeat,
                      color: repeatMode != SpotifyRepeatMode.off ? const Color(0xFF1ED760) : Colors.white54,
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
          ],
        ),
      ),
    );
  }
}
