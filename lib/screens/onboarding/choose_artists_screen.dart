import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers.dart';
import '../../providers/user_session_provider.dart';
import 'choose_podcasts_screen.dart';

class ChooseArtistsScreen extends ConsumerStatefulWidget {
  final String email;
  final String password;
  final String gender;
  final String name;
  final String phoneNumber;
  final bool isAddingToLibrary;

  const ChooseArtistsScreen({
    super.key,
    this.email = '',
    this.password = '',
    this.gender = 'Prefer not to say',
    this.name = '',
    this.phoneNumber = '',
    this.isAddingToLibrary = false,
  });

  @override
  ConsumerState<ChooseArtistsScreen> createState() => _ChooseArtistsScreenState();
}

class _ChooseArtistsScreenState extends ConsumerState<ChooseArtistsScreen> {
  final Set<String> _selectedArtists = {};
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  bool _isLoading = false;

  void _goToPodcasts() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ChoosePodcastsScreen(
          email: widget.email,
          password: widget.password,
          gender: widget.gender,
          name: widget.name,
          phoneNumber: widget.phoneNumber,
          favoriteArtists: _selectedArtists.toList(),
        ),
      ),
    );
  }

  void _finishOnboarding() async {
    setState(() => _isLoading = true);
    await ref.read(currentUserProvider.notifier).signUp(
      name: widget.name,
      email: widget.email,
      password: widget.password,
      gender: widget.gender,
      phoneNumber: widget.phoneNumber,
      favoriteArtists: _selectedArtists.toList(),
      favoritePodcasts: const [],
    );

    if (mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  void _addArtistsToLibrary() {
    for (final artistName in _selectedArtists) {
      final match = _allArtists.firstWhere(
        (a) => a["name"] == artistName,
        orElse: () => {"name": artistName, "image": "assets/user-placeholder.png"},
      );
      ref.read(userPlaylistsProvider.notifier).addArtist(
        artistName,
        match["image"] ?? "assets/user-placeholder.png",
      );
    }
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text("Added ${_selectedArtists.length} artist${_selectedArtists.length == 1 ? '' : 's'} to your library"),
        backgroundColor: const Color(0xFF1ED760),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  final List<Map<String, String>> _allArtists = const [
    {"name": "Arijit Singh", "image": "assets/covers/artist_arijitsingh.png"},
    {"name": "Badshah", "image": "assets/covers/artist_badshah.png"},
    {"name": "B Praak", "image": "assets/covers/artist_bpraak.png"},
    {"name": "Neha Kakkar", "image": "assets/covers/artist_nehakakkar.png"},
    {"name": "Diljit Dosanjh", "image": "https://c.saavncdn.com/artists/Diljit_Dosanjh_005_20231025073054_500x500.jpg"},
    {"name": "Sidhu Moose Wala", "image": "https://c.saavncdn.com/artists/Sidhu_Moose_Wala_004_20250617183705_500x500.jpg"},
    {"name": "The Weeknd", "image": "https://c.saavncdn.com/artists/The_Weeknd_002_20241003071400_500x500.jpg"},
    {"name": "Drake", "image": "https://c.saavncdn.com/artists/Drake_006_20260520062317_500x500.jpg"},
    {"name": "Taylor Swift", "image": "https://c.saavncdn.com/artists/Taylor_Swift_003_20200226074119_500x500.jpg"},
    {"name": "Billie Eilish", "image": "https://c.saavncdn.com/artists/Billie_Eilish_20190211151539_500x500.jpg"},
    {"name": "Travis Scott", "image": "https://c.saavncdn.com/artists/Travis_Scott_20190823072138_500x500.jpg"},
    {"name": "Karan Aujla", "image": "https://c.saavncdn.com/artists/Karan_Aujla_005_20260925061936_500x500.jpg"},
    {"name": "Shreya Ghoshal", "image": "https://c.saavncdn.com/artists/Shreya_Ghoshal_007_20241101074144_500x500.jpg"},
    {"name": "AP Dhillon", "image": "https://c.saavncdn.com/artists/AP_Dhillon_004_20251023102150_500x500.jpg"},
    {"name": "Post Malone", "image": "https://c.saavncdn.com/artists/Post_Malone_004_20190911070147_500x500.jpg"},
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _allArtists.where((a) {
      if (_searchQuery.isEmpty) return true;
      return a["name"]!.toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();

    final canContinue = widget.isAddingToLibrary ? _selectedArtists.isNotEmpty : _selectedArtists.length >= 3;

    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white, size: 24),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          if (!widget.isAddingToLibrary && canContinue) ...[
            TextButton(
              onPressed: _isLoading ? null : _finishOnboarding,
              child: const Text(
                "Done",
                style: TextStyle(color: Colors.white70, fontSize: 14),
              ),
            ),
            TextButton(
              onPressed: _isLoading ? null : _goToPodcasts,
              child: const Text(
                "Next",
                style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ],
      ),
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Headline matching Choose Artists.png
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20.0),
                  child: Text(
                    widget.isAddingToLibrary
                        ? "Choose artists you like."
                        : "Choose 3 or more artists you like.",
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      fontFamily: 'Montserrat',
                      letterSpacing: -0.5,
                      height: 1.2,
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Search Bar matching UI Kit
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20.0),
                  child: Container(
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: TextField(
                      controller: _searchController,
                      style: const TextStyle(color: Colors.black, fontSize: 15, fontWeight: FontWeight.w500),
                      onChanged: (val) => setState(() => _searchQuery = val.trim()),
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search, color: Colors.black54, size: 22),
                        hintText: "Search",
                        hintStyle: TextStyle(color: Colors.black54, fontSize: 15),
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(vertical: 11),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Counter label
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20.0),
                  child: Text(
                    widget.isAddingToLibrary
                        ? (_selectedArtists.isEmpty
                            ? "Tap artists to select"
                            : "${_selectedArtists.length} selected")
                        : (canContinue
                            ? "Selected (${_selectedArtists.length})"
                            : "Select ${3 - _selectedArtists.length} more"),
                    style: TextStyle(
                      color: canContinue ? const Color(0xFF1ED760) : Colors.white60,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),

                const SizedBox(height: 8),

                // 3-Column Artists Grid matching Choose Artists.png
                Expanded(
                  child: GridView.builder(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 20,
                      childAspectRatio: 0.82,
                    ),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final item = filtered[index];
                      final name = item["name"]!;
                      final image = item["image"]!;
                      final isSelected = _selectedArtists.contains(name);

                      return GestureDetector(
                        onTap: () {
                          setState(() {
                            if (isSelected) {
                              _selectedArtists.remove(name);
                            } else {
                              _selectedArtists.add(name);
                            }
                          });
                        },
                        child: Column(
                          children: [
                            Stack(
                              children: [
                                Container(
                                  width: 86,
                                  height: 86,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: isSelected
                                        ? Border.all(color: const Color(0xFF1ED760), width: 3)
                                        : null,
                                  ),
                                  child: ClipOval(
                                    child: image.startsWith('http')
                                        ? Image.network(
                                            image,
                                            fit: BoxFit.cover,
                                            errorBuilder: (ctx, err, stack) => Container(
                                              color: const Color(0xFF282828),
                                              child: Center(
                                                child: Text(
                                                  name.isNotEmpty ? name[0] : '?',
                                                  style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
                                                ),
                                              ),
                                            ),
                                          )
                                        : Image.asset(
                                            image,
                                            fit: BoxFit.cover,
                                            errorBuilder: (ctx, err, stack) => Container(
                                              color: const Color(0xFF282828),
                                              child: Center(
                                                child: Text(
                                                  name.isNotEmpty ? name[0] : '?',
                                                  style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
                                                ),
                                              ),
                                            ),
                                          ),
                                  ),
                                ),
                                if (isSelected)
                                  Positioned(
                                    right: 2,
                                    bottom: 2,
                                    child: Container(
                                      width: 26,
                                      height: 26,
                                      decoration: const BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Color(0xFF1ED760),
                                      ),
                                      child: const Icon(
                                        Icons.check,
                                        color: Colors.black,
                                        size: 18,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              name,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isSelected ? Colors.white : Colors.white70,
                                fontSize: 12,
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),

            // Floating "Done" / "Add Artists" Pill Button
            if (canContinue)
              Positioned(
                left: 0,
                right: 0,
                bottom: 24,
                child: Center(
                  child: SizedBox(
                    width: widget.isAddingToLibrary ? 170 : 140,
                    height: 48,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.black,
                        elevation: 8,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                      onPressed: _isLoading
                          ? null
                          : (widget.isAddingToLibrary ? _addArtistsToLibrary : _goToPodcasts),
                      child: _isLoading
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(color: Colors.black, strokeWidth: 2.5),
                            )
                          : Text(
                              widget.isAddingToLibrary
                                  ? (_selectedArtists.length == 1 ? "Add 1 Artist" : "Add (${_selectedArtists.length})")
                                  : "Next",
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
