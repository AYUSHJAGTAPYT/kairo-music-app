import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers.dart';
import '../providers/user_session_provider.dart';
import '../services/audio_player_service.dart';
import '../services/subscription_service.dart';
import '../services/user_session_service.dart';
import '../screens/playlist_screen.dart';
import 'song_share_modal.dart';
import 'add_to_playlist_modal.dart';
import 'sleep_timer_modal.dart';
import 'audio_fx_modal.dart';
import 'kairo_ui.dart';
import 'subscription_paywall_modal.dart';
import '../services/palette_service.dart';
import '../services/download_manager_service.dart';

/// 1:1 Replica of Track.png (Spotify Track Options Modal)
class TrackControlModal extends ConsumerStatefulWidget {
  final TrackMetadata track;
  final BuildContext? hostContext;

  const TrackControlModal({
    super.key,
    required this.track,
    this.hostContext,
  });

  static const String _hiddenPrefsKey = 'kairo_hidden_tracks_v1';

  static String _hiddenKey(String title, String artist) =>
      '${title.trim().toLowerCase()}|${artist.trim().toLowerCase()}';

  static Future<bool> isTrackHidden(String title, String artist) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_hiddenPrefsKey) ?? const <String>[];
    return list.contains(_hiddenKey(title, artist));
  }

  static Future<void> show(BuildContext context, TrackMetadata track) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => TrackControlModal(track: track, hostContext: context),
    );
  }

  @override
  ConsumerState<TrackControlModal> createState() => _TrackControlModalState();
}

class _TrackControlModalState extends ConsumerState<TrackControlModal> {
  bool _isHidden = false;

  @override
  void initState() {
    super.initState();
    _loadHiddenState();
  }

  Future<void> _loadHiddenState() async {
    final hidden = await TrackControlModal.isTrackHidden(widget.track.title, widget.track.artist);
    if (mounted) {
      setState(() => _isHidden = hidden);
    }
  }

  Future<bool> _toggleHidden() async {
    final prefs = await SharedPreferences.getInstance();
    final list = List<String>.from(prefs.getStringList(TrackControlModal._hiddenPrefsKey) ?? const <String>[]);
    final key = TrackControlModal._hiddenKey(widget.track.title, widget.track.artist);
    final bool nowHidden;
    if (list.contains(key)) {
      list.remove(key);
      nowHidden = false;
    } else {
      list.add(key);
      nowHidden = true;
    }
    await prefs.setStringList(TrackControlModal._hiddenPrefsKey, list);
    return nowHidden;
  }

  BuildContext _resolveParentContext(BuildContext sheetContext) {
    final host = widget.hostContext;
    if (host != null && host.mounted) return host;
    return Navigator.of(sheetContext, rootNavigator: true).context;
  }

