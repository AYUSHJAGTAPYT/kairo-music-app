import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../providers.dart';
import '../services/audio_player_service.dart';
import '../services/download_manager_service.dart';
import '../services/search_service.dart';
import '../services/user_session_service.dart';

/// Pixel-perfect replica of modern Spotify's Playlist Options modal
/// Built strictly following the local UI Kit specification in Album Control.png
class PlaylistControlModal extends ConsumerStatefulWidget {
  final String title;
  final String subtitle;
  final String coverImage;
  final String? coverUrl;
  final Color headerColor;
  final List<SearchTrack> tracks;
  final VoidCallback? onPlaylistDeleted;
  final ValueChanged<String>? onPlaylistRenamed;
  final ValueChanged<SearchTrack>? onTrackAdded;

  const PlaylistControlModal({
    super.key,
    required this.title,
    required this.subtitle,
    required this.coverImage,
    this.coverUrl,
    this.headerColor = const Color(0xFF1E3264),
    required this.tracks,
    this.onPlaylistDeleted,
    this.onPlaylistRenamed,
    this.onTrackAdded,
  });

  static Future<void> show(
    BuildContext context, {
    required String title,
    required String subtitle,
    required String coverImage,
    String? coverUrl,
    Color headerColor = const Color(0xFF1E3264),
    required List<SearchTrack> tracks,
    VoidCallback? onPlaylistDeleted,
    ValueChanged<String>? onPlaylistRenamed,
    ValueChanged<SearchTrack>? onTrackAdded,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (context) => PlaylistControlModal(
        title: title,
        subtitle: subtitle,
        coverImage: coverImage,
        coverUrl: coverUrl,
        headerColor: headerColor,
        tracks: tracks,
        onPlaylistDeleted: onPlaylistDeleted,
        onPlaylistRenamed: onPlaylistRenamed,
        onTrackAdded: onTrackAdded,
      ),
    );
  }

  @override
  ConsumerState<PlaylistControlModal> createState() => _PlaylistControlModalState();
}

class _PlaylistControlModalState extends ConsumerState<PlaylistControlModal> {
  late String _currentTitle;

  @override
  void initState() {
    super.initState();
    _currentTitle = widget.title;
  }

  bool get _isLikedSongs => _currentTitle.trim().toLowerCase() == "liked songs";
  bool get _isBlend => widget.subtitle.toLowerCase().contains("blend") || _currentTitle.toLowerCase().contains("blend");

