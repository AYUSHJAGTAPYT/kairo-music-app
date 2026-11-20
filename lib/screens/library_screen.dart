import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../theme.dart';
import '../providers.dart';
import '../providers/user_session_provider.dart';
import 'playlist_screen.dart';
import 'profile_screen.dart';
import 'create_screen.dart';
import 'onboarding/choose_artists_screen.dart';
import '../services/download_manager_service.dart';
import '../widgets/download_queue_modal.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  String _selectedFilter = 'All';
  String _sortBy = 'Recents';
  bool _isGridView = false;
  bool _isSearching = false;
  final TextEditingController _searchFilterController = TextEditingController();

  final List<String> _filters = [
    'Playlists',
    'Artists',
    'Albums',
    'Downloaded',
  ];

  @override
  void dispose() {
    _searchFilterController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final userAsync = ref.watch(currentUserProvider);
    final user = userAsync.value;
    final rawName = user?.name ?? 'Kairo User';
    final cleanName = rawName.toLowerCase().contains('spotify') ? 'Kairo User' : rawName;
    final initial = (user?.avatarInitial != null && user!.avatarInitial != 'S')
        ? user.avatarInitial
        : (cleanName.isNotEmpty && cleanName[0].toUpperCase() != 'S' ? cleanName[0].toUpperCase() : 'K');
    final avatarColor = Color(user?.avatarColorValue ?? 0xFFA855F7);

    final allItems = ref.watch(userPlaylistsProvider);
    final downloadedSet = ref.watch(downloadedPlaylistsProvider);

    // Apply category and text filters
    final filteredItems = allItems.where((item) {
      final type = item["type"] as String? ?? "playlist";
      if (_selectedFilter == "Playlists" && type == "artist") return false;
      if (_selectedFilter == "Artists" && type != "artist") return false;
      if (_selectedFilter == "Downloaded") {
        final title = item["title"] as String? ?? "";
        if (!downloadedSet.contains(title)) return false;
      }

      if (_isSearching && _searchFilterController.text.trim().isNotEmpty) {
        final query = _searchFilterController.text.trim().toLowerCase();
        final title = (item["title"] as String).toLowerCase();
        final subtitle = (item["subtitle"] as String).toLowerCase();
        return title.contains(query) || subtitle.contains(query);
      }
      return true;
    }).toList();

    // Apply Sorting based on _sortBy
    switch (_sortBy) {
      case "Alphabetical":
        filteredItems.sort((a, b) {
          final aPinned = a["isPinned"] == true;
          final bPinned = b["isPinned"] == true;
          if (aPinned && !bPinned) return -1;
          if (!aPinned && bPinned) return 1;
          final aTitle = (a["title"] as String? ?? "").toLowerCase();
          final bTitle = (b["title"] as String? ?? "").toLowerCase();
          return aTitle.compareTo(bTitle);
        });
        break;
      case "Recently added":
        filteredItems.sort((a, b) {
          final aPinned = a["isPinned"] == true;
          final bPinned = b["isPinned"] == true;
          if (aPinned && !bPinned) return -1;
          if (!aPinned && bPinned) return 1;
          final aAdded = (a["addedAt"] as num? ?? 0);
          final bAdded = (b["addedAt"] as num? ?? 0);
          if (aAdded != bAdded) {
            return bAdded.compareTo(aAdded);
          }
          final aIndex = allItems.indexOf(a);
          final bIndex = allItems.indexOf(b);
          return bIndex.compareTo(aIndex);
        });
        break;
      case "Creator":
        filteredItems.sort((a, b) {
          final aPinned = a["isPinned"] == true;
          final bPinned = b["isPinned"] == true;
          if (aPinned && !bPinned) return -1;
          if (!aPinned && bPinned) return 1;
          final aSub = (a["subtitle"] as String? ?? "").toLowerCase();
          final bSub = (b["subtitle"] as String? ?? "").toLowerCase();
          return aSub.compareTo(bSub);
        });
        break;
      case "Recents":
      default:
        filteredItems.sort((a, b) {
          final aPinned = a["isPinned"] == true;
          final bPinned = b["isPinned"] == true;
          if (aPinned && !bPinned) return -1;
          if (!aPinned && bPinned) return 1;
          return allItems.indexOf(a).compareTo(allItems.indexOf(b));
        });
        break;
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            // Top Bar: Dynamic profile avatar, "Your Library", Search, and Add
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
                    const Text(
                      "Your Library",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Montserrat',
                        letterSpacing: -0.5,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: Icon(
                        _isSearching ? Icons.close : Icons.search,
                        color: Colors.white,
                        size: 26,
                      ),
                      onPressed: () {
                        setState(() {
                          _isSearching = !_isSearching;
                          if (!_isSearching) _searchFilterController.clear();
                        });
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.add, color: Colors.white, size: 28),
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => const CreateScreen()),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),

            // In-Library Search Box if active
            if (_isSearching)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Container(
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFF282828),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        const Icon(Icons.search, color: Colors.white54, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _searchFilterController,
                            autofocus: true,
                            style: const TextStyle(color: Colors.white, fontSize: 14),
                            decoration: const InputDecoration(
                              hintText: "Find in your library",
                              hintStyle: TextStyle(color: Colors.white54, fontSize: 14),
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.zero,
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // Horizontal Filter Pills matching live Spotify
            SliverToBoxAdapter(
              child: SizedBox(
                height: 36,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: _filters.length,
                  itemBuilder: (context, index) {
                    final filter = _filters[index];
                    final isSelected = _selectedFilter == filter;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8.0),
                      child: GestureDetector(
                        onTap: () {
                          setState(() {
                            _selectedFilter = isSelected ? 'All' : filter;
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(
                            color: isSelected ? const Color(0xFF1ED760) : const Color(0xFF282828),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            filter,
                            style: TextStyle(
                              color: isSelected ? Colors.black : Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),

            // Downloaded Storage & Queue Card when Downloaded filter active
            if (_selectedFilter == 'Downloaded')
              SliverToBoxAdapter(
                child: StreamBuilder<DownloadManagerState>(
                  stream: DownloadManagerService.instance.stateStream,
                  initialData: DownloadManagerService.instance.currentState,
                  builder: (context, snapshot) {
                    final dm = snapshot.data ?? DownloadManagerService.instance.currentState;
                    return Container(
                      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF1E3A2B), Color(0xFF14241B)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF1ED760).withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: const Color(0xFF1ED760).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(22),
                            ),
                            child: const Icon(Icons.arrow_circle_down_rounded, color: Color(0xFF1ED760), size: 26),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Offline Storage',
                                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${dm.totalCompletedCount} songs • ${DownloadManagerService.formatBytes(dm.totalStorageBytes)} downloaded',
                                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () => DownloadQueueModal.show(context),
                            style: TextButton.styleFrom(
                              backgroundColor: Colors.white12,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            ),
                            child: const Text('Manage', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),

            // Subheader: "Recents" & Grid View Toggle matching Library.png 1:1
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => _showSortModal(context),
                      child: Row(
                        children: [
                          const Icon(Icons.swap_vert, color: Colors.white, size: 18),
                          const SizedBox(width: 4),
                          Text(
                            _sortBy,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: Icon(
                        _isGridView ? Icons.view_list_rounded : Icons.grid_view_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                      onPressed: () {
                        setState(() {
                          _isGridView = !_isGridView;
                        });
                      },
                    ),
                  ],
                ),
              ),
            ),

            // Dynamic Library List or Grid
            if (!_isGridView)
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final item = filteredItems[index];
                    final String title = item["title"] as String;
                    final String rawSubtitle = item["subtitle"] as String? ?? "";
                    final bool isPinned = item["isPinned"] == true;
                    final bool isArtist = item["type"] == "artist";
                    final bool isLiked = item["isLiked"] == true || title.toLowerCase() == "liked songs";
                    final String subtitle = isLiked
                        ? "Playlist • ${user?.likedTracks.length ?? 0} ${(user?.likedTracks.length ?? 0) == 1 ? 'song' : 'songs'}"
                        : rawSubtitle.replaceAll(RegExp(r'Spotify\s*User', caseSensitive: false), 'Kairo User')
                                     .replaceAll(RegExp(r'Spotify', caseSensitive: false), 'Kairo');
                    final String imageAsset = item["image"] as String? ?? "assets/liked-tracks.jpg";

                    return _buildLibraryTile(
                      context: context,
                      isPinned: isPinned,
                      isDownloaded: downloadedSet.contains(title),
                      title: title,
                      titleColor: isLiked ? const Color(0xFF1ED760) : Colors.white,
                      subtitle: subtitle,
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(isArtist ? 32 : 4),
                        child: imageAsset.startsWith('http')
                            ? Image.network(
                                imageAsset,
                                width: 64,
                                height: 64,
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) => Container(
                                  width: 64,
                                  height: 64,
                                  color: const Color(0xFF282828),
                                  child: Icon(isArtist ? Icons.person : Icons.music_note, color: Colors.white54),
                                ),
                              )
                            : Image.asset(
                                imageAsset,
                                width: 64,
                                height: 64,
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) => Container(
                                  width: 64,
                                  height: 64,
                                  color: const Color(0xFF282828),
                                  child: Icon(isArtist ? Icons.person : Icons.music_note, color: Colors.white54),
                                ),
                              ),
                      ),
                      onTap: () {
                        if (isArtist) {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => PlaylistScreen(
                                title: title,
                                subtitle: "Artist • Kairo",
                                coverImage: imageAsset.startsWith('http') ? "assets/user-placeholder.png" : imageAsset,
                                coverUrl: imageAsset.startsWith('http') ? imageAsset : null,
                                isArtist: true,
                                artistName: title,
                              ),
                            ),
                          );
                        } else {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => PlaylistScreen(
                                title: title,
                                subtitle: subtitle,
                                coverImage: imageAsset.startsWith('http') ? "assets/liked-tracks.jpg" : imageAsset,
                                coverUrl: imageAsset.startsWith('http') ? imageAsset : null,
                                headerColor: isLiked ? const Color(0xFF450AF5) : const Color(0xFF1E3264),
                              ),
                            ),
                          );
                        }
                      },
                    );
                  },
                  childCount: filteredItems.length,
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 16.0,
                    crossAxisSpacing: 16.0,
                    childAspectRatio: 0.78,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final item = filteredItems[index];
                      final String title = item["title"] as String;
                      final String rawSubtitle = item["subtitle"] as String? ?? "";
                      final bool isArtist = item["type"] == "artist";
                      final bool isLiked = item["isLiked"] == true || title.toLowerCase() == "liked songs";
                      final String subtitle = isLiked
                          ? "Playlist • ${user?.likedTracks.length ?? 0} ${(user?.likedTracks.length ?? 0) == 1 ? 'song' : 'songs'}"
                          : rawSubtitle.replaceAll(RegExp(r'Spotify\s*User', caseSensitive: false), 'Kairo User')
                                       .replaceAll(RegExp(r'Spotify', caseSensitive: false), 'Kairo');
                      final String imageAsset = item["image"] as String? ?? "assets/liked-tracks.jpg";

                      return GestureDetector(
                        onTap: () {
                          if (isArtist) {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => PlaylistScreen(
                                  title: title,
                                  subtitle: "Artist • Kairo",
                                  coverImage: imageAsset.startsWith('http') ? "assets/user-placeholder.png" : imageAsset,
                                  coverUrl: imageAsset.startsWith('http') ? imageAsset : null,
                                  isArtist: true,
                                  artistName: title,
                                ),
                              ),
                            );
                          } else {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => PlaylistScreen(
                                  title: title,
                                  subtitle: subtitle,
                                  coverImage: imageAsset.startsWith('http') ? "assets/liked-tracks.jpg" : imageAsset,
                                  coverUrl: imageAsset.startsWith('http') ? imageAsset : null,
                                  headerColor: isLiked ? const Color(0xFF450AF5) : const Color(0xFF1E3264),
                                ),
                              ),
                            );
                          }
                        },
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(isArtist ? 80 : 8),
                              child: AspectRatio(
                                aspectRatio: 1,
                                child: imageAsset.startsWith('http')
                                    ? Image.network(
                                        imageAsset,
                                        fit: BoxFit.cover,
                                        errorBuilder: (ctx, err, stack) => Container(
                                          color: const Color(0xFF282828),
                                          child: Icon(isArtist ? Icons.person : Icons.music_note, color: Colors.white54),
                                        ),
                                      )
                                    : Image.asset(
                                        imageAsset,
                                        fit: BoxFit.cover,
                                        errorBuilder: (ctx, err, stack) => Container(
                                          color: const Color(0xFF282828),
                                          child: Icon(isArtist ? Icons.person : Icons.music_note, color: Colors.white54),
                                        ),
                                      ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              title,
                              style: TextStyle(
                                color: isLiked ? const Color(0xFF1ED760) : Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      );
                    },
                    childCount: filteredItems.length,
                  ),
                ),
              ),

            // Add Artists Suggestion Tile
            SliverToBoxAdapter(
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                leading: Container(
                  width: 64,
                  height: 64,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFF282828),
                  ),
                  child: const Center(
                    child: Icon(Icons.add, color: Colors.white, size: 30),
                  ),
                ),
                title: const Text(
                  "Add artists",
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                ),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const ChooseArtistsScreen(isAddingToLibrary: true),
                    ),
                  );
                },
              ),
            ),

            const SliverToBoxAdapter(
              child: SizedBox(height: 140),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLibraryTile({
    required BuildContext context,
    required String title,
    required String subtitle,
    required Widget leading,
    required VoidCallback onTap,
    Color titleColor = Colors.white,
    bool isPinned = false,
    bool isDownloaded = false,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
      leading: leading,
      title: Text(
        title,
        style: TextStyle(
          color: titleColor,
          fontWeight: FontWeight.bold,
          fontSize: 16,
          fontFamily: 'Montserrat',
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Row(
        children: [
          if (isPinned) ...[
            const Icon(Icons.push_pin, color: Color(0xFF1ED760), size: 14),
            const SizedBox(width: 4),
          ],
          if (isDownloaded) ...[
            const Icon(Icons.arrow_circle_down, color: Color(0xFF1ED760), size: 14),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: Text(
              subtitle,
              style: const TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      onTap: onTap,
    );
  }

  void _showSortModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.all(20.0),
              child: Text(
                "Sort by",
                style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
            ...["Recents", "Recently added", "Alphabetical", "Creator"].map((opt) => ListTile(
              title: Text(
                opt,
                style: TextStyle(
                  color: _sortBy == opt ? const Color(0xFF1ED760) : Colors.white,
                  fontWeight: _sortBy == opt ? FontWeight.bold : FontWeight.normal,
                ),
              ),
              trailing: _sortBy == opt ? const Icon(Icons.check, color: Color(0xFF1ED760)) : null,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _sortBy = opt);
                Navigator.pop(ctx);
              },
            )),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}
