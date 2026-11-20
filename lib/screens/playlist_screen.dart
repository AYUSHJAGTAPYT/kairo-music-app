import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../theme.dart';
import '../providers.dart';
import '../providers/user_session_provider.dart';
import '../services/audio_player_service.dart';
import '../services/search_service.dart';
import '../widgets/mini_player.dart';
import '../widgets/track_control_modal.dart';
import '../widgets/playlist_control_modal.dart';
import 'now_playing_screen.dart';
import '../services/subscription_service.dart';
import '../widgets/subscription_paywall_modal.dart';
import '../services/download_manager_service.dart';
import '../widgets/track_download_indicator.dart';
import '../widgets/download_queue_modal.dart';

/// 1:1 Replica of Album View.png and Playlist Search.png
class PlaylistScreen extends ConsumerStatefulWidget {
  final String title;
  final String subtitle;
  final String coverImage;
  final String? coverUrl;
  final Color headerColor;
  final bool isAlbum;
  final bool isArtist;
  final String? artistName;
  final List<SearchTrack>? initialTracks;

  const PlaylistScreen({
    super.key,
    this.title = "Liked Songs",
    this.subtitle = "Kairo • 10 songs",
    this.coverImage = "assets/liked-tracks.jpg",
    this.coverUrl,
    this.headerColor = const Color(0xFF450AF5),
    this.isAlbum = false,
    this.isArtist = false,
    this.artistName,
    this.initialTracks,
  });

  @override
  ConsumerState<PlaylistScreen> createState() => _PlaylistScreenState();
}

class _PlaylistScreenState extends ConsumerState<PlaylistScreen> {
  final TextEditingController _findController = TextEditingController();
  List<SearchTrack> _tracks = [];
  bool _isLoading = true;
  String _filterQuery = '';
  late String _playlistTitle;

  @override
  void initState() {
    super.initState();
    _playlistTitle = widget.title;
    _loadTracks();
  }

  @override
  void dispose() {
    _findController.dispose();
    super.dispose();
  }

  Future<void> _loadTracks() async {
    if (widget.title.toLowerCase().contains("liked")) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
      return;
    }

    if (widget.initialTracks != null) {
      if (mounted) {
        setState(() {
          _tracks = List<SearchTrack>.from(widget.initialTracks!);
          _isLoading = false;
        });
      }
      return;
    }

    // Check if this matches a user-created playlist in active user session (strictly non-artist and non-album)
    if (!widget.isArtist && !widget.isAlbum) {
      final user = ref.read(currentUserProvider).value;
      final matchingUserPlaylist = user?.playlists.firstWhere(
        (p) =>
            (p['type'] == 'playlist' || p['type'] == 'collaborative' || p['type'] == 'blend') &&
            (p['title'] as String? ?? '').trim().toLowerCase() == widget.title.trim().toLowerCase(),
        orElse: () => <String, dynamic>{},
      );
      if (matchingUserPlaylist != null && matchingUserPlaylist.isNotEmpty) {
        final rawTracks = matchingUserPlaylist['tracks'] as List? ?? [];
        final userTracks = <SearchTrack>[];
        for (final t in rawTracks) {
          if (t is Map) {
            userTracks.add(SearchTrack(
              id: t['id']?.toString() ?? t['title']?.toString() ?? '',
              title: t['title']?.toString() ?? '',
              artist: t['artist']?.toString() ?? '',
              album: t['album']?.toString() ?? widget.title,
              artworkUrl: t['artworkUrl']?.toString() ?? '',
              duration: Duration(seconds: t['durationSeconds'] as int? ?? 180),
              fullStreamUrl: t['fullStreamUrl']?.toString(),
              previewUrl: t['previewUrl']?.toString(),
              addedBy: t['addedBy']?.toString(),
            ));
          }
        }
        if (mounted) {
          setState(() {
            _tracks = userTracks;
            _isLoading = false;
          });
        }
        return;
      }
    }

    setState(() => _isLoading = true);

