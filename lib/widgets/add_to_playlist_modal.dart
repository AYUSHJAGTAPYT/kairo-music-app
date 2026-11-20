import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:legit_spotify_app/providers.dart';
import 'package:legit_spotify_app/providers/user_session_provider.dart';
import 'package:legit_spotify_app/services/audio_player_service.dart';
import 'package:legit_spotify_app/services/user_session_service.dart';

/// Pixel-perfect replica of modern Spotify's "Add to playlist" / Liked Songs modal
class AddToPlaylistModal extends ConsumerStatefulWidget {
  final TrackMetadata track;

  const AddToPlaylistModal({
    super.key,
    required this.track,
  });

  static Future<void> show(BuildContext context, {required TrackMetadata track}) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => AddToPlaylistModal(track: track),
    );
  }

  @override
  ConsumerState<AddToPlaylistModal> createState() => _AddToPlaylistModalState();
}

class _AddToPlaylistModalState extends ConsumerState<AddToPlaylistModal> {
  final UserSessionService _sessionService = UserSessionService.instance;

  @override
  Widget build(BuildContext context) {
    ref.watch(currentUserProvider);
    final isLiked = ref.watch(isLikedProvider);

    final userPlaylists = _sessionService.getUserPlaylists();

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF1E1E1E),
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Centered Drag Handle
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(top: 10, bottom: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFF535353),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Item 1: Liked Songs
            _buildPlaylistTile(
              leading: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF450AF5),
                      Color(0xFF8E8EE5),
                    ],
                  ),
                ),
                child: const Center(
                  child: Icon(Icons.favorite, color: Colors.white, size: 24),
                ),
              ),
              title: "Liked Songs",
              subtitle: null,
              isSelected: isLiked,
              onTap: () async {
                HapticFeedback.selectionClick();
                final nowLiked = await ref.read(isLikedProvider.notifier).toggle();
                ref.invalidate(currentUserProvider);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).hideCurrentSnackBar();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      backgroundColor: const Color(0xFF282828),
                      content: Text(
                        nowLiked ? "Added to Liked Songs" : "Removed from Liked Songs",
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                      ),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                }
              },
            ),

            const SizedBox(height: 4),

            // Item 2: New playlist
            _buildPlaylistTile(
              leading: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  color: const Color(0xFF282828),
                ),
                child: const Center(
                  child: Icon(Icons.add, color: Colors.white, size: 28),
                ),
              ),
              title: "New playlist",
              subtitle: null,
              showSelectionIndicator: false,
              isSelected: false,
              onTap: () => _showCreatePlaylistDialog(context),
            ),

            // Additional Items: User's Custom Playlists
            if (userPlaylists.isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                child: Divider(color: Colors.white12, height: 1),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: userPlaylists.length,
                  itemBuilder: (context, index) {
                    final p = userPlaylists[index];
                    final pTitle = p['title'] as String? ?? 'Untitled Playlist';
                    final inThisPlaylist = _sessionService.isTrackInPlaylist(pTitle, widget.track.title);
                    final rawTracks = p['tracks'] as List<dynamic>? ?? [];

                    return _buildPlaylistTile(
                      leading: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4),
                          color: const Color(0xFF282828),
                        ),
                        child: (p['image'] != null && (p['image'] as String).startsWith('http'))
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: Image.network(
                                  p['image'] as String,
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) => const Icon(Icons.music_note, color: Colors.white38),
                                ),
                              )
                            : const Icon(Icons.music_note, color: Colors.white38, size: 24),
                      ),
                      title: pTitle,
                      subtitle: "${rawTracks.length} ${rawTracks.length == 1 ? 'song' : 'songs'}",
                      isSelected: inThisPlaylist,
                      onTap: () async {
                        HapticFeedback.selectionClick();
                        final nowIn = await _sessionService.toggleTrackInPlaylist(
                          playlistTitle: pTitle,
                          trackTitle: widget.track.title,
                          trackArtist: widget.track.artist,
                          trackAlbum: widget.track.album,
                          trackArtworkUrl: widget.track.artworkUrl,
                          durationSeconds: widget.track.duration?.inSeconds,
                          fullStreamUrl: widget.track.directStreamUrl,
                          previewUrl: widget.track.previewUrl,
                        );
                        ref.invalidate(currentUserProvider);
                        setState(() {});
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).hideCurrentSnackBar();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              backgroundColor: const Color(0xFF282828),
                              content: Text(
                                nowIn ? "Added to $pTitle" : "Removed from $pTitle",
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                              ),
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        }
                      },
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPlaylistTile({
    required Widget leading,
    required String title,
    String? subtitle,
    required bool isSelected,
    bool showSelectionIndicator = true,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        splashColor: Colors.white.withValues(alpha: 0.08),
        highlightColor: Colors.white.withValues(alpha: 0.04),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: Row(
            children: [
              leading,
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.2,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 13,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              if (showSelectionIndicator) ...[
                const SizedBox(width: 12),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: isSelected ? const Color(0xFF1DB954) : Colors.transparent,
                    shape: BoxShape.circle,
                    border: isSelected
                        ? null
                        : Border.all(
                            color: Colors.white38,
                            width: 1.5,
                          ),
                  ),
                  child: isSelected
                      ? const Center(
                          child: Icon(
                            Icons.check,
                            color: Color(0xFF121212),
                            size: 16,
                          ),
                        )
                      : null,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showCreatePlaylistDialog(BuildContext parentContext) {
    final textController = TextEditingController();

    showDialog(
      context: parentContext,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF282828),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          title: const Text(
            "Give your playlist a name",
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: TextField(
            controller: textController,
            autofocus: true,
            style: const TextStyle(color: Colors.white, fontSize: 16),
            cursorColor: const Color(0xFF1DB954),
            decoration: const InputDecoration(
              hintText: "My playlist",
              hintStyle: TextStyle(color: Colors.white38),
              enabledBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: Color(0xFF1DB954)),
              ),
              focusedBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: Color(0xFF1DB954), width: 2),
              ),
            ),
          ),
          actionsPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text(
                "Cancel",
                style: TextStyle(color: Colors.white70, fontSize: 15),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1DB954),
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              ),
              onPressed: () async {
                final name = textController.text.trim();
                Navigator.pop(dialogContext);

                final created = await _sessionService.createPlaylistWithTrack(
                  title: name,
                  trackTitle: widget.track.title,
                  trackArtist: widget.track.artist,
                  trackAlbum: widget.track.album,
                  trackArtworkUrl: widget.track.artworkUrl,
                  durationSeconds: widget.track.duration?.inSeconds,
                  fullStreamUrl: widget.track.directStreamUrl,
                  previewUrl: widget.track.previewUrl,
                );

                ref.invalidate(currentUserProvider);
                setState(() {});

                if (parentContext.mounted) {
                  ScaffoldMessenger.of(parentContext).hideCurrentSnackBar();
                  ScaffoldMessenger.of(parentContext).showSnackBar(
                    SnackBar(
                      backgroundColor: const Color(0xFF282828),
                      content: Text(
                        "Created '${created['title']}' and added '${widget.track.title}'",
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                      ),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                }
              },
              child: const Text(
                "Create",
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
            ),
          ],
        );
      },
    );
  }
}
