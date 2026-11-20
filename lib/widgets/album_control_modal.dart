import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers.dart';
import '../services/audio_player_service.dart';
import 'song_share_modal.dart';

class AlbumControlModal extends ConsumerWidget {
  final TrackMetadata track;

  const AlbumControlModal({super.key, required this.track});

  static Future<void> show(BuildContext context, TrackMetadata track) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (context) => AlbumControlModal(track: track),
    );
  }

  Widget _buildPlaceholder([double size = 140]) {
    return Container(
      width: size,
      height: size,
      color: const Color(0xFF282828),
      child: Center(
        child: Icon(Icons.music_note, color: Colors.white54, size: size * 0.4),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isLiked = ref.watch(isLikedProvider);

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF191919),
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 20),

              // Track / Album Art thumbnail (Square 140dp) matching Album Control.png
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: (track.artworkUrl != null && track.artworkUrl!.isNotEmpty)
                    ? Image.network(
                        track.artworkUrl!,
                        width: 140,
                        height: 140,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) => (track.assetArtwork != null)
                            ? Image.asset(
                                track.assetArtwork!,
                                width: 140,
                                height: 140,
                                fit: BoxFit.cover,
                                errorBuilder: (c, e, s) => _buildPlaceholder(),
                              )
                            : _buildPlaceholder(),
                      )
                    : (track.assetArtwork != null)
                        ? Image.asset(
                            track.assetArtwork!,
                            width: 140,
                            height: 140,
                            fit: BoxFit.cover,
                            errorBuilder: (c, e, s) => _buildPlaceholder(),
                          )
                        : _buildPlaceholder(),
              ),
              const SizedBox(height: 16),

              // Title and Artist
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

              const SizedBox(height: 20),

              // Action List matching Album Control.png 1:1
              _buildActionTile(
                icon: isLiked ? Icons.favorite : Icons.favorite_border,
                iconColor: isLiked ? const Color(0xFF1ED760) : Colors.white,
                title: isLiked ? "Liked" : "Like",
                onTap: () {
                  ref.read(isLikedProvider.notifier).toggle();
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(!isLiked ? "Added to your Liked Songs" : "Removed from Liked Songs"),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                },
              ),

              _buildActionTile(
                icon: Icons.person_outline,
                title: "View artist",
                onTap: () {
                  Navigator.pop(context);
                  ref.read(searchTermProvider.notifier).setQuery(track.artist.split(',').first.trim());
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text("Opened artist profile for ${track.artist}")),
                  );
                },
              ),

              _buildActionTile(
                icon: Icons.share_outlined,
                title: "Share",
                onTap: () {
                  Navigator.pop(context);
                  SongShareModal.show(context, track);
                },
              ),

              _buildActionTile(
                icon: Icons.favorite_border,
                title: "Like all songs",
                onTap: () {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text("Added all songs to Liked Songs")),
                  );
                },
              ),

              _buildActionTile(
                icon: Icons.playlist_add,
                title: "Add to playlist",
                onTap: () {
                  Navigator.pop(context);
                  _showAddToPlaylistDialog(context, ref);
                },
              ),

              _buildActionTile(
                icon: Icons.queue_music,
                title: "Add to queue",
                onTap: () {
                  ref.read(playbackQueueProvider.notifier).addToQueue(track);
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text("Added ${track.title} to play next")),
                  );
                },
              ),

              _buildActionTile(
                icon: Icons.radio,
                title: "Go to radio",
                onTap: () {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text("Playing ${track.title} Radio")),
                  );
                },
              ),

              const SizedBox(height: 12),

              // Bottom Close Button matching Album Control.png
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text(
                  "Close",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),

              const SizedBox(height: 16),
            ],
          ),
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
        style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 0),
      onTap: onTap,
    );
  }

  void _showAddToPlaylistDialog(BuildContext context, WidgetRef ref) {
    final playlists = ref.read(userPlaylistsProvider).where((p) => p["type"] == "playlist").toList();

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "Add to playlist",
                style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              ...playlists.map((pl) => ListTile(
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: Image.asset(pl["image"] as String? ?? "assets/liked-tracks.jpg", width: 44, height: 44, fit: BoxFit.cover),
                ),
                title: Text(pl["title"] as String, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                subtitle: Text(pl["subtitle"] as String, style: const TextStyle(color: Colors.white54, fontSize: 12)),
                onTap: () {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text("Added ${track.title} to ${pl["title"]}")),
                  );
                },
              )),
            ],
          ),
        ),
      ),
    );
  }
}