    try {
      final searchService = SearchEngineService();
      List<SearchTrack> fetched = [];

      if (widget.isAlbum) {
        fetched = await searchService.fetchAlbumTracks(widget.title);
      } else if (widget.isArtist) {
        fetched = await searchService.fetchArtistTopTracks(widget.artistName ?? widget.title);
      } else {
        // Query search service for public playlists only
        final res = await searchService.search(widget.title);
        fetched = res.tracks;
      }

      if (mounted) {
        setState(() {
          _tracks = fetched;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _playTrack(SearchTrack track, {int? index, List<SearchTrack>? allTracks}) {
    final sub = SubscriptionService.instance.currentSubscription;
    if (sub == null || !sub.isActive) {
      SubscriptionPaywallModal.show(context);
      return;
    }

    final list = allTracks ?? (widget.title.toLowerCase().contains("liked")
        ? (ref.read(currentUserProvider).value?.likedTracks ?? []).map((m) => SearchTrack(
            id: m['id'] as String? ?? (m['title'] as String? ?? ''),
            title: m['title'] as String? ?? 'Unknown',
            artist: m['artist'] as String? ?? 'Unknown',
            album: m['album'] as String? ?? 'Liked Songs',
            artworkUrl: m['artworkUrl'] as String? ?? '',
            duration: Duration(seconds: m['durationSeconds'] as int? ?? 180),
            fullStreamUrl: m['fullStreamUrl'] as String?,
            previewUrl: m['previewUrl'] as String?,
          )).toList()
        : _tracks);

    if (list.isNotEmpty) {
      final queue = list.map((t) => TrackMetadata(
        title: t.title,
        artist: t.artist,
        album: t.album.isNotEmpty ? t.album : widget.title,
        artworkUrl: t.artworkUrl,
        assetArtwork: widget.coverImage,
        previewUrl: t.previewUrl,
        directStreamUrl: t.fullStreamUrl,
        duration: t.duration,
      )).toList();

      final targetIdx = index ?? list.indexWhere((t) => t.title.trim().toLowerCase() == track.title.trim().toLowerCase());
      final validIdx = (targetIdx >= 0 && targetIdx < queue.length) ? targetIdx : 0;

      ref.read(playbackQueueProvider.notifier).setQueue(queue, startIndex: validIdx, sourceTitle: widget.title);
    } else {
      final meta = TrackMetadata(
        title: track.title,
        artist: track.artist,
        album: widget.title,
        artworkUrl: track.artworkUrl,
        assetArtwork: widget.coverImage,
        previewUrl: track.previewUrl,
        directStreamUrl: track.fullStreamUrl,
        duration: track.duration,
      );
      ref.read(playbackQueueProvider.notifier).playSingleWithAutoplay(meta, sourceTitle: widget.title);
    }

    NowPlayingScreen.open(context);
  }

  @override
  Widget build(BuildContext context) {
    final isPlaying = ref.watch(isPlayingProvider);
    final currentTrack = ref.watch(currentTrackProvider);
    final userAsync = ref.watch(currentUserProvider);
    final user = userAsync.value;
    final rawName = user?.name ?? 'You';
    final cleanName = rawName.toLowerCase().contains('spotify') ? 'You' : rawName;
    final initial = (user?.avatarInitial != null && user!.avatarInitial != 'S')
        ? user.avatarInitial
        : (cleanName.isNotEmpty && cleanName[0].toUpperCase() != 'S' ? cleanName[0].toUpperCase() : 'K');
    final avatarColor = Color(user?.avatarColorValue ?? 0xFFA855F7);
    final isDownloaded = ref.watch(downloadedPlaylistsProvider).contains(widget.title);

    final bool isLikedCollection = widget.title.toLowerCase().contains("liked");
    final List<SearchTrack> displayTracks;

    if (isLikedCollection) {
      final likedList = user?.likedTracks ?? [];
      displayTracks = likedList.map((m) {
        return SearchTrack(
          id: m['id'] as String? ?? (m['title'] as String? ?? ''),
          title: m['title'] as String? ?? 'Unknown',
          artist: m['artist'] as String? ?? 'Unknown',
          album: m['album'] as String? ?? 'Liked Songs',
          artworkUrl: m['artworkUrl'] as String? ?? '',
          duration: Duration(seconds: m['durationSeconds'] as int? ?? 180),
          fullStreamUrl: m['fullStreamUrl'] as String?,
          previewUrl: m['previewUrl'] as String?,
        );
      }).toList();
    } else {
      final userCustom = (user?.playlists ?? []).firstWhere(
        (p) => (p['title'] as String? ?? '').trim().toLowerCase() == widget.title.trim().toLowerCase(),
        orElse: () => <String, dynamic>{},
      );
      if (userCustom.isNotEmpty && userCustom['tracks'] is List && (userCustom['tracks'] as List).isNotEmpty) {
        final list = userCustom['tracks'] as List<dynamic>;
        displayTracks = list.map((m) {
          final map = Map<String, dynamic>.from(m as Map);
          return SearchTrack(
            id: map['id'] as String? ?? (map['title'] as String? ?? ''),
            title: map['title'] as String? ?? 'Unknown',
            artist: map['artist'] as String? ?? 'Unknown',
            album: map['album'] as String? ?? widget.title,
            artworkUrl: map['artworkUrl'] as String? ?? '',
            duration: Duration(seconds: map['durationSeconds'] as int? ?? 180),
            fullStreamUrl: map['fullStreamUrl'] as String?,
            previewUrl: map['previewUrl'] as String?,
          );
        }).toList();
      } else {
        displayTracks = _tracks;
      }
    }

    final filteredTracks = _filterQuery.isEmpty
        ? displayTracks
        : displayTracks.where((t) {
            final q = _filterQuery.toLowerCase();
            return t.title.toLowerCase().contains(q) || t.artist.toLowerCase().contains(q);
          }).toList();

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Stack(
        children: [
          CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              // Header matching Album View.png or Playlist Search.png
              SliverAppBar(
                expandedHeight: widget.isAlbum ? 340 : 280,
                pinned: true,
                elevation: 0,
                backgroundColor: widget.headerColor,
                leading: IconButton(
                  icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white, size: 22),
                  onPressed: () => Navigator.pop(context),
                ),
                actions: [
                  IconButton(
                    icon: const Icon(Icons.more_vert, color: Colors.white, size: 22),
                    tooltip: "Playlist options",
                    onPressed: () {
                      PlaylistControlModal.show(
                        context,
                        title: _playlistTitle,
                        subtitle: widget.subtitle,
                        coverImage: widget.coverImage,
                        coverUrl: widget.coverUrl,
                        headerColor: widget.headerColor,
                        tracks: displayTracks,
                        onPlaylistDeleted: () => Navigator.pop(context),
                        onPlaylistRenamed: (newName) => setState(() => _playlistTitle = newName),
                        onTrackAdded: (newTrack) => setState(() => _tracks.add(newTrack)),
                      );
                    },
                  ),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  background: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          widget.headerColor,
                          widget.headerColor.withValues(alpha: 0.6),
                          AppTheme.background,
                        ],
                        stops: const [0.0, 0.7, 1.0],
                      ),
                    ),
                    child: SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20.0),
                        child: widget.isAlbum
                            ? _buildAlbumHeader()
                            : _buildPlaylistHeader(
                                initial,
                                avatarColor,
                                isLikedCollection
                                    ? "$cleanName • ${displayTracks.length} ${displayTracks.length == 1 ? 'song' : 'songs'}"
                                    : widget.subtitle.replaceAll(RegExp(r'Spotify\s*User', caseSensitive: false), 'Kairo User').replaceAll(RegExp(r'Spotify', caseSensitive: false), 'Kairo'),
                              ),
                      ),
                    ),
                  ),
                ),
              ),

              // "Find in playlist" + "Sort" Bar matching Playlist Search.png
              if (!widget.isAlbum)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Container(
                            height: 38,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Row(
                              children: [
                                const Icon(Icons.search, color: Colors.white70, size: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextField(
                                    controller: _findController,
                                    style: const TextStyle(color: Colors.white, fontSize: 13),
                                    decoration: const InputDecoration(
                                      hintText: "Find in playlist",
                                      hintStyle: TextStyle(color: Colors.white54, fontSize: 13),
                                      border: InputBorder.none,
                                      isDense: true,
                                      contentPadding: EdgeInsets.zero,
                                    ),
                                    onChanged: (val) {
                                      setState(() => _filterQuery = val.trim());
                                    },
                                  ),
                                ),
                                if (_filterQuery.isNotEmpty)
                                  GestureDetector(
                                    onTap: () {
                                      _findController.clear();
                                      setState(() => _filterQuery = '');
                                    },
                                    child: const Icon(Icons.close, color: Colors.white54, size: 18),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          height: 38,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Center(
                            child: Text(
                              "Sort",
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // Action Bar matching Album View.png & Playlist Search.png
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Builder(
                    builder: (context) {
                      final isLiked = ref.watch(isLikedProvider);

                      return Row(
                        children: [
                          IconButton(
                            icon: Icon(
                              isLiked ? Icons.favorite : Icons.favorite_border,
                              color: isLiked ? const Color(0xFF1ED760) : Colors.white70,
                              size: 26,
                            ),
                            onPressed: () {
                              ref.read(isLikedProvider.notifier).toggle();
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(isLiked ? 'Removed from your library' : 'Saved to your library'),
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            },
                          ),
                          StreamBuilder<DownloadManagerState>(
                            stream: DownloadManagerService.instance.stateStream,
                            initialData: DownloadManagerService.instance.currentState,
                            builder: (context, snapshot) {
                              final dmState = snapshot.data ?? DownloadManagerService.instance.currentState;
                              final isAnyTrackDownloading = displayTracks.any(
                                (t) => dmState.activeDownloads.containsKey(DownloadManagerService.generateTrackId(t.title, t.artist)),
                              );

                              if (isAnyTrackDownloading) {
                                return IconButton(
                                  tooltip: 'Downloading playlist...',
                                  icon: SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      value: dmState.overallProgress > 0.05 ? dmState.overallProgress : null,
                                      strokeWidth: 2.4,
                                      valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF1ED760)),
                                      backgroundColor: Colors.white12,
                                    ),
                                  ),
                                  onPressed: () => DownloadQueueModal.show(context),
                                );
                              }

                              return IconButton(
                                icon: Icon(
                                  isDownloaded ? Icons.arrow_circle_down : Icons.arrow_circle_down_outlined,
                                  color: isDownloaded ? const Color(0xFF1ED760) : Colors.white70,
                                  size: 26,
                                ),
                                onPressed: () {
                                  ref.read(downloadedPlaylistsProvider.notifier).toggleDownload(widget.title);
                                  if (!isDownloaded) {
                                    final trackPayload = displayTracks.map((t) => {
                                      'title': t.title,
                                      'artist': t.artist,
                                      'album': t.album.isNotEmpty ? t.album : widget.title,
                                      'artworkUrl': t.artworkUrl,
                                      'durationSeconds': t.duration.inSeconds,
                                      'fullStreamUrl': t.fullStreamUrl,
                                    }).toList();

                                    DownloadManagerService.instance.downloadPlaylist(
                                      playlistTitle: widget.title,
                                      tracks: trackPayload,
                                    );

                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('Downloading ${displayTracks.length} songs for offline listening'),
                                        duration: const Duration(seconds: 2),
                                      ),
                                    );
                                  } else {
                                    for (final t in displayTracks) {
                                      DownloadManagerService.instance.deleteDownload(t.title, t.artist);
                                    }
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Removed playlist from downloads'),
                                        duration: Duration(seconds: 2),
                                      ),
                                    );
                                  }
                                },
                              );
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.more_horiz, color: Colors.white70, size: 26),
                            onPressed: () {
                              PlaylistControlModal.show(
                                context,
                                title: _playlistTitle,
                                subtitle: widget.subtitle,
                                coverImage: widget.coverImage,
                                coverUrl: widget.coverUrl,
                                headerColor: widget.headerColor,
                                tracks: displayTracks,
                                onPlaylistDeleted: () => Navigator.pop(context),
                                onPlaylistRenamed: (newName) => setState(() => _playlistTitle = newName),
                                onTrackAdded: (newTrack) => setState(() => _tracks.add(newTrack)),
                              );
                            },
                          ),
                          const Spacer(),
                          IconButton(
                            icon: Icon(
                              Icons.shuffle,
                              color: ref.watch(isShuffleProvider) ? const Color(0xFF1ED760) : Colors.white70,
                              size: 26,
                            ),
                            onPressed: () => ref.read(isShuffleProvider.notifier).toggle(),
                          ),
                          const SizedBox(width: 8),
                          // Big Green Circular Play/Pause Button (56dp)
                          GestureDetector(
                            onTap: () {
                              if (filteredTracks.isNotEmpty) {
                                if (isPlaying) {
                                  ref.read(audioPlayerServiceProvider).pause();
                                } else {
                                  _playTrack(filteredTracks.first, index: 0, allTracks: filteredTracks);
                                }
                              }
                            },
                            child: Container(
                              width: 56,
                              height: 56,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: Color(0xFF1ED760),
                              ),
                              child: Center(
                                child: Icon(
                                  isPlaying ? Icons.pause : Icons.play_arrow,
                                  color: Colors.black,
                                  size: 34,
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),

              // Song List or Loading
              if (_isLoading)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 48.0),
                    child: Center(child: CircularProgressIndicator(color: Color(0xFF1ED760))),
                  ),
                )
              else if (filteredTracks.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 48.0, horizontal: 24.0),
                    child: Column(
                      children: [
                        const Icon(Icons.music_note_rounded, color: Colors.white24, size: 56),
                        const SizedBox(height: 16),
                        const Text(
                          "This playlist is empty",
                          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          "Add songs to your playlist using search or browse.",
                          style: TextStyle(color: Colors.white54, fontSize: 13),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 20),
                        ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                          },
                          icon: const Icon(Icons.search, size: 18),
                          label: const Text("FIND SONGS TO ADD"),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: Colors.black,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final track = filteredTracks[index];
                      final bool isCurrent = currentTrack != null && currentTrack.title.trim().toLowerCase() == track.title.trim().toLowerCase();

                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(4.0),
                          child: (track.artworkUrl.isNotEmpty)
                              ? Image.network(
                                  track.artworkUrl,
                                  width: 48,
                                  height: 48,
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) => (widget.coverImage.isNotEmpty)
                                      ? Image.asset(
                                          widget.coverImage,
                                          width: 48,
                                          height: 48,
                                          fit: BoxFit.cover,
                                          errorBuilder: (context, error, stackTrace) => Container(
                                            width: 48,
                                            height: 48,
                                            color: const Color(0xFF282828),
                                            child: const Icon(Icons.music_note, color: Colors.white38, size: 24),
                                          ),
                                        )
                                      : Container(
                                          width: 48,
                                          height: 48,
                                          color: const Color(0xFF282828),
                                          child: const Icon(Icons.music_note, color: Colors.white38, size: 24),
                                        ),
                                )
                              : (widget.coverImage.isNotEmpty)
                                  ? Image.asset(
                                      widget.coverImage,
                                      width: 48,
                                      height: 48,
                                      fit: BoxFit.cover,
                                      errorBuilder: (context, error, stackTrace) => Container(
                                        width: 48,
                                        height: 48,
                                        color: const Color(0xFF282828),
                                        child: const Icon(Icons.music_note, color: Colors.white38, size: 24),
                                      ),
                                    )
                                  : Container(
                                      width: 48,
                                      height: 48,
                                      color: const Color(0xFF282828),
                                      child: const Icon(Icons.music_note, color: Colors.white38, size: 24),
                                    ),
                        ),
                        title: Row(
                          children: [
                            if (isCurrent) ...[
                              const Icon(Icons.graphic_eq, color: Color(0xFF1ED760), size: 16),
                              const SizedBox(width: 6),
                            ],
                            Expanded(
                              child: Text(
                                track.title,
                                style: TextStyle(
                                  color: isCurrent ? const Color(0xFF1ED760) : Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                  fontFamily: 'Montserrat',
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        subtitle: Row(
                          children: [
                            TrackDownloadIndicator(title: track.title, artist: track.artist, size: 14),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                track.artist,
                                style: const TextStyle(color: Colors.white60, fontSize: 13),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (track.addedBy != null && track.addedBy!.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.person_rounded, size: 10, color: Color(0xFF1ED760)),
                                    const SizedBox(width: 3),
                                    Text(
                                      track.addedBy!,
                                      style: const TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w600),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.more_horiz, color: Colors.white54, size: 22),
                          onPressed: () {
                            TrackControlModal.show(
                              context,
                              TrackMetadata(
                                title: track.title,
                                artist: track.artist,
                                album: track.album.isNotEmpty ? track.album : widget.title,
                                artworkUrl: track.artworkUrl,
                                assetArtwork: widget.coverImage,
                                previewUrl: track.previewUrl,
                                directStreamUrl: track.fullStreamUrl,
                                duration: track.duration,
                              ),
                            );
                          },
                        ),
                        onTap: () => _playTrack(track, index: index, allTracks: filteredTracks),
                      );
                    },
                    childCount: filteredTracks.length,
                  ),
                ),

              const SliverToBoxAdapter(child: SizedBox(height: 140)),
            ],
          ),

          // Miniplayer pinned at bottom
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: MiniPlayer(),
          ),
        ],
      ),
    );
  }

  // Large Album Header matching Album View.png 1:1
  Widget _buildAlbumHeader() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Center Large Album Art Square
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: (widget.coverUrl != null && widget.coverUrl!.isNotEmpty)
              ? Image.network(
                  widget.coverUrl!,
                  width: 170,
                  height: 170,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) =>
                      Image.asset(widget.coverImage, width: 170, height: 170, fit: BoxFit.cover),
                )
              : Image.asset(widget.coverImage, width: 170, height: 170, fit: BoxFit.cover),
        ),
        const SizedBox(height: 14),

        // Album Title
        Text(
          _playlistTitle,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 22,
            fontWeight: FontWeight.w900,
            fontFamily: 'Montserrat',
          ),
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 6),

        // Artist row
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFF282828),
              ),
              child: const Icon(Icons.person, color: Colors.white70, size: 14),
            ),
            const SizedBox(width: 8),
            Text(
              widget.artistName ?? widget.subtitle,
              style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          widget.subtitle,
          style: const TextStyle(color: Colors.white60, fontSize: 12),
        ),
        const SizedBox(height: 10),
      ],
    );
  }

  // Playlist Header matching Playlist Search.png
  Widget _buildPlaylistHeader(String userInitial, Color userColor, [String? subtitleText]) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: (widget.coverUrl != null && widget.coverUrl!.isNotEmpty)
                  ? Image.network(
                      widget.coverUrl!,
                      width: 68,
                      height: 68,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) =>
                          Image.asset(widget.coverImage, width: 68, height: 68, fit: BoxFit.cover),
                    )
                  : Image.asset(
                      widget.coverImage,
                      width: 68,
                      height: 68,
                      fit: BoxFit.cover,
                    ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                _playlistTitle,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  fontFamily: 'Montserrat',
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: userColor,
              ),
              child: Center(
                child: Text(
                  userInitial,
                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              subtitleText ?? widget.subtitle,
              style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        const SizedBox(height: 14),
      ],
    );
  }
}
