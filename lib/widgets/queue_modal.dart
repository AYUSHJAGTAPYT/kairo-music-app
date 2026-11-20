import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers.dart';
import '../services/audio_player_service.dart';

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

  Widget _buildPlaceholder([double size = 48]) {
    return Container(
      width: size,
      height: size,
      color: const Color(0xFF282828),
      child: Center(
        child: Icon(Icons.music_note, color: Colors.white54, size: size * 0.45),
      ),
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
                        maxLines: 1,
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

                  // Now Playing Track Row matching Album Radio.png
                  if (currentTrack != null)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: (currentTrack.artworkUrl != null && currentTrack.artworkUrl!.isNotEmpty)
                            ? Image.network(
                                currentTrack.artworkUrl!,
                                width: 48,
                                height: 48,
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) => (currentTrack.assetArtwork != null)
                                    ? Image.asset(
                                        currentTrack.assetArtwork!,
                                        width: 48,
                                        height: 48,
                                        fit: BoxFit.cover,
                                        errorBuilder: (c, e, s) => _buildPlaceholder(48),
                                      )
                                    : _buildPlaceholder(48),
                              )
                            : (currentTrack.assetArtwork != null)
                                ? Image.asset(
                                    currentTrack.assetArtwork!,
                                    width: 48,
                                    height: 48,
                                    fit: BoxFit.cover,
                                    errorBuilder: (c, e, s) => _buildPlaceholder(48),
                                  )
                                : _buildPlaceholder(48),
                      ),
                      title: Text(
                        currentTrack.title,
                        style: const TextStyle(
                          color: Color(0xFF1ED760), // Active green from Album Radio.png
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

                  // Upcoming Tracks List
                  ...upcomingTracks.asMap().entries.map((entry) {
                    final subIdx = entry.key;
                    final track = entry.value;
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: (track.artworkUrl != null && track.artworkUrl!.isNotEmpty)
                            ? Image.network(
                                track.artworkUrl!,
                                width: 44,
                                height: 44,
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) => (track.assetArtwork != null)
                                    ? Image.asset(
                                        track.assetArtwork!,
                                        width: 44,
                                        height: 44,
                                        fit: BoxFit.cover,
                                        errorBuilder: (c, e, s) => _buildPlaceholder(44),
                                      )
                                    : _buildPlaceholder(44),
                              )
                            : (track.assetArtwork != null)
                                ? Image.asset(
                                    track.assetArtwork!,
                                    width: 44,
                                    height: 44,
                                    fit: BoxFit.cover,
                                    errorBuilder: (c, e, s) => _buildPlaceholder(44),
                                  )
                                : _buildPlaceholder(44),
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
                      trailing: const Icon(Icons.drag_handle, color: Colors.white38, size: 22),
                      onTap: () {
                        ref.read(playbackQueueProvider.notifier).playIndex(currentIndex + 1 + subIdx);
                      },
                    );
                  }),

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
                    onPressed: () => ref.read(isShuffleProvider.notifier).toggle(),
                  ),
                  IconButton(
                    icon: const Icon(Icons.skip_previous, color: Colors.white, size: 30),
                    onPressed: () => ref.read(playbackQueueProvider.notifier).skipPrevious(),
                  ),
                  GestureDetector(
                    onTap: () {
                      ref.read(isPlayingProvider.notifier).toggle();
                    },
                    child: Container(
                      width: 52,
                      height: 52,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isPlaying ? Icons.pause : Icons.play_arrow,
                        color: Colors.black,
                        size: 32,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.skip_next, color: Colors.white, size: 30),
                    onPressed: () => ref.read(playbackQueueProvider.notifier).skipNext(),
                  ),
                  IconButton(
                    icon: Icon(
                      repeatMode == SpotifyRepeatMode.one
                          ? Icons.repeat_one
                          : Icons.repeat,
                      color: repeatMode != SpotifyRepeatMode.off
                          ? const Color(0xFF1ED760)
                          : Colors.white54,
                      size: 24,
                    ),
                    onPressed: () => ref.read(repeatModeProvider.notifier).cycle(),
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
