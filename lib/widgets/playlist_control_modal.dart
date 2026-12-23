import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../providers.dart';
import '../providers/user_session_provider.dart';
import '../services/audio_player_service.dart';
import '../services/download_manager_service.dart';
import '../services/search_service.dart';
import '../services/subscription_service.dart';
import '../services/user_session_service.dart';
import '../theme.dart';
import 'kairo_ui.dart';
import 'subscription_paywall_modal.dart';

/// Pixel-perfect replica of modern Spotify's Playlist Options modal
/// Built strictly following the local UI Kit specification in Album Control.png
class PlaylistControlModal extends ConsumerStatefulWidget {
  final String title;
  final String subtitle;
  final String coverImage;
  final String? coverUrl;
  final Color headerColor;
  final List<SearchTrack> tracks;
  final BuildContext? hostContext;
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
    this.hostContext,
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
      builder: (_) => PlaylistControlModal(
        title: title,
        subtitle: subtitle,
        coverImage: coverImage,
        coverUrl: coverUrl,
        headerColor: headerColor,
        tracks: tracks,
        hostContext: context,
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
                  final parentCtx = _resolveParentContext(context);
                  final container = ProviderScope.containerOf(parentCtx);
                  Navigator.pop(context);
                  _showAddTracksSheet(parentCtx, container);
                },
              ),

              // 2. Download all songs in playlist
              _buildActionTile(
                icon: isDownloaded ? Icons.download_done_rounded : Icons.download_outlined,
                iconColor: isDownloaded ? const Color(0xFF1ED760) : Colors.white,
                title: isDownloaded ? "Downloaded" : "Download",
                onTap: () async {
                  final parentCtx = _resolveParentContext(context);
                  final container = ProviderScope.containerOf(parentCtx);
                  Navigator.pop(context);
                  if (!isDownloaded && widget.tracks.isEmpty) {
                    ScaffoldMessenger.maybeOf(parentCtx)?.showSnackBar(
                      const SnackBar(content: Text('Add songs before downloading this playlist')),
                    );
                    return;
                  }
                  await container.read(downloadedPlaylistsProvider.notifier).setDownloaded(_currentTitle, !isDownloaded);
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
                    if (parentCtx.mounted) {
                      ScaffoldMessenger.maybeOf(parentCtx)?.showSnackBar(
                        SnackBar(content: Text('Downloading ${widget.tracks.length} songs for offline listening')),
                      );
                    }
                  } else {
                    for (final t in widget.tracks) {
                      DownloadManagerService.instance.deleteDownload(t.title, t.artist);
                    }
                    if (parentCtx.mounted) {
                      ScaffoldMessenger.maybeOf(parentCtx)?.showSnackBar(
                        const SnackBar(content: Text('Removed playlist from downloads')),
                      );
                    }
                  }
                },
              ),

              // 3. Share Playlist
              _buildActionTile(
                icon: Icons.share_outlined,
                title: "Share",
                onTap: () {
                  final parentCtx = _resolveParentContext(context);
                  Navigator.pop(context);
                  _sharePlaylist(parentCtx);
                },
              ),

              // 4. Like all songs
              _buildActionTile(
                icon: Icons.favorite_border,
                title: "Like all songs",
                onTap: () async {
                  final parentCtx = _resolveParentContext(context);
                  final container = ProviderScope.containerOf(parentCtx);
                  Navigator.pop(context);
                  if (widget.tracks.isEmpty) {
                    ScaffoldMessenger.maybeOf(parentCtx)?.showSnackBar(
                      const SnackBar(content: Text("This playlist has no songs yet")),
                    );
                    return;
                  }
                  final payload = widget.tracks.map((t) => {
                    'id': t.id,
                    'title': t.title,
                    'artist': t.artist,
                    'album': _currentTitle,
                    'artworkUrl': t.artworkUrl,
                    'durationSeconds': t.duration.inSeconds,
                    'fullStreamUrl': t.fullStreamUrl,
                    'previewUrl': t.previewUrl,
                  }).toList();
                  final addedCount = await UserSessionService.instance.likeTracksBatch(payload);
                  container.invalidate(currentUserProvider);
                  if (parentCtx.mounted) {
                    ScaffoldMessenger.maybeOf(parentCtx)?.showSnackBar(
                      SnackBar(
                        content: Text(
                          addedCount > 0
                              ? "Added $addedCount ${addedCount == 1 ? 'song' : 'songs'} to Liked Songs"
                              : "All songs are already in Liked Songs",
                        ),
                      ),
                    );
                  }
                },
              ),

              // 5. Add to queue
              _buildActionTile(
                icon: Icons.queue_music,
                title: "Add to queue",
                onTap: () {
                  final parentCtx = _resolveParentContext(context);
                  final container = ProviderScope.containerOf(parentCtx);
                  Navigator.pop(context);
                  if (widget.tracks.isEmpty) {
                    ScaffoldMessenger.maybeOf(parentCtx)?.showSnackBar(
                      const SnackBar(content: Text("No songs to add to queue")),
                    );
                    return;
                  }
                  for (final t in widget.tracks) {
                    container.read(playbackQueueProvider.notifier).addToQueue(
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
                  ScaffoldMessenger.maybeOf(parentCtx)?.showSnackBar(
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
                    final parentCtx = _resolveParentContext(context);
                    final container = ProviderScope.containerOf(parentCtx);
                    Navigator.pop(context);
                    _showRenameDialog(parentCtx, container);
                  },
                ),

              // 7. Make collaborative / Invite friends
              _buildActionTile(
                icon: Icons.group_add_outlined,
                title: "Invite collaborators",
                onTap: () {
                  final parentCtx = _resolveParentContext(context);
                  Navigator.pop(context);
                  _shareCollabLink(parentCtx);
                },
              ),

              // 8. Go to playlist radio
              _buildActionTile(
                icon: Icons.radio,
                title: "Go to playlist radio",
                onTap: () {
                  final parentCtx = _resolveParentContext(context);
                  final container = ProviderScope.containerOf(parentCtx);
                  Navigator.pop(context);
                  final sub = SubscriptionService.instance.currentSubscription;
                  if (sub == null || !sub.isActive) {
                    SubscriptionPaywallModal.show(parentCtx);
                    return;
                  }
                  if (widget.tracks.isEmpty) {
                    ScaffoldMessenger.maybeOf(parentCtx)?.showSnackBar(
                      const SnackBar(content: Text("Add at least one song to start playlist radio")),
                    );
                    return;
                  }
                  final first = widget.tracks.first;
                  container.read(playbackQueueProvider.notifier).playSingleWithAutoplay(
                    TrackMetadata(
                      title: first.title,
                      artist: first.artist,
                      album: first.album.isNotEmpty ? first.album : _currentTitle,
                      artworkUrl: first.artworkUrl,
                      directStreamUrl: first.fullStreamUrl,
                      previewUrl: first.previewUrl,
                      duration: first.duration,
                    ),
                    sourceTitle: "$_currentTitle Radio",
                  );
                  ScaffoldMessenger.maybeOf(parentCtx)?.showSnackBar(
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
                    final parentCtx = _resolveParentContext(context);
                    final container = ProviderScope.containerOf(parentCtx);
                    Navigator.pop(context);
                    _confirmDeletePlaylist(parentCtx, container);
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

  BuildContext _resolveParentContext(BuildContext sheetContext) {
    final host = widget.hostContext;
    if (host != null && host.mounted) return host;
    return Navigator.of(sheetContext, rootNavigator: true).context;
  }

  void _sharePlaylist(BuildContext parentCtx) {
    if (!parentCtx.mounted) return;
    final link = "https://kairo.app/playlist?title=${Uri.encodeComponent(_currentTitle)}";
    final msg = Uri.encodeComponent("Listen to '$_currentTitle' on Kairo Music:\n$link");
    final whatsappUrl = Uri.parse("https://wa.me/?text=$msg");

    showModalBottomSheet(
      context: parentCtx,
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
                  HapticFeedback.lightImpact();
                  Clipboard.setData(ClipboardData(text: link));
                  Navigator.pop(ctx);
                  ScaffoldMessenger.maybeOf(parentCtx)?.showSnackBar(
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

  void _shareCollabLink(BuildContext parentCtx) {
    HapticFeedback.lightImpact();
    final link = "https://kairo.app/collab?playlist=${Uri.encodeComponent(_currentTitle)}";
    Clipboard.setData(ClipboardData(text: link));
    ScaffoldMessenger.maybeOf(parentCtx)?.showSnackBar(
      SnackBar(
        content: Text("Collaborator invite link copied: $link"),
        backgroundColor: AppTheme.surfaceCard,
      ),
    );
  }

  void _showRenameDialog(BuildContext parentCtx, ProviderContainer container) {
    if (!parentCtx.mounted) return;
    final controller = TextEditingController(text: _currentTitle);
    showDialog<void>(
      context: parentCtx,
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
            onPressed: () async {
              final oldTitle = _currentTitle;
              final newName = controller.text.trim();
              Navigator.pop(ctx);
              if (newName.isNotEmpty && newName != oldTitle) {
                container.read(userPlaylistsProvider.notifier).renamePlaylist(oldTitle, newName);
                await container.read(downloadedPlaylistsProvider.notifier).rename(oldTitle, newName);
                _currentTitle = newName;
                widget.onPlaylistRenamed?.call(newName);
                if (parentCtx.mounted) {
                  ScaffoldMessenger.maybeOf(parentCtx)?.showSnackBar(
                    SnackBar(content: Text('Renamed playlist to "$newName"')),
                  );
                }
              }
            },
            child: const Text("Save", style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    ).whenComplete(controller.dispose);
  }

  void _confirmDeletePlaylist(BuildContext parentCtx, ProviderContainer container) {
    if (!parentCtx.mounted) return;
    showDialog<void>(
      context: parentCtx,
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
            onPressed: () async {
              final rootCtx = Navigator.of(parentCtx, rootNavigator: true).context;
              Navigator.pop(ctx);
              container.read(userPlaylistsProvider.notifier).deletePlaylist(_currentTitle);
              await container.read(downloadedPlaylistsProvider.notifier).setDownloaded(_currentTitle, false);
              if (rootCtx.mounted) {
                ScaffoldMessenger.maybeOf(rootCtx)?.showSnackBar(
                  SnackBar(content: Text('Removed "$_currentTitle" from Your Library')),
                );
              }
              if (widget.onPlaylistDeleted != null) {
                widget.onPlaylistDeleted!.call();
              } else if (parentCtx.mounted && Navigator.of(parentCtx).canPop()) {
                Navigator.of(parentCtx).pop();
              }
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
  void _showAddTracksSheet(BuildContext parentCtx, ProviderContainer container) {
    if (!parentCtx.mounted) return;
    final searchCtrl = TextEditingController();
    Timer? debounce;
    int reqId = 0;
    List<SearchTrack> searchResults = [];
    final Set<String> addedKeys = {};
    bool isSearching = false;
    bool hadNetworkErr = false;

    String keyOf(SearchTrack t) => '${t.title.trim().toLowerCase()}|${t.artist.trim().toLowerCase()}';

    showModalBottomSheet<void>(
      context: parentCtx,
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
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: searchCtrl,
                  autofocus: true,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  decoration: InputDecoration(
                    hintText: "Search songs or artists...",
                    hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                    prefixIcon: const Icon(Icons.search, color: Color(0xFF1ED760)),
                    filled: true,
                    fillColor: const Color(0xFF242424),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  ),
                  onChanged: (val) {
                    debounce?.cancel();
                    final trimmed = val.trim();
                    if (trimmed.isEmpty) {
                      reqId++;
                      setModalState(() {
                        searchResults = [];
                        isSearching = false;
                        hadNetworkErr = false;
                      });
                      return;
                    }
                    setModalState(() {
                      isSearching = true;
                      hadNetworkErr = false;
                    });
                    final myReq = ++reqId;
                    debounce = Timer(const Duration(milliseconds: 350), () async {
                      try {
                        final res = await SearchEngineService().search(trimmed);
                        if (ctx.mounted && myReq == reqId) {
                          setModalState(() {
                            searchResults = res.tracks;
                            hadNetworkErr = res.hadNetworkError && res.tracks.isEmpty;
                            isSearching = false;
                          });
                        }
                      } catch (_) {
                        if (ctx.mounted && myReq == reqId) {
                          setModalState(() {
                            isSearching = false;
                            hadNetworkErr = true;
                          });
                        }
                      }
                    });
                  },
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: isSearching
                      ? const KairoTrackSkeletonList(itemCount: 6)
                      : searchResults.isEmpty
                          ? Center(
                              child: Text(
                                hadNetworkErr
                                    ? "You're offline. Check connection to search songs."
                                    : (searchCtrl.text.trim().isEmpty
                                        ? "Type above to search for tracks to add"
                                        : "No tracks found"),
                                style: const TextStyle(color: Colors.white54, fontSize: 13),
                                textAlign: TextAlign.center,
                              ),
                            )
                          : ListView.builder(
                              physics: const BouncingScrollPhysics(),
                              itemCount: searchResults.length,
                              itemBuilder: (ctx, idx) {
                                final track = searchResults[idx];
                                final trackKey = keyOf(track);
                                final isAdded = addedKeys.contains(trackKey) ||
                                    UserSessionService.instance.isTrackInPlaylist(
                                      _currentTitle,
                                      track.title,
                                      trackArtist: track.artist,
                                    );
                                return ListTile(
                                  contentPadding: const EdgeInsets.symmetric(vertical: 4),
                                  leading: KairoArtworkImage(
                                    networkUrl: track.artworkUrl,
                                    width: 44,
                                    height: 44,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  title: Text(track.title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14), maxLines: 1, overflow: TextOverflow.ellipsis),
                                  subtitle: Text(track.artist, style: const TextStyle(color: Colors.white54, fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
                                  trailing: IconButton(
                                    constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                                    icon: Icon(
                                      isAdded ? Icons.check_circle : Icons.add_circle_outline,
                                      color: isAdded ? const Color(0xFF1ED760) : Colors.white70,
                                      size: 24,
                                    ),
                                    onPressed: () async {
                                      HapticFeedback.selectionClick();
                                      if (isAdded) return;
                                      await UserSessionService.instance.toggleTrackInPlaylist(
                                        playlistTitle: _currentTitle,
                                        trackTitle: track.title,
                                        trackArtist: track.artist,
                                        trackArtworkUrl: track.artworkUrl,
                                        fullStreamUrl: track.fullStreamUrl,
                                        previewUrl: track.previewUrl,
                                        durationSeconds: track.duration.inSeconds,
                                      );
                                      addedKeys.add(trackKey);
                                      container.invalidate(currentUserProvider);
                                      widget.onTrackAdded?.call(track);
                                      if (ctx.mounted) setModalState(() {});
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
    ).whenComplete(() {
      debounce?.cancel();
      searchCtrl.dispose();
    });
  }
}