  @override
  Widget build(BuildContext context) {
    final track = widget.track;
    ref.watch(currentUserProvider);
    final isTrackLiked = UserSessionService.instance.isTrackLiked(track.title, artist: track.artist);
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
            KairoArtworkImage(
              networkUrl: track.artworkUrl,
              assetPath: imageAsset,
              width: 140,
              height: 140,
              borderRadius: BorderRadius.circular(8),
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
                      HapticFeedback.selectionClick();
                      final parentCtx = _resolveParentContext(context);
                      final container = ProviderScope.containerOf(parentCtx);
                      final wasLiked = isTrackLiked;
                      await container.read(isLikedProvider.notifier).toggleTrack(
                        title: track.title,
                        artist: track.artist,
                        album: track.album,
                        artworkUrl: track.artworkUrl,
                        durationSeconds: track.duration?.inSeconds,
                        fullStreamUrl: track.directStreamUrl,
                        previewUrl: track.previewUrl,
                      );
                      if (context.mounted) Navigator.pop(context);
                      if (parentCtx.mounted) {
                        ScaffoldMessenger.maybeOf(parentCtx)?.showSnackBar(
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
                          final parentCtx = _resolveParentContext(context);
                          Navigator.pop(context);
                          if (isDownloaded) {
                            DownloadManagerService.instance.deleteDownload(track.title, track.artist);
                            ScaffoldMessenger.maybeOf(parentCtx)?.showSnackBar(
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
                            ScaffoldMessenger.maybeOf(parentCtx)?.showSnackBar(
                              SnackBar(content: Text("Downloading '${track.title}' for offline listening")),
                            );
                          }
                        },
                      );
                    },
                  ),

                  // 3. Hide song
                  _buildActionTile(
                    icon: _isHidden ? Icons.visibility_outlined : Icons.remove_circle_outline,
                    iconColor: _isHidden ? const Color(0xFF1ED760) : Colors.white,
                    title: _isHidden ? "Hidden (Tap to unhide)" : "Hide song",
                    onTap: () async {
                      final parentCtx = _resolveParentContext(context);
                      final nowHidden = await _toggleHidden();
                      if (context.mounted) Navigator.pop(context);
                      if (parentCtx.mounted) {
                        ScaffoldMessenger.maybeOf(parentCtx)?.showSnackBar(
                          SnackBar(
                            content: Text(
                              nowHidden
                                  ? "Hidden '${track.title}'"
                                  : "Unhidden '${track.title}'",
                            ),
                          ),
                        );
                      }
                    },
                  ),

                  // 4. Add to playlist
                  _buildActionTile(
                    icon: Icons.playlist_add,
                    title: "Add to playlist",
                    onTap: () {
                      final parentCtx = _resolveParentContext(context);
                      Navigator.pop(context);
                      if (parentCtx.mounted) {
                        AddToPlaylistModal.show(parentCtx, track: track);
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
                      container.read(playbackQueueProvider.notifier).addToQueue(track);
                      Navigator.pop(context);
                      ScaffoldMessenger.maybeOf(parentCtx)?.showSnackBar(
                        SnackBar(content: Text("Added '${track.title}' to queue")),
                      );
                    },
                  ),

                  // 6. Share
                  _buildActionTile(
                    icon: Icons.share_outlined,
                    title: "Share",
                    onTap: () {
                      final parentCtx = _resolveParentContext(context);
                      Navigator.pop(context);
                      if (parentCtx.mounted) {
                        SongShareModal.show(parentCtx, track);
                      }
                    },
                  ),

                  // 7. Go to radio
                  _buildActionTile(
                    icon: Icons.sensors,
                    title: "Go to radio",
                    onTap: () {
                      final parentCtx = _resolveParentContext(context);
                      final container = ProviderScope.containerOf(parentCtx);
                      Navigator.pop(context);
                      final sub = SubscriptionService.instance.currentSubscription;
                      if (sub == null || !sub.isActive) {
                        if (parentCtx.mounted) SubscriptionPaywallModal.show(parentCtx);
                        return;
                      }
                      container.read(playbackQueueProvider.notifier).playSingleWithAutoplay(
                        track,
                        sourceTitle: "${track.title} Radio",
                      );
                      ScaffoldMessenger.maybeOf(parentCtx)?.showSnackBar(
                        SnackBar(content: Text("Playing Radio based on '${track.title}'")),
                      );
                    },
                  ),

                  // 8. View album
                  _buildActionTile(
                    icon: Icons.album_outlined,
                    title: "View album",
                    onTap: () {
                      final parentCtx = _resolveParentContext(context);
                      Navigator.pop(context);
                      if (!parentCtx.mounted) return;
                      Navigator.push(
                        parentCtx,
                        MaterialPageRoute(
                          builder: (_) => PlaylistScreen(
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

                  // 9. View artist
                  _buildActionTile(
                    icon: Icons.person_outline,
                    title: "View artist",
                    onTap: () {
                      final parentCtx = _resolveParentContext(context);
                      Navigator.pop(context);
                      if (!parentCtx.mounted) return;
                      final primaryArtist = track.artist.split(',').first.trim();
                      Navigator.push(
                        parentCtx,
                        MaterialPageRoute(
                          builder: (_) => PlaylistScreen(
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

                  // 10. Song credits
                  _buildActionTile(
                    icon: Icons.groups_outlined,
                    title: "Song credits",
                    onTap: () {
                      final parentCtx = _resolveParentContext(context);
                      Navigator.pop(context);
                      if (parentCtx.mounted) _showCreditsDialog(parentCtx);
                    },
                  ),

                  // 11. Sound Studio & Equalizer
                  _buildActionTile(
                    icon: Icons.tune,
                    title: "Sound Studio & Equalizer",
                    onTap: () {
                      final parentCtx = _resolveParentContext(context);
                      Navigator.pop(context);
                      if (parentCtx.mounted) AudioFxModal.show(parentCtx);
                    },
                  ),

                  // 12. Sleep timer
                  _buildActionTile(
                    icon: Icons.nightlight_outlined,
                    title: "Sleep timer",
                    onTap: () {
                      final parentCtx = _resolveParentContext(context);
                      Navigator.pop(context);
                      if (parentCtx.mounted) SleepTimerModal.show(parentCtx);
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

  void _showCreditsDialog(BuildContext parentCtx) {
    final track = widget.track;
    final isOfflineSaved = DownloadManagerService.instance.isTrackDownloaded(track.title, track.artist);
    showDialog(
      context: parentCtx,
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
            if (track.album.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Text("Album", style: TextStyle(color: Colors.white54, fontSize: 12)),
              const SizedBox(height: 2),
              Text(track.album, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
            ],
            const SizedBox(height: 14),
            const Text("Playback Source", style: TextStyle(color: Colors.white54, fontSize: 12)),
            const SizedBox(height: 2),
            Text(
              isOfflineSaved ? "Downloaded Offline Audio" : "High-Quality Adaptive Stream",
              style: const TextStyle(color: Color(0xFF1ED760), fontWeight: FontWeight.bold, fontSize: 13),
            ),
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
}