  Widget _buildPlaceholder([double size = 140]) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF282828),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Center(
        child: Icon(Icons.music_note, color: Colors.white54, size: size * 0.4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final downloadedSet = ref.watch(downloadedPlaylistsProvider);
    final isDownloaded = downloadedSet.contains(_currentTitle);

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
              const SizedBox(height: 12),

              // Spotify Drag handle
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Playlist Art thumbnail (140dp square with rounded corners) matching Album Control.png
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: (widget.coverUrl != null && widget.coverUrl!.isNotEmpty)
                    ? Image.network(
                        widget.coverUrl!,
                        width: 140,
                        height: 140,
                        fit: BoxFit.cover,
                        errorBuilder: (ctx, err, stack) => _buildLocalImage(),
                      )
                    : _buildLocalImage(),
              ),

              const SizedBox(height: 16),

              // Playlist Title & Subtitle
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24.0),
                child: Column(
                  children: [
                    Text(
                      _currentTitle,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Montserrat',
                      ),
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.subtitle,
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

              // 1. Add to this playlist
              _buildActionTile(
                icon: Icons.add_circle_outline_rounded,
                title: "Add to this playlist",
                onTap: () {
                  Navigator.pop(context);
                  _showAddTracksSheet(context);
                },
              ),

              // 2. Download all songs in playlist
              _buildActionTile(
                icon: isDownloaded ? Icons.download_done_rounded : Icons.download_outlined,
                iconColor: isDownloaded ? const Color(0xFF1ED760) : Colors.white,
                title: isDownloaded ? "Downloaded" : "Download",
                onTap: () {
                  ref.read(downloadedPlaylistsProvider.notifier).toggleDownload(_currentTitle);
                  if (!isDownloaded) {
                    final trackPayload = widget.tracks.map((t) => {
                      'title': t.title,
                      'artist': t.artist,
                      'album': t.album.isNotEmpty ? t.album : _currentTitle,
                      'artworkUrl': t.artworkUrl,
                      'durationSeconds': t.duration.inSeconds,
                      'fullStreamUrl': t.fullStreamUrl,
                    }).toList();
                    DownloadManagerService.instance.downloadPlaylist(
                      playlistTitle: _currentTitle,
                      tracks: trackPayload,
                    );
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Downloading ${widget.tracks.length} songs for offline listening')),
                    );
                  } else {
                    for (final t in widget.tracks) {
                      DownloadManagerService.instance.deleteDownload(t.title, t.artist);
                    }
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Removed playlist from downloads')),
                    );
                  }
                  Navigator.pop(context);
                },
              ),

              // 3. Share Playlist
              _buildActionTile(
                icon: Icons.share_outlined,
                title: "Share",
                onTap: () {
                  Navigator.pop(context);
                  _sharePlaylist();
                },
              ),

              // 4. Like all songs
              _buildActionTile(
                icon: Icons.favorite_border,
                title: "Like all songs",
                onTap: () {
                  Navigator.pop(context);
                  for (final t in widget.tracks) {
                    UserSessionService.instance.toggleLikeTrack(
                      title: t.title,
                      artist: t.artist,
                      artworkUrl: t.artworkUrl,
                      album: _currentTitle,
                    );
                  }
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text("Added all ${widget.tracks.length} songs to Liked Songs")),
                  );
                },
              ),

              // 5. Add to queue
              _buildActionTile(
                icon: Icons.queue_music,
                title: "Add to queue",
                onTap: () {
                  Navigator.pop(context);
                  for (final t in widget.tracks) {
                    ref.read(playbackQueueProvider.notifier).addToQueue(
                      TrackMetadata(
                        title: t.title,
                        artist: t.artist,
                        album: t.album.isNotEmpty ? t.album : _currentTitle,
                        artworkUrl: t.artworkUrl,
                        directStreamUrl: t.fullStreamUrl,
                        previewUrl: t.previewUrl,
                        duration: t.duration,
                      ),
                    );
                  }
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text("Added ${widget.tracks.length} songs to play next")),
                  );
                },
              ),

              // 6. Edit playlist name (For non-Liked Songs)
              if (!_isLikedSongs)
                _buildActionTile(
                  icon: Icons.edit_outlined,
                  title: "Edit playlist",
                  onTap: () {
                    Navigator.pop(context);
                    _showRenameDialog(context);
                  },
                ),

              // 7. Make collaborative / Invite friends
              _buildActionTile(
                icon: Icons.group_add_outlined,
                title: "Invite collaborators",
                onTap: () {
                  Navigator.pop(context);
                  _shareCollabLink();
                },
              ),

              // 8. Go to playlist radio
              _buildActionTile(
                icon: Icons.radio,
                title: "Go to playlist radio",
                onTap: () {
                  Navigator.pop(context);
                  if (widget.tracks.isNotEmpty) {
                    final first = widget.tracks.first;
                    ref.read(audioPlayerServiceProvider).playTrack(
                      title: first.title,
                      artist: first.artist,
                      album: _currentTitle,
                      artworkUrl: first.artworkUrl,
                      duration: first.duration,
                    );
                  }
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text("Playing $_currentTitle Radio")),
                  );
                },
              ),

              // 9. Delete Playlist (or Leave Blend)
              if (!_isLikedSongs)
                _buildActionTile(
                  icon: Icons.delete_outline,
                  iconColor: const Color(0xFFE91429),
                  title: _isBlend ? "Leave Blend" : "Delete playlist",
                  titleColor: const Color(0xFFE91429),
                  onTap: () {
                    Navigator.pop(context);
                    _confirmDeletePlaylist(context);
                  },
                ),

              const SizedBox(height: 12),

              // Close Button matching Album Control.png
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

  Widget _buildLocalImage() {
    if (widget.coverImage.isNotEmpty && !widget.coverImage.startsWith('http')) {
      return Image.asset(
        widget.coverImage,
        width: 140,
        height: 140,
        fit: BoxFit.cover,
        errorBuilder: (ctx, err, stack) => _buildPlaceholder(),
      );
    }
    return _buildPlaceholder();
  }

  Widget _buildActionTile({
    required IconData icon,
    Color iconColor = Colors.white,
    required String title,
    Color titleColor = Colors.white,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Icon(icon, color: iconColor, size: 24),
      title: Text(
        title,
        style: TextStyle(color: titleColor, fontSize: 15, fontWeight: FontWeight.w600),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 0),
      onTap: onTap,
    );
  }

  void _sharePlaylist() {
    final link = "https://kairo.app/playlist?title=${Uri.encodeComponent(_currentTitle)}";
    final msg = Uri.encodeComponent("Listen to '$_currentTitle' on Kairo Music:\n$link");
    final whatsappUrl = Uri.parse("https://wa.me/?text=$msg");

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text("Share Playlist", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              ListTile(
                leading: const Icon(Icons.copy_rounded, color: Color(0xFF1ED760)),
                title: const Text("Copy Link", style: TextStyle(color: Colors.white)),
                onTap: () {
                  Clipboard.setData(ClipboardData(text: link));
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text("Playlist link copied to clipboard")),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.chat_bubble_outline, color: Color(0xFF25D366)),
                title: const Text("Share on WhatsApp", style: TextStyle(color: Colors.white)),
                onTap: () async {
                  Navigator.pop(ctx);
                  try {
                    if (await canLaunchUrl(whatsappUrl)) {
                      await launchUrl(whatsappUrl, mode: LaunchMode.externalApplication);
                    }
                  } catch (_) {}
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _shareCollabLink() {
    final link = "https://kairo.app/collab/join?id=COL-${DateTime.now().millisecondsSinceEpoch % 100000}";
    Clipboard.setData(ClipboardData(text: link));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text("Collaborator invite link copied: $link"),
        backgroundColor: const Color(0xFF1ED760),
      ),
    );
  }

  void _showRenameDialog(BuildContext context) {
    final controller = TextEditingController(text: _currentTitle);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF242424),
        title: const Text("Rename Playlist", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: "Enter playlist name",
            hintStyle: TextStyle(color: Colors.white38),
            focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFF1ED760))),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Cancel", style: TextStyle(color: Colors.white70)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1ED760)),
            onPressed: () {
              final newName = controller.text.trim();
              if (newName.isNotEmpty && newName != _currentTitle) {
                ref.read(userPlaylistsProvider.notifier).renamePlaylist(_currentTitle, newName);
                setState(() => _currentTitle = newName);
                widget.onPlaylistRenamed?.call(newName);
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Renamed playlist to "$newName"')),
                );
              }
            },
            child: const Text("Save", style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _confirmDeletePlaylist(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF242424),
        title: Text(
          _isBlend ? "Leave Blend?" : "Delete Playlist?",
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        content: Text(
          _isBlend
              ? "Are you sure you want to leave this Blend? It will be removed from Your Library."
              : 'Are you sure you want to delete "$_currentTitle"? This cannot be undone.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Cancel", style: TextStyle(color: Colors.white70)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFE91429)),
            onPressed: () {
              ref.read(userPlaylistsProvider.notifier).deletePlaylist(_currentTitle);
              Navigator.pop(ctx);
              widget.onPlaylistDeleted?.call();
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Removed "$_currentTitle" from Your Library')),
              );
            },
            child: Text(
              _isBlend ? "Leave" : "Delete",
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  /// Live Search sheet to find and add tracks directly into this playlist
  void _showAddTracksSheet(BuildContext context) {
    final searchCtrl = TextEditingController();
    List<SearchTrack> searchResults = [];
    bool isSearching = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalCtx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          return Container(
            height: MediaQuery.of(ctx).size.height * 0.85,
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 16,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
            ),
            decoration: const BoxDecoration(
              color: Color(0xFF181818),
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  "Add to '$_currentTitle'",
                  style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold, fontFamily: 'Montserrat'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: searchCtrl,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  decoration: InputDecoration(
                    hintText: "Search songs or artists...",
                    hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                    prefixIcon: const Icon(Icons.search, color: Color(0xFF1ED760)),
                    filled: true,
                    fillColor: const Color(0xFF242424),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  ),
                  onChanged: (val) async {
                    if (val.trim().isEmpty) {
                      setModalState(() {
                        searchResults = [];
                        isSearching = false;
                      });
                      return;
                    }
                    setModalState(() => isSearching = true);
                    try {
                      final res = await SearchEngineService().search(val);
                      if (ctx.mounted) {
                        setModalState(() {
                          searchResults = res.tracks;
                          isSearching = false;
                        });
                      }
                    } catch (_) {
                      if (ctx.mounted) setModalState(() => isSearching = false);
                    }
                  },
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: isSearching
                      ? const Center(child: CircularProgressIndicator(color: Color(0xFF1ED760), strokeWidth: 2))
                      : searchResults.isEmpty
                          ? Center(
                              child: Text(
                                searchCtrl.text.isEmpty ? "Type above to search for tracks to add" : "No tracks found",
                                style: const TextStyle(color: Colors.white38, fontSize: 13),
                              ),
                            )
                          : ListView.builder(
                              physics: const BouncingScrollPhysics(),
                              itemCount: searchResults.length,
                              itemBuilder: (ctx, idx) {
                                final track = searchResults[idx];
                                return ListTile(
                                  contentPadding: const EdgeInsets.symmetric(vertical: 4),
                                  leading: ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: track.artworkUrl.isNotEmpty
                                        ? Image.network(track.artworkUrl, width: 44, height: 44, fit: BoxFit.cover, errorBuilder: (c, e, s) => _buildPlaceholder(44))
                                        : _buildPlaceholder(44),
                                  ),
                                  title: Text(track.title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14), maxLines: 1, overflow: TextOverflow.ellipsis),
                                  subtitle: Text(track.artist, style: const TextStyle(color: Colors.white54, fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
                                  trailing: IconButton(
                                    icon: const Icon(Icons.add_circle_outline, color: Color(0xFF1ED760), size: 24),
                                    onPressed: () async {
                                      await UserSessionService.instance.toggleTrackInPlaylist(
                                        playlistTitle: _currentTitle,
                                        trackTitle: track.title,
                                        trackArtist: track.artist,
                                        trackArtworkUrl: track.artworkUrl,
                                        fullStreamUrl: track.fullStreamUrl,
                                        previewUrl: track.previewUrl,
                                        durationSeconds: track.duration.inSeconds,
                                      );
                                      widget.onTrackAdded?.call(track);
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text('Added "${track.title}" to $_currentTitle'),
                                            backgroundColor: const Color(0xFF1ED760),
                                            duration: const Duration(seconds: 1),
                                          ),
                                        );
                                      }
                                    },
                                  ),
                                );
                              },
                            ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
