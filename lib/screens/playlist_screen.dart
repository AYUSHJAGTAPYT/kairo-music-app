import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../theme.dart';
import '../providers.dart';
import '../providers/user_session_provider.dart';
import '../services/audio_player_service.dart';
import '../services/palette_service.dart';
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
import '../widgets/kairo_ui.dart';

enum _PlaylistSort { custom, title, artist, album }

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
  final ScrollController _scrollController = ScrollController();
  List<SearchTrack> _tracks = [];
  bool _isLoading = true;
  String? _loadError;
  bool _isOfflineError = false;
  String _filterQuery = '';
  _PlaylistSort _sortOrder = _PlaylistSort.custom;
  late String _playlistTitle;
  late Color _headerColor;
  bool _showAppBarTitle = false;

  @override
  void initState() {
    super.initState();
    _playlistTitle = widget.title;
    _headerColor = widget.headerColor;
    _scrollController.addListener(_onScroll);
    _loadTracks();
    _resolveHeaderColor();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final shouldShow = _scrollController.offset > (widget.isAlbum ? 220 : 165);
    if (shouldShow != _showAppBarTitle && mounted) {
      setState(() => _showAppBarTitle = shouldShow);
    }
  }

  Future<void> _resolveHeaderColor() async {
    if (_playlistTitle.toLowerCase().contains('liked')) return;
    final art = (widget.coverUrl != null && widget.coverUrl!.isNotEmpty)
        ? widget.coverUrl
        : (_tracks.isNotEmpty ? _tracks.first.artworkUrl : null);
    if (art == null || art.isEmpty) return;
    try {
      final pal = await PaletteService.instance.getPalette(
        TrackMetadata(
          title: _playlistTitle,
          artist: widget.artistName ?? '',
          artworkUrl: art,
        ),
      );
      if (mounted) {
        setState(() => _headerColor = pal.gradientTop);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _findController.dispose();
    super.dispose();
  }

  bool _tracksMatch(SearchTrack track, TrackMetadata current) {
    final sameTitle = track.title.trim().toLowerCase() == current.title.trim().toLowerCase();
    if (!sameTitle) return false;
    final a = track.artist.trim().toLowerCase();
    final b = current.artist.trim().toLowerCase();
    if (a.isEmpty || b.isEmpty) return true;
    return a == b || a.contains(b) || b.contains(a);
  }

  Future<void> _loadTracks() async {
    if (_playlistTitle.toLowerCase().contains("liked")) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadError = null;
          _isOfflineError = false;
        });
      }
      return;
    }

    if (widget.initialTracks != null) {
      if (mounted) {
        setState(() {
          _tracks = List<SearchTrack>.from(widget.initialTracks!);
          _isLoading = false;
          _loadError = null;
          _isOfflineError = false;
        });
      }
      _resolveHeaderColor();
      return;
    }

    // Check if this matches a user-created playlist in active user session (strictly non-artist and non-album)
    if (!widget.isArtist && !widget.isAlbum) {
      final user = ref.read(currentUserProvider).value;
      final matchingUserPlaylist = user?.playlists.firstWhere(
        (p) =>
            (p['type'] == 'playlist' || p['type'] == 'collaborative' || p['type'] == 'blend') &&
            (p['title'] as String? ?? '').trim().toLowerCase() == _playlistTitle.trim().toLowerCase(),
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
              album: t['album']?.toString() ?? _playlistTitle,
              artworkUrl: t['artworkUrl']?.toString() ?? '',
              duration: Duration(seconds: (t['durationSeconds'] as num?)?.toInt() ?? 180),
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
            _loadError = null;
            _isOfflineError = false;
          });
        }
        _resolveHeaderColor();
        return;
      }
    }

    if (mounted) {
      setState(() {
        _isLoading = true;
        _loadError = null;
        _isOfflineError = false;
      });
    }

    try {
      final searchService = SearchEngineService();
      List<SearchTrack> fetched = [];
      bool hadNetworkErr = false;

      if (widget.isAlbum) {
        fetched = await searchService.fetchAlbumTracks(_playlistTitle);
      } else if (widget.isArtist) {
        fetched = await searchService.fetchArtistTopTracks(widget.artistName ?? _playlistTitle);
      } else {
        final res = await searchService.search(_playlistTitle);
        fetched = res.tracks;
        hadNetworkErr = res.hadNetworkError;
      }

      final offline = SubscriptionService.instance.isOffline;
      if (mounted) {
        setState(() {
          _tracks = fetched;
          _isLoading = false;
          _isOfflineError = fetched.isEmpty && (hadNetworkErr || offline);
          _loadError = (fetched.isEmpty && (hadNetworkErr || offline))
              ? "You're offline. Connect to load tracks or play your downloaded songs."
              : null;
        });
      }
      if (fetched.isNotEmpty) {
        _resolveHeaderColor();
      }
    } catch (_) {
      final offline = SubscriptionService.instance.isOffline;
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isOfflineError = offline;
          _loadError = offline
              ? "You're offline. Connect to load tracks or play your downloaded songs."
              : "Couldn't load tracks right now. Tap Retry to try again.";
        });
      }
    }
  }

  void _playTrack(SearchTrack track, {int? index, List<SearchTrack>? allTracks}) {
    final sub = SubscriptionService.instance.currentSubscription;
    if (sub == null || !sub.isActive) {
      SubscriptionPaywallModal.show(context);
      return;
    }

    final list = allTracks ?? (_playlistTitle.toLowerCase().contains("liked")
        ? (ref.read(currentUserProvider).value?.likedTracks ?? []).map((m) => SearchTrack(
            id: m['id'] as String? ?? (m['title'] as String? ?? ''),
            title: m['title'] as String? ?? 'Unknown',
            artist: m['artist'] as String? ?? 'Unknown',
            album: m['album'] as String? ?? 'Liked Songs',
            artworkUrl: m['artworkUrl'] as String? ?? '',
            duration: Duration(seconds: (m['durationSeconds'] as num?)?.toInt() ?? 180),
            fullStreamUrl: m['fullStreamUrl'] as String?,
            previewUrl: m['previewUrl'] as String?,
          )).toList()
        : _tracks);

    if (list.isNotEmpty) {
      final queue = list.map((t) => TrackMetadata(
        title: t.title,
        artist: t.artist,
        album: t.album.isNotEmpty ? t.album : _playlistTitle,
        artworkUrl: t.artworkUrl,
        assetArtwork: widget.coverImage,
        previewUrl: t.previewUrl,
        directStreamUrl: t.fullStreamUrl,
        duration: t.duration,
      )).toList();

      final targetIdx = index ?? list.indexWhere((t) =>
          t.title.trim().toLowerCase() == track.title.trim().toLowerCase() &&
          t.artist.trim().toLowerCase() == track.artist.trim().toLowerCase());
      final validIdx = (targetIdx >= 0 && targetIdx < queue.length) ? targetIdx : 0;

      ref.read(playbackQueueProvider.notifier).setQueue(queue, startIndex: validIdx, sourceTitle: _playlistTitle);
    } else {
      final meta = TrackMetadata(
        title: track.title,
        artist: track.artist,
        album: _playlistTitle,
        artworkUrl: track.artworkUrl,
        assetArtwork: widget.coverImage,
        previewUrl: track.previewUrl,
        directStreamUrl: track.fullStreamUrl,
        duration: track.duration,
      );
      ref.read(playbackQueueProvider.notifier).playSingleWithAutoplay(meta, sourceTitle: _playlistTitle);
    }

    NowPlayingScreen.open(context);
  }

  @override
  Widget build(BuildContext context) {
    final isPlaying = ref.watch(isPlayingProvider);
    final currentTrack = ref.watch(currentTrackProvider);
    final userAsync = ref.watch(currentUserProvider);
    final user = userAsync.value;
    final cleanName = AppTheme.sanitizeDisplayName(user?.name, fallback: 'You');
    final initial = AppTheme.safeInitial(cleanName, existingInitial: user?.avatarInitial);
    final avatarColor = Color(user?.avatarColorValue ?? 0xFFA855F7);
    final isDownloadedFlag = ref.watch(downloadedPlaylistsProvider).contains(_playlistTitle);

    final bool isLikedCollection = _playlistTitle.toLowerCase().contains("liked");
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
          duration: Duration(seconds: (m['durationSeconds'] as num?)?.toInt() ?? 180),
          fullStreamUrl: m['fullStreamUrl'] as String?,
          previewUrl: m['previewUrl'] as String?,
        );
      }).toList();
    } else {
      final userCustom = (user?.playlists ?? []).firstWhere(
        (p) => (p['title'] as String? ?? '').trim().toLowerCase() == _playlistTitle.trim().toLowerCase(),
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
            album: map['album'] as String? ?? _playlistTitle,
            artworkUrl: map['artworkUrl'] as String? ?? '',
            duration: Duration(seconds: (map['durationSeconds'] as num?)?.toInt() ?? 180),
            fullStreamUrl: map['fullStreamUrl'] as String?,
            previewUrl: map['previewUrl'] as String?,
            addedBy: map['addedBy'] as String?,
          );
        }).toList();
      } else {
        displayTracks = _tracks;
      }
    }

    final List<SearchTrack> filteredTracks = (_filterQuery.isEmpty
            ? List<SearchTrack>.from(displayTracks)
            : displayTracks.where((t) {
                final q = _filterQuery.toLowerCase();
                return t.title.toLowerCase().contains(q) || t.artist.toLowerCase().contains(q);
              }).toList());

    switch (_sortOrder) {
      case _PlaylistSort.title:
        filteredTracks.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
        break;
      case _PlaylistSort.artist:
        filteredTracks.sort((a, b) => a.artist.toLowerCase().compareTo(b.artist.toLowerCase()));
        break;
      case _PlaylistSort.album:
        filteredTracks.sort((a, b) => a.album.toLowerCase().compareTo(b.album.toLowerCase()));
        break;
      case _PlaylistSort.custom:
        break;
    }

    final bool isThisPlaylistPlaying = isPlaying &&
        currentTrack != null &&
        displayTracks.any((t) => _tracksMatch(t, currentTrack));
    final bool isThisPlaylistCurrent = currentTrack != null &&
        displayTracks.any((t) => _tracksMatch(t, currentTrack));

    final bool isSavedInLibrary = widget.isArtist
        ? (user?.favoriteArtists ?? []).any((a) => a.trim().toLowerCase() == (widget.artistName ?? _playlistTitle).trim().toLowerCase())
        : (user?.playlists ?? []).any((p) => (p['title'] as String? ?? '').trim().toLowerCase() == _playlistTitle.trim().toLowerCase());

    String normalizedSubtitle = widget.subtitle
        .replaceAll(RegExp(r'Spotify\s*User', caseSensitive: false), cleanName)
        .replaceAll(RegExp(r'Spotify', caseSensitive: false), 'Kairo');
    if (cleanName != 'You' && normalizedSubtitle.contains('Kairo User')) {
      normalizedSubtitle = normalizedSubtitle.replaceAll('Kairo User', cleanName);
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Stack(
        children: [
          StreamBuilder<DownloadManagerState>(
            stream: DownloadManagerService.instance.stateStream,
            initialData: DownloadManagerService.instance.currentState,
            builder: (context, snapshot) {
              final dmState = snapshot.data ?? DownloadManagerService.instance.currentState;
              final isAnyTrackDownloading = displayTracks.any(
                (t) => dmState.activeDownloads.containsKey(DownloadManagerService.generateTrackId(t.title, t.artist)),
              );
              final allTracksDownloaded = displayTracks.isNotEmpty &&
                  displayTracks.every((t) => DownloadManagerService.instance.isTrackDownloaded(t.title, t.artist));
              final isDownloaded = isDownloadedFlag || allTracksDownloaded;

              return CustomScrollView(
                controller: _scrollController,
                physics: const BouncingScrollPhysics(),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  // Header matching Album View.png or Playlist Search.png
                  SliverAppBar(
                    expandedHeight: widget.isAlbum ? 340 : 280,
                    pinned: true,
                    elevation: 0,
                    backgroundColor: _headerColor,
                    leading: IconButton(
                      icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white, size: 22),
                      onPressed: () => Navigator.pop(context),
                    ),
                    title: AnimatedOpacity(
                      opacity: _showAppBarTitle ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 180),
                      child: Text(
                        _playlistTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Montserrat',
                        ),
                      ),
                    ),
                    actions: [
                      IconButton(
                        icon: const Icon(Icons.more_vert, color: Colors.white, size: 22),
                        tooltip: "Playlist options",
                        onPressed: () {
                          PlaylistControlModal.show(
                            context,
                            title: _playlistTitle,
                            subtitle: normalizedSubtitle,
                            coverImage: widget.coverImage,
                            coverUrl: widget.coverUrl,
                            headerColor: _headerColor,
                            tracks: displayTracks,
                            onPlaylistDeleted: () {
                              if (mounted) Navigator.pop(context);
                            },
                            onPlaylistRenamed: (newName) {
                              if (mounted) setState(() => _playlistTitle = newName);
                            },
                            onTrackAdded: (newTrack) {
                              if (mounted) setState(() => _tracks.add(newTrack));
                            },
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
                              _headerColor,
                              _headerColor.withValues(alpha: 0.6),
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
                                        : normalizedSubtitle,
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  if (SubscriptionService.instance.isOffline)
                    SliverToBoxAdapter(
                      child: KairoOfflineBanner(
                        onViewDownloads: () {
                          Navigator.of(context).popUntil((r) => r.isFirst);
                          KairoNavActions.setLibraryFilter?.call('Downloaded');
                          KairoNavActions.switchTab?.call(2);
                        },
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
                                        child: const SizedBox(
                                          width: 32,
                                          height: 32,
                                          child: Icon(Icons.close, color: Colors.white54, size: 18),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            PressableScale(
                              onTap: _showSortSheet,
                              enableHaptic: true,
                              borderRadius: BorderRadius.circular(6),
                              child: Container(
                                height: 38,
                                padding: const EdgeInsets.symmetric(horizontal: 14),
                                decoration: BoxDecoration(
                                  color: _sortOrder != _PlaylistSort.custom
                                      ? AppTheme.vividGreen.withValues(alpha: 0.18)
                                      : Colors.white.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                  border: _sortOrder != _PlaylistSort.custom
                                      ? Border.all(color: AppTheme.vividGreen.withValues(alpha: 0.5))
                                      : null,
                                ),
                                child: Center(
                                  child: Text(
                                    _sortLabel(),
                                    style: TextStyle(
                                      color: _sortOrder != _PlaylistSort.custom ? AppTheme.vividGreen : Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                    ),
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
                      child: Row(
                        children: [
                          if (!isLikedCollection)
                            IconButton(
                              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                              icon: Icon(
                                isSavedInLibrary ? Icons.favorite : Icons.favorite_border,
                                color: isSavedInLibrary ? AppTheme.vividGreen : Colors.white70,
                                size: 26,
                              ),
                              onPressed: () async {
                                HapticFeedback.selectionClick();
                                if (widget.isArtist) {
                                  final artistName = widget.artistName ?? _playlistTitle;
                                  if (isSavedInLibrary) {
                                    await ref.read(userPlaylistsProvider.notifier).removeArtist(artistName);
                                  } else {
                                    ref.read(userPlaylistsProvider.notifier).addArtist(
                                          artistName,
                                          widget.coverUrl ?? widget.coverImage,
                                        );
                                  }
                                } else {
                                  if (isSavedInLibrary) {
                                    ref.read(userPlaylistsProvider.notifier).deletePlaylist(_playlistTitle);
                                  } else {
                                    await ref.read(userPlaylistsProvider.notifier).addPlaylist(
                                          _playlistTitle,
                                          type: widget.isAlbum ? 'album' : 'playlist',
                                          image: (widget.coverUrl != null && widget.coverUrl!.isNotEmpty)
                                              ? widget.coverUrl
                                              : widget.coverImage,
                                        );
                                  }
                                }
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).hideCurrentSnackBar();
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(isSavedInLibrary ? 'Removed from Your Library' : 'Saved to Your Library'),
                                      duration: const Duration(seconds: 2),
                                    ),
                                  );
                                }
                              },
                            ),
                          if (isAnyTrackDownloading)
                            IconButton(
                              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                              tooltip: 'Downloading playlist...',
                              icon: SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  value: dmState.overallProgress > 0.05 ? dmState.overallProgress : null,
                                  strokeWidth: 2.4,
                                  valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.vividGreen),
                                  backgroundColor: Colors.white12,
                                ),
                              ),
                              onPressed: () => DownloadQueueModal.show(context),
                            )
                          else
                            IconButton(
                              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                              icon: Icon(
                                isDownloaded ? Icons.arrow_circle_down : Icons.arrow_circle_down_outlined,
                                color: isDownloaded ? AppTheme.vividGreen : Colors.white70,
                                size: 26,
                              ),
                              onPressed: () async {
                                HapticFeedback.selectionClick();
                                final targetDownload = !isDownloaded;
                                await ref.read(downloadedPlaylistsProvider.notifier).setDownloaded(_playlistTitle, targetDownload);
                                if (targetDownload) {
                                  if (displayTracks.isEmpty) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('Add songs before downloading this playlist')),
                                      );
                                    }
                                    await ref.read(downloadedPlaylistsProvider.notifier).setDownloaded(_playlistTitle, false);
                                    return;
                                  }
                                  final trackPayload = displayTracks.map((t) => {
                                    'title': t.title,
                                    'artist': t.artist,
                                    'album': t.album.isNotEmpty ? t.album : _playlistTitle,
                                    'artworkUrl': t.artworkUrl,
                                    'durationSeconds': t.duration.inSeconds,
                                    'fullStreamUrl': t.fullStreamUrl,
                                  }).toList();

                                  DownloadManagerService.instance.downloadPlaylist(
                                    playlistTitle: _playlistTitle,
                                    tracks: trackPayload,
                                  );

                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('Downloading ${displayTracks.length} songs for offline listening'),
                                        duration: const Duration(seconds: 2),
                                      ),
                                    );
                                  }
                                } else {
                                  for (final t in displayTracks) {
                                    DownloadManagerService.instance.deleteDownload(t.title, t.artist);
                                  }
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Removed playlist from downloads'),
                                        duration: Duration(seconds: 2),
                                      ),
                                    );
                                  }
                                }
                              },
                            ),
                          IconButton(
                            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                            icon: const Icon(Icons.more_horiz, color: Colors.white70, size: 26),
                            onPressed: () {
                              PlaylistControlModal.show(
                                context,
                                title: _playlistTitle,
                                subtitle: normalizedSubtitle,
                                coverImage: widget.coverImage,
                                coverUrl: widget.coverUrl,
                                headerColor: _headerColor,
                                tracks: displayTracks,
                                onPlaylistDeleted: () {
                                  if (mounted) Navigator.pop(context);
                                },
                                onPlaylistRenamed: (newName) {
                                  if (mounted) setState(() => _playlistTitle = newName);
                                },
                                onTrackAdded: (newTrack) {
                                  if (mounted) setState(() => _tracks.add(newTrack));
                                },
                              );
                            },
                          ),
                          const Spacer(),
                          IconButton(
                            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                            icon: Icon(
                              Icons.shuffle,
                              color: ref.watch(isShuffleProvider) ? AppTheme.vividGreen : Colors.white70,
                              size: 26,
                            ),
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              ref.read(isShuffleProvider.notifier).toggle();
                            },
                          ),
                          const SizedBox(width: 8),
                          // Big Green Circular Play/Pause Button (56dp)
                          PressableScale(
                            enableHaptic: true,
                            pressedScale: 0.92,
                            onTap: () {
                              if (filteredTracks.isEmpty) return;
                              if (isThisPlaylistPlaying) {
                                ref.read(audioPlayerServiceProvider).pause();
                              } else if (isThisPlaylistCurrent) {
                                final sub = SubscriptionService.instance.currentSubscription;
                                if (sub == null || !sub.isActive) {
                                  SubscriptionPaywallModal.show(context);
                                  return;
                                }
                                ref.read(audioPlayerServiceProvider).resume();
                              } else {
                                _playTrack(filteredTracks.first, index: 0, allTracks: filteredTracks);
                              }
                            },
                            child: Container(
                              width: 56,
                              height: 56,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppTheme.vividGreen,
                              ),
                              child: Center(
                                child: PlayPauseAnimatedIcon(
                                  isPlaying: isThisPlaylistPlaying,
                                  color: Colors.black,
                                  size: 32,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Song List, Loading Shimmer, Offline Retry, or Empty State
                  if (_isLoading)
                    const SliverToBoxAdapter(
                      child: KairoTrackSkeletonList(itemCount: 8),
                    )
                  else if (_loadError != null && filteredTracks.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 48.0, horizontal: 24.0),
                        child: Column(
                          children: [
                            Icon(
                              _isOfflineError ? Icons.wifi_off_rounded : Icons.cloud_off_rounded,
                              color: Colors.white30,
                              size: 56,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              _isOfflineError ? "You're offline" : "Couldn't load tracks",
                              style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _loadError!,
                              style: const TextStyle(color: Colors.white54, fontSize: 13),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 20),
                            ElevatedButton.icon(
                              onPressed: _loadTracks,
                              icon: const Icon(Icons.refresh, size: 18),
                              label: const Text("RETRY"),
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
                  else if (filteredTracks.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 48.0, horizontal: 24.0),
                        child: Column(
                          children: [
                            const Icon(Icons.music_note_rounded, color: Colors.white24, size: 56),
                            const SizedBox(height: 16),
                            Text(
                              _filterQuery.isNotEmpty ? 'No songs matching "$_filterQuery"' : "This playlist is empty",
                              style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                              textAlign: TextAlign.center,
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
                                Navigator.of(context).popUntil((r) => r.isFirst);
                                KairoNavActions.switchTab?.call(1);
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
                          final bool isCurrent = currentTrack != null && _tracksMatch(track, currentTrack);
                          final bool hasDownloadBadge =
                              DownloadManagerService.instance.isTrackDownloaded(track.title, track.artist) ||
                              DownloadManagerService.instance.isTrackDownloading(track.title, track.artist);

                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
                            leading: KairoArtworkImage(
                              networkUrl: track.artworkUrl,
                              assetPath: widget.coverImage,
                              width: 48,
                              height: 48,
                              borderRadius: BorderRadius.circular(4.0),
                            ),
                            title: Row(
                              children: [
                                if (isCurrent) ...[
                                  const Icon(Icons.graphic_eq, color: AppTheme.vividGreen, size: 16),
                                  const SizedBox(width: 6),
                                ],
                                Expanded(
                                  child: Text(
                                    track.title,
                                    style: TextStyle(
                                      color: isCurrent ? AppTheme.vividGreen : Colors.white,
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
                                if (hasDownloadBadge) ...[
                                  TrackDownloadIndicator(title: track.title, artist: track.artist, size: 14),
                                  const SizedBox(width: 5),
                                ],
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
                                        const Icon(Icons.person_rounded, size: 10, color: AppTheme.vividGreen),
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
                              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                              icon: const Icon(Icons.more_horiz, color: Colors.white54, size: 22),
                              onPressed: () {
                                TrackControlModal.show(
                                  context,
                                  TrackMetadata(
                                    title: track.title,
                                    artist: track.artist,
                                    album: track.album.isNotEmpty ? track.album : _playlistTitle,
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

                  const SliverToBoxAdapter(child: SizedBox(height: 150)),
                ],
              );
            },
          ),

          // Miniplayer pinned cleanly above system nav bar
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: MiniPlayer(),
            ),
          ),
        ],
      ),
    );
  }

  String _sortLabel() {
    switch (_sortOrder) {
      case _PlaylistSort.title:
        return "Title";
      case _PlaylistSort.artist:
        return "Artist";
      case _PlaylistSort.album:
        return "Album";
      case _PlaylistSort.custom:
        return "Sort";
    }
  }

  void _showSortSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (ctx) {
        Widget option(_PlaylistSort value, String label) {
          final active = _sortOrder == value;
          return ListTile(
            title: Text(
              label,
              style: TextStyle(
                color: active ? AppTheme.vividGreen : Colors.white,
                fontWeight: active ? FontWeight.bold : FontWeight.w500,
              ),
            ),
            trailing: active ? const Icon(Icons.check_rounded, color: AppTheme.vividGreen) : null,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _sortOrder = value);
              Navigator.pop(ctx);
            },
          );
        }

        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)),
              ),
              const SizedBox(height: 14),
              const Text(
                "Sort by",
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold, fontFamily: 'Montserrat'),
              ),
              const SizedBox(height: 6),
              option(_PlaylistSort.custom, "Custom order"),
              option(_PlaylistSort.title, "Title"),
              option(_PlaylistSort.artist, "Artist"),
              option(_PlaylistSort.album, "Album"),
              const SizedBox(height: 10),
            ],
          ),
        );
      },
    );
  }

  // Large Album Header matching Album View.png 1:1
  Widget _buildAlbumHeader() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        KairoArtworkImage(
          networkUrl: widget.coverUrl,
          assetPath: widget.coverImage,
          width: 170,
          height: 170,
          borderRadius: BorderRadius.circular(6),
        ),
        const SizedBox(height: 14),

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
            Flexible(
              child: Text(
                widget.artistName ?? widget.subtitle,
                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          widget.subtitle,
          style: const TextStyle(color: Colors.white60, fontSize: 12),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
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
            KairoArtworkImage(
              networkUrl: widget.coverUrl,
              assetPath: widget.coverImage,
              width: 68,
              height: 68,
              borderRadius: BorderRadius.circular(6),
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
            Expanded(
              child: Text(
                subtitleText ?? widget.subtitle,
                style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
      ],
    );
  }
}
