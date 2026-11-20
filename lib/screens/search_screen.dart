import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../theme.dart';
import '../providers.dart';
import '../providers/user_session_provider.dart';
import '../services/search_service.dart';
import '../services/audio_player_service.dart';
import '../services/recent_search_service.dart';
import '../widgets/track_control_modal.dart';
import 'now_playing_screen.dart';
import 'profile_screen.dart';
import 'playlist_screen.dart';
import '../services/subscription_service.dart';
import '../widgets/subscription_paywall_modal.dart';
import '../providers/language_provider.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  Timer? _debounceTimer;

  String _currentQuery = "";
  String _activeFilter = "All"; // All, Songs, Artists, Albums
  List<RecentSearchItem> _recentItems = [];
  bool _isFocused = false;

  @override
  void initState() {
    super.initState();
    RecentSearchService.instance.init().then((_) {
      if (mounted) {
        setState(() {
          _recentItems = RecentSearchService.instance.recentsNotifier.value;
        });
      }
    });
    RecentSearchService.instance.recentsNotifier.addListener(_onRecentsChanged);

    _focusNode.addListener(() {
      setState(() {
        _isFocused = _focusNode.hasFocus;
      });
    });
  }

  void _onRecentsChanged() {
    if (mounted) {
      setState(() {
        _recentItems = RecentSearchService.instance.recentsNotifier.value;
      });
    }
  }

  @override
  void dispose() {
    RecentSearchService.instance.recentsNotifier.removeListener(_onRecentsChanged);
    _debounceTimer?.cancel();
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _addTrackToRecents(SearchTrack track) {
    RecentSearchService.instance.addTrack(
      title: track.title,
      artist: track.artist,
      album: track.album,
      artworkUrl: track.artworkUrl,
      previewUrl: track.previewUrl,
      directStreamUrl: track.fullStreamUrl,
      duration: track.duration,
    );
  }

  void _addArtistToRecents(SearchArtist artist) {
    RecentSearchService.instance.addArtist(
      name: artist.name,
      artworkUrl: artist.artworkUrl,
    );
  }

  void _addAlbumToRecents(SearchAlbum album) {
    RecentSearchService.instance.addAlbum(
      title: album.title,
      artist: album.artist,
      artworkUrl: album.artworkUrl,
      releaseYear: album.releaseYear,
    );
  }

  void _removeRecentItem(String id) {
    RecentSearchService.instance.removeItem(id);
  }

  void _bumpRecentItem(RecentSearchItem item) {
    RecentSearchService.instance.bumpItem(item);
  }

  void _handleRecentTap(RecentSearchItem item) {
    HapticFeedback.mediumImpact();
    _bumpRecentItem(item);

    if (item.type == 'song') {
      final sub = SubscriptionService.instance.currentSubscription;
      if (sub == null || !sub.isActive) {
        SubscriptionPaywallModal.show(context);
        return;
      }
      final meta = TrackMetadata(
        title: item.title,
        artist: item.artist ?? item.subtitle.replaceAll('Song • ', ''),
        album: item.album ?? "Single",
        artworkUrl: item.artworkUrl,
        previewUrl: item.previewUrl,
        directStreamUrl: item.directStreamUrl,
        duration: item.duration,
      );
      ref.read(playbackQueueProvider.notifier).playSingleWithAutoplay(meta);
      NowPlayingScreen.open(context);
    } else if (item.type == 'playlist' || item.type == 'album') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => PlaylistScreen(
            title: item.title,
            subtitle: item.subtitle,
            coverImage: "assets/liked-tracks.jpg",
            coverUrl: item.artworkUrl,
          ),
        ),
      );
    } else if (item.type == 'artist') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => PlaylistScreen(
            title: item.title,
            subtitle: "Artist • Kairo",
            coverImage: "assets/liked-tracks.jpg",
            coverUrl: item.artworkUrl,
            isArtist: true,
            artistName: item.title,
          ),
        ),
      );
    }
  }

  void _onSearchChanged(String value) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      final trimmed = value.trim();
      setState(() {
        _currentQuery = trimmed;
      });
    });
  }

  void _executeSearch(String query) {
    HapticFeedback.selectionClick();
    _searchController.text = query;
    _searchController.selection = TextSelection.fromPosition(TextPosition(offset: query.length));
    setState(() {
      _currentQuery = query.trim();
    });
    _focusNode.unfocus();
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() {
      _currentQuery = "";
    });
  }

  void _playTrack(SearchTrack track, {int? index, List<SearchTrack>? allTracks}) {
    HapticFeedback.mediumImpact();

    final sub = SubscriptionService.instance.currentSubscription;
    if (sub == null || !sub.isActive) {
      SubscriptionPaywallModal.show(context);
      return;
    }
    if (allTracks != null && allTracks.isNotEmpty) {
      final queue = allTracks.map((t) => TrackMetadata(
        title: t.title,
        artist: t.artist,
        album: t.album,
        artworkUrl: t.artworkUrl,
        previewUrl: t.previewUrl,
        directStreamUrl: t.fullStreamUrl,
        duration: t.duration,
      )).toList();
      final validIdx = (index != null && index >= 0 && index < queue.length) ? index : 0;
      ref.read(playbackQueueProvider.notifier).setQueue(queue, startIndex: validIdx);
    } else {
      final meta = TrackMetadata(
        title: track.title,
        artist: track.artist,
        album: track.album,
        artworkUrl: track.artworkUrl,
        previewUrl: track.previewUrl,
        directStreamUrl: track.fullStreamUrl,
        duration: track.duration,
      );
      ref.read(playbackQueueProvider.notifier).playSingleWithAutoplay(meta);
    }

    NowPlayingScreen.open(context);
  }

  @override
  Widget build(BuildContext context) {
    final bool isSearching = _currentQuery.isNotEmpty;
    final bool showSearchFocus = _isFocused || isSearching;
    final userAsync = ref.watch(currentUserProvider);
    final user = userAsync.value;
    final rawName = user?.name ?? 'Kairo User';
    final cleanName = rawName.toLowerCase().contains('spotify') ? 'Kairo User' : rawName;
    final initial = (user?.avatarInitial != null && user!.avatarInitial != 'S')
        ? user.avatarInitial
        : (cleanName.isNotEmpty && cleanName[0].toUpperCase() != 'S' ? cleanName[0].toUpperCase() : 'K');
    final avatarColor = Color(user?.avatarColorValue ?? 0xFFA855F7);
    final strings = ref.watch(appStringsProvider);

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            // Top Bar: Profile avatar, Search title, and Camera icon
            if (!showSearchFocus)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => const ProfileScreen()),
                          );
                        },
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: avatarColor,
                          ),
                          child: Center(
                            child: Text(
                              initial,
                              style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Text(
                        strings.navSearch,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Montserrat',
                          letterSpacing: -0.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // Persistent Sticky Search Bar matching Spotify UI Kit & user screenshot
            SliverPersistentHeader(
              pinned: true,
              delegate: _SearchBoxHeaderDelegate(
                controller: _searchController,
                focusNode: _focusNode,
                isFocused: showSearchFocus,
                hintText: strings.searchPlaceholder,
                onChanged: _onSearchChanged,
                onSubmitted: _executeSearch,
                onClear: _clearSearch,
                onBack: () {
                  _clearSearch();
                  _focusNode.unfocus();
                  setState(() {
                    _isFocused = false;
                  });
                },
              ),
            ),

            // When searching: Show Category filter pills (All, Songs, Artists, Albums)
            if (isSearching) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: ["All", "Songs", "Artists", "Albums"].map((filter) {
                        final isSelected = _activeFilter == filter;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8.0),
                          child: ChoiceChip(
                            label: Text(
                              filter,
                              style: TextStyle(
                                color: isSelected ? Colors.black : Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                            selected: isSelected,
                            selectedColor: const Color(0xFF1ED760),
                            backgroundColor: const Color(0xFF282828),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                            ),
                            onSelected: (_) {
                              setState(() {
                                _activeFilter = filter;
                              });
                            },
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ),

              // Search Results Consumer
              Consumer(
                builder: (context, ref, child) {
                  final searchAsync = ref.watch(searchResultsProvider(_currentQuery));

                  return searchAsync.when(
                    data: (results) {
                      if (results.isEmpty) {
                        return const SliverFillRemaining(
                          hasScrollBody: false,
                          child: Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.search_off, size: 64, color: Colors.white38),
                                SizedBox(height: 16),
                                Text(
                                  "No results found",
                                  style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                                ),
                                SizedBox(height: 8),
                                Text(
                                  "Please check your spelling or search another keyword.",
                                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      return SliverList(
                        delegate: SliverChildListDelegate([
                          // 1. Top Result Card (if on All or Songs)
                          if ((_activeFilter == "All" || _activeFilter == "Songs") && results.topResult != null) ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                              child: const Text(
                                "Top result",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: 'Montserrat',
                                ),
                              ),
                            ),
                            _buildTopResultCard(results.topResult!, allTracks: results.tracks),
                            const SizedBox(height: 16),
                          ],

                          // 2. Songs Section
                          if (_activeFilter == "All" || _activeFilter == "Songs") ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                              child: const Text(
                                "Songs",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: 'Montserrat',
                                ),
                              ),
                            ),
                            ...results.tracks.asMap().entries.map(
                              (entry) => _buildSongTile(entry.value, index: entry.key, allTracks: results.tracks),
                            ),
                            const SizedBox(height: 16),
                          ],

                          // 3. Artists Section
                          if ((_activeFilter == "All" || _activeFilter == "Artists") && results.artists.isNotEmpty) ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                              child: const Text(
                                "Artists",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: 'Montserrat',
                                ),
                              ),
                            ),
                            ...results.artists.map((artist) => _buildArtistTile(artist)),
                            const SizedBox(height: 16),
                          ],

                          // 4. Albums Section
                          if ((_activeFilter == "All" || _activeFilter == "Albums") && results.albums.isNotEmpty) ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                              child: const Text(
                                "Albums",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: 'Montserrat',
                                ),
                              ),
                            ),
                            ...results.albums.map((album) => _buildAlbumTile(album)),
                            const SizedBox(height: 16),
                          ],

                          const SizedBox(height: 140),
                        ]),
                      );
                    },
                    loading: () => const SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            CircularProgressIndicator(color: Color(0xFF1ED760)),
                            SizedBox(height: 16),
                            Text(
                              "Searching...",
                              style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    ),
                    error: (err, stack) => SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24.0),
                          child: Text(
                            "Search error: $err",
                            style: const TextStyle(color: Colors.redAccent),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ] else if (showSearchFocus) ...[
              // Focused State: Real Dynamic Recents from user search & listening history
              if (_recentItems.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: const Text(
                      "Recents",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        fontFamily: 'Montserrat',
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                ),
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => _buildRecentItemTile(_recentItems[index]),
                    childCount: _recentItems.length,
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 16, bottom: 8),
                    child: Center(
                      child: TextButton(
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          RecentSearchService.instance.clearAll();
                        },
                        child: const Text(
                          "Clear recent searches",
                          style: TextStyle(
                            color: Color(0xFFB3B3B3),
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SliverToBoxAdapter(
                  child: SizedBox(height: 140),
                ),
              ] else ...[
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.search_rounded, size: 72, color: Colors.white24),
                        const SizedBox(height: 16),
                        const Text(
                          "Play what you love",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Montserrat',
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 36),
                          child: Text(
                            "Search for artists, songs, podcasts, and playlists to build your recent history.",
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Color(0xFF888888), fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ] else ...[
              // Default Unfocused State: "Browse all" Categories Grid matching UI Kit Search.png
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                sliver: SliverToBoxAdapter(
                  child: Text(
                    strings.browseAll,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Montserrat',
                    ),
                  ),
                ),
              ),

              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    childAspectRatio: 1.65,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                  ),
                  delegate: SliverChildListDelegate([
                    _buildCategoryCard("Music", const Color(0xFFDC148C), "assets/liked-tracks.jpg"),
                    _buildCategoryCard("Charts & Hits", const Color(0xFF006450), "assets/covers/gym_hindi.jpg"),
                    _buildCategoryCard("Live Events", const Color(0xFF8400E7), "assets/covers/bollywood_dance.jpg"),
                    _buildCategoryCard("Home of\nI-Pop", const Color(0xFF2D46B9), "assets/covers/ipop_icons.jpg"),
                    _buildCategoryCard("Made For\nYou", const Color(0xFF8C67AB), "assets/covers/illuminati.jpg"),
                    _buildCategoryCard("Bollywood", const Color(0xFFE8115B), "assets/covers/bollywood_dance.jpg"),
                    _buildCategoryCard("Punjabi", const Color(0xFFE13300), "assets/covers/artist_bpraak.png"),
                    _buildCategoryCard("Workout", const Color(0xFF7358FF), "assets/covers/gym_power.jpg"),
                    _buildCategoryCard("Phonk", const Color(0xFFB02897), "assets/covers/brazilian_phonk.jpg"),
                    _buildCategoryCard("Chill", const Color(0xFF437B85), "assets/covers/kohram.jpg"),
                  ]),
                ),
              ),

              // Section: Discover something new
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
                  child: const Text(
                    "Discover something new",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Montserrat',
                    ),
                  ),
                ),
              ),

              SliverToBoxAdapter(
                child: SizedBox(
                  height: 220,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      _buildVideoStoryCard("#bollywood", "assets/covers/card_bollywood_dance.png"),
                      _buildVideoStoryCard("#punjabi lofi", "assets/covers/artist_bpraak.png"),
                      _buildVideoStoryCard("#workout motivation", "assets/covers/card_gym_power.png"),
                    ],
                  ),
                ),
              ),

              const SliverToBoxAdapter(
                child: SizedBox(height: 140),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // Top Result Card (Big Artwork + Title + Play Button)
  Widget _buildTopResultCard(SearchTrack track, {List<SearchTrack>? allTracks}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: GestureDetector(
        onTap: () => _playTrack(track, index: 0, allTracks: allTracks),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF1E1E1E),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: _buildArtwork(track.artworkUrl, size: 76),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Montserrat',
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      "Song • ${track.artist}",
                      style: const TextStyle(color: Colors.white70, fontSize: 13),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFF1ED760),
                ),
                child: const Center(
                  child: Icon(Icons.play_arrow, color: Colors.black, size: 28),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Authentic Spotify Recents Item Tile matching user screenshot
  Widget _buildRecentItemTile(RecentSearchItem item) {
    final sessionService = ref.watch(userSessionServiceProvider);
    final isSaved = sessionService.isTrackLiked(item.title);

    return InkWell(
      onTap: () => _handleRecentTap(item),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        child: Row(
          children: [
            // Thumbnail
            ClipRRect(
              borderRadius: BorderRadius.circular(item.type == 'artist' ? 25 : 4),
              child: SizedBox(
                width: 50,
                height: 50,
                child: _buildArtwork(item.artworkUrl, size: 50),
              ),
            ),
            const SizedBox(width: 14),

            // Title & Subtitle with Explicit badge
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    item.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.2,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      if (item.isExplicit) ...[
                        Container(
                          margin: const EdgeInsets.only(right: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                          decoration: BoxDecoration(
                            color: const Color(0xFF777777),
                            borderRadius: BorderRadius.circular(2),
                          ),
                          child: const Text(
                            "E",
                            style: TextStyle(
                              color: Colors.black,
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                      Expanded(
                        child: Text(
                          item.subtitle,
                          style: const TextStyle(
                            color: Color(0xFFA7A7A7),
                            fontSize: 13,
                            fontWeight: FontWeight.w400,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Save / Liked Toggle Button (+) or Green (✔)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () async {
                HapticFeedback.lightImpact();
                final nowLiked = await sessionService.toggleLikeTrack(
                  title: item.title,
                  artist: item.artist ?? item.subtitle,
                  artworkUrl: item.artworkUrl,
                  previewUrl: item.previewUrl,
                  fullStreamUrl: item.directStreamUrl,
                );
                if (mounted) {
                  setState(() {});
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        nowLiked ? "Added to Liked Songs" : "Removed from Liked Songs",
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      backgroundColor: const Color(0xFF282828),
                      duration: const Duration(seconds: 2),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              },
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Icon(
                  isSaved ? Icons.check_circle : Icons.add_circle_outline,
                  color: isSaved ? const Color(0xFF1DB954) : const Color(0xFFB3B3B3),
                  size: 22,
                ),
              ),
            ),
            const SizedBox(width: 4),

            // Remove '✕' from Recents
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.selectionClick();
                _removeRecentItem(item.id);
              },
              child: const Padding(
                padding: EdgeInsets.all(8.0),
                child: Icon(
                  Icons.close,
                  color: Color(0xFF888888),
                  size: 20,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Song Tile in search results
  Widget _buildSongTile(SearchTrack track, {int? index, List<SearchTrack>? allTracks}) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: _buildArtwork(track.artworkUrl, size: 48),
      ),
      title: Text(
        track.title,
        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        "${track.artist} • ${track.album}",
        style: const TextStyle(color: Colors.white60, fontSize: 13),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: IconButton(
        icon: const Icon(Icons.more_horiz, color: Colors.white54),
        onPressed: () {
          TrackControlModal.show(
            context,
            TrackMetadata(
              title: track.title,
              artist: track.artist,
              album: track.album,
              artworkUrl: track.artworkUrl,
              previewUrl: track.previewUrl,
              directStreamUrl: track.fullStreamUrl,
              duration: track.duration,
            ),
          );
        },
      ),
      onTap: () {
        _addTrackToRecents(track);
        _playTrack(track, index: index, allTracks: allTracks);
      },
    );
  }

  // Artist Tile in search results
  Widget _buildArtistTile(SearchArtist artist) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: _buildArtwork(artist.artworkUrl, size: 48),
      ),
      title: Text(
        artist.name,
        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
      ),
      subtitle: const Text(
        "Artist",
        style: TextStyle(color: Colors.white60, fontSize: 13),
      ),
      onTap: () {
        _addArtistToRecents(artist);
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => PlaylistScreen(
              title: artist.name,
              subtitle: "Artist • Kairo",
              coverImage: "assets/liked-tracks.jpg",
              coverUrl: artist.artworkUrl,
              isArtist: true,
              artistName: artist.name,
            ),
          ),
        );
      },
    );
  }

  // Album Tile in search results
  Widget _buildAlbumTile(SearchAlbum album) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: _buildArtwork(album.artworkUrl, size: 48),
      ),
      title: Text(
        album.title,
        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        "Album • ${album.artist} • ${album.releaseYear}",
        style: const TextStyle(color: Colors.white60, fontSize: 13),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () {
        _addAlbumToRecents(album);
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => PlaylistScreen(
              title: album.title,
              subtitle: "Album • ${album.artist} • ${album.releaseYear}",
              coverImage: "assets/liked-tracks.jpg",
              coverUrl: album.artworkUrl,
              isAlbum: true,
              artistName: album.artist,
            ),
          ),
        );
      },
    );
  }

  Widget _buildArtwork(String url, {required double size}) {
    if (url.startsWith('http')) {
      return Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => Container(
          width: size,
          height: size,
          color: const Color(0xFF282828),
          child: const Icon(Icons.music_note, color: Colors.white54),
        ),
      );
    }
    return Container(
      width: size,
      height: size,
      color: const Color(0xFF282828),
      child: const Icon(Icons.music_note, color: Colors.white54),
    );
  }

  // Category card in Browse all
  Widget _buildCategoryCard(String title, Color bgColor, String imageAsset) {
    return GestureDetector(
      onTap: () => _executeSearch(title.replaceAll("\n", " ")),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Container(
          color: bgColor,
          child: Stack(
            children: [
              Positioned(
                top: 12,
                left: 12,
                right: 40,
                child: Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Montserrat',
                  ),
                ),
              ),
              Positioned(
                bottom: -8,
                right: -10,
                child: Transform.rotate(
                  angle: 0.45,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Image.asset(
                      imageAsset,
                      width: 64,
                      height: 64,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => Container(
                        width: 64,
                        height: 64,
                        color: Colors.black26,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVideoStoryCard(String tag, String imageAsset) {
    return Container(
      width: 140,
      margin: const EdgeInsets.only(right: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        color: const Color(0xFF242424),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(imageAsset, fit: BoxFit.cover),
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Colors.black87],
                  stops: [0.5, 1.0],
                ),
              ),
            ),
            Positioned(
              bottom: 12,
              left: 10,
              right: 10,
              child: Text(
                tag,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Persistent Header Search Delegate matching modern Spotify screenshot
class _SearchBoxHeaderDelegate extends SliverPersistentHeaderDelegate {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool isFocused;
  final String hintText;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;
  final VoidCallback onBack;

  _SearchBoxHeaderDelegate({
    required this.controller,
    required this.focusNode,
    required this.isFocused,
    this.hintText = "What do you want to listen to?",
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      color: AppTheme.background,
      padding: EdgeInsets.fromLTRB(isFocused ? 6 : 16, 6, 16, 8),
      child: Row(
        children: [
          if (isFocused) ...[
            IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.white, size: 24),
              splashRadius: 22,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              onPressed: onBack,
            ),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: Container(
              height: 46,
              decoration: BoxDecoration(
                color: const Color(0xFF242424),
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  if (!isFocused) ...[
                    const Icon(Icons.search, color: Color(0xFFB3B3B3), size: 22),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: TextField(
                      controller: controller,
                      focusNode: focusNode,
                      autocorrect: false,
                      enableSuggestions: false,
                      cursorColor: const Color(0xFF1DB954),
                      textInputAction: TextInputAction.search,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        fontFamily: 'Montserrat',
                      ),
                      onChanged: onChanged,
                      onSubmitted: (val) {
                        focusNode.unfocus();
                        onSubmitted(val);
                      },
                      decoration: InputDecoration(
                        hintText: hintText,
                        hintStyle: const TextStyle(
                          color: Color(0xFF888888),
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: controller,
                    builder: (context, val, child) {
                      if (val.text.isEmpty) return const SizedBox.shrink();
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onClear();
                        },
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                          child: Icon(Icons.close, color: Colors.white70, size: 20),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  double get maxExtent => 58;

  @override
  double get minExtent => 58;

  @override
  bool shouldRebuild(covariant _SearchBoxHeaderDelegate oldDelegate) {
    return true;
  }
}
