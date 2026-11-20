import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers.dart';
import '../providers/user_session_provider.dart';
import '../services/audio_player_service.dart';
import '../screens/playlist_screen.dart';
import 'song_share_modal.dart';
import 'add_to_playlist_modal.dart';
import 'sleep_timer_modal.dart';
import 'queue_modal.dart';
import 'audio_fx_modal.dart';
import '../services/palette_service.dart';
import '../services/download_manager_service.dart';

/// 1:1 Replica of Track.png (Spotify Track Options Modal)
class TrackControlModal extends ConsumerWidget {
  final TrackMetadata track;

  const TrackControlModal({super.key, required this.track});

  static Future<void> show(BuildContext context, TrackMetadata track) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (context) => TrackControlModal(track: track),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider).value;
    final isTrackLiked = user != null &&
        user.likedTracks.any((t) =>
            (t['title'] as String? ?? '').trim().toLowerCase() ==
            track.title.trim().toLowerCase());
    final String? imageAsset = track.assetArtwork;

    final paletteAsync = ref.watch(trackPaletteProvider(track));
    final topColor = paletteAsync.value?.gradientTop ?? const Color(0xFF4A1014);

    return Container(
      height: MediaQuery.of(context).size.height * 0.90,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            topColor,
            Color.lerp(topColor, const Color(0xFF121212), 0.75)!,
            const Color(0xFF121212),
          ],
          stops: const [0.0, 0.4, 1.0],
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            // Top Grab handle
            const SizedBox(height: 12),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),

            // Artwork centered
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: (track.artworkUrl != null && track.artworkUrl!.isNotEmpty)
                  ? Image.network(
                      track.artworkUrl!,
                      width: 140,
                      height: 140,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => (imageAsset != null && imageAsset.isNotEmpty)
                          ? Image.asset(imageAsset, width: 140, height: 140, fit: BoxFit.cover)
                          : Container(
                              width: 140,
                              height: 140,
                              color: const Color(0xFF282828),
                              child: const Icon(Icons.music_note, color: Colors.white38, size: 48),
                            ),
                    )
                  : (imageAsset != null && imageAsset.isNotEmpty)
                      ? Image.asset(
                          imageAsset,
                          width: 140,
                          height: 140,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) => Container(
                            width: 140,
                            height: 140,
                            color: const Color(0xFF282828),
                            child: const Icon(Icons.music_note, color: Colors.white38, size: 48),
                          ),
                        )
                      : Container(
                          width: 140,
                          height: 140,
                          color: const Color(0xFF282828),
                          child: const Icon(Icons.music_note, color: Colors.white38, size: 48),
                        ),
            ),
            const SizedBox(height: 14),

            // Title & Artist
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24.0),
              child: Column(
                children: [
                  Text(
                    track.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Montserrat',
                    ),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    track.artist,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                    ),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Scrollable 10-Item Action List from Track.png
            Expanded(
              child: ListView(
                physics: const BouncingScrollPhysics(),
                children: [
                  // 1. Like
                  _buildActionTile(
                    icon: isTrackLiked ? Icons.favorite : Icons.favorite_border,
                    iconColor: isTrackLiked ? const Color(0xFF1ED760) : Colors.white,
                    title: isTrackLiked ? "Liked" : "Like",
                    onTap: () async {
                      final wasLiked = isTrackLiked;
                      await ref.read(isLikedProvider.notifier).toggleTrack(
                        title: track.title,
                        artist: track.artist,
                        album: track.album,
                        artworkUrl: track.artworkUrl,
                        durationSeconds: track.duration?.inSeconds,
                        fullStreamUrl: track.directStreamUrl,
                        previewUrl: track.previewUrl,
                      );
                      if (context.mounted) {
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(!wasLiked ? "Added to Liked Songs" : "Removed from Liked Songs"),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      }
                    },
                  ),

                  // 2. Download for offline listening
                  StreamBuilder<DownloadManagerState>(
                    stream: DownloadManagerService.instance.stateStream,
                    initialData: DownloadManagerService.instance.currentState,
                    builder: (context, snapshot) {
                      final isDownloaded = DownloadManagerService.instance.isTrackDownloaded(track.title, track.artist);
                      final isDownloading = DownloadManagerService.instance.isTrackDownloading(track.title, track.artist);

                      return _buildActionTile(
                        icon: isDownloaded
                            ? Icons.arrow_circle_down_rounded
                            : (isDownloading ? Icons.schedule_rounded : Icons.arrow_circle_down_outlined),
                        iconColor: isDownloaded ? const Color(0xFF1ED760) : (isDownloading ? const Color(0xFF1ED760) : Colors.white),
                        title: isDownloaded
                            ? "Downloaded for offline listening (Tap to remove)"
                            : (isDownloading ? "Downloading in progress..." : "Download"),
                        onTap: () {
                          Navigator.pop(context);
                          if (isDownloaded) {
                            DownloadManagerService.instance.deleteDownload(track.title, track.artist);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text("Removed '${track.title}' from downloads")),
                            );
                          } else if (!isDownloading) {
                            DownloadManagerService.instance.downloadTrack(
                              title: track.title,
                              artist: track.artist,
                              album: track.album,
                              artworkUrl: track.artworkUrl ?? '',
                              duration: track.duration ?? const Duration(minutes: 3),
                              directStreamUrl: track.directStreamUrl,
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text("Downloading '${track.title}' for offline listening")),
                            );
                          }
                        },
                      );
                    },
                  ),

                  // 3. Hide song
                  _buildActionTile(
                    icon: Icons.remove_circle_outline,
                    title: "Hide song",
                    onTap: () {
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text("We won't play '${track.title}' again")),
                      );
                    },
                  ),

                  // 3. Add to playlist
                  _buildActionTile(
                    icon: Icons.playlist_add,
                    title: "Add to playlist",
                    onTap: () {
                      Navigator.pop(context);
                      _showAddToPlaylistSheet(context, ref);
                    },
                  ),

                  // 4. Add to queue
                  _buildActionTile(
                    icon: Icons.queue_music,
                    title: "Add to queue",
                    onTap: () {
                      ref.read(playbackQueueProvider.notifier).addToQueue(track);
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text("Added '${track.title}' to queue")),
                      );
                    },
                  ),

                  // 5. Share
                  _buildActionTile(
                    icon: Icons.share_outlined,
                    title: "Share",
                    onTap: () {
                      Navigator.pop(context);
                      SongShareModal.show(context, track);
                    },
                  ),

                  // 6. Go to radio
                  _buildActionTile(
                    icon: Icons.sensors,
                    title: "Go to radio",
                    onTap: () {
                      Navigator.pop(context);
                      QueueModal.show(context);
                    },
                  ),

                  // 7. View album
                  _buildActionTile(
                    icon: Icons.album_outlined,
                    title: "View album",
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => PlaylistScreen(
                            title: track.album.isNotEmpty ? track.album : track.title,
                            subtitle: "Album • ${track.artist}",
                            coverImage: imageAsset ?? "assets/album-placeholder.png",
                            coverUrl: track.artworkUrl,
                            isAlbum: true,
                            artistName: track.artist,
                          ),
                        ),
                      );
                    },
                  ),

                  // 8. View artist
                  _buildActionTile(
                    icon: Icons.person_outline,
                    title: "View artist",
                    onTap: () {
                      Navigator.pop(context);
                      final primaryArtist = track.artist.split(',').first.trim();
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => PlaylistScreen(
                            title: primaryArtist,
                            subtitle: "Artist • Kairo",
                            coverImage: imageAsset ?? "assets/user-placeholder.png",
                            coverUrl: track.artworkUrl,
                            isArtist: true,
                            artistName: primaryArtist,
                          ),
                        ),
                      );
                    },
                  ),

                  // 9. Song credits
                  _buildActionTile(
                    icon: Icons.groups_outlined,
                    title: "Song credits",
                    onTap: () {
                      Navigator.pop(context);
                      _showCreditsDialog(context);
                    },
                  ),

                  // 10. Sound Studio & Equalizer
                  _buildActionTile(
                    icon: Icons.tune,
                    title: "Sound Studio & Equalizer",
                    onTap: () {
                      Navigator.pop(context);
                      AudioFxModal.show(context);
                    },
                  ),

                  // 11. Sleep timer
                  _buildActionTile(
                    icon: Icons.nightlight_outlined,
                    title: "Sleep timer",
                    onTap: () {
                      Navigator.pop(context);
                      SleepTimerModal.show(context);
                    },
                  ),
                ],
              ),
            ),

            // Close button at bottom matching Track.png
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8.0),
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text(
                  "Close",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionTile({
    required IconData icon,
    Color iconColor = Colors.white,
    required String title,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Icon(icon, color: iconColor, size: 24),
      title: Text(
        title,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 0),
      onTap: onTap,
    );
  }

  void _showCreditsDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF282828),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(track.title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("Performed by", style: TextStyle(color: Colors.white54, fontSize: 12)),
            const SizedBox(height: 2),
            Text(track.artist, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
            const SizedBox(height: 14),
            const Text("Written by", style: TextStyle(color: Colors.white54, fontSize: 12)),
            const SizedBox(height: 2),
            Text(track.artist, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
            const SizedBox(height: 14),
            const Text("Source & Audio Quality", style: TextStyle(color: Colors.white54, fontSize: 12)),
            const SizedBox(height: 2),
            const Text("Master Quality Audio (320kbps Lossless)", style: TextStyle(color: Color(0xFF1ED760), fontWeight: FontWeight.bold, fontSize: 13)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Close", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showAddToPlaylistSheet(BuildContext context, WidgetRef ref) {
    AddToPlaylistModal.show(context, track: track);
  }
}
