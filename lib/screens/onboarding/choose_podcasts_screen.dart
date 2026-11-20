import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/user_session_provider.dart';

class ChoosePodcastsScreen extends ConsumerStatefulWidget {
  final String email;
  final String password;
  final String gender;
  final String name;
  final String phoneNumber;
  final List<String> favoriteArtists;

  const ChoosePodcastsScreen({
    super.key,
    required this.email,
    required this.password,
    required this.gender,
    required this.name,
    this.phoneNumber = '',
    required this.favoriteArtists,
  });

  @override
  ConsumerState<ChoosePodcastsScreen> createState() => _ChoosePodcastsScreenState();
}

class _ChoosePodcastsScreenState extends ConsumerState<ChoosePodcastsScreen> {
  final Set<String> _selectedPodcasts = {};
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  bool _isLoading = false;

  final List<Map<String, String>> _allPodcasts = const [
    {
      "title": "The Ranveer Show",
      "creator": "BeerBiceps",
      "image": "https://is1-ssl.mzstatic.com/image/thumb/Podcasts116/v4/58/6e/a9/586ea984-3bf8-302e-a8fd-2e7b002044d2/mza_2944927475341717105.jpg/600x600bb.jpg",
    },
    {
      "title": "The Joe Rogan Experience",
      "creator": "Joe Rogan",
      "image": "https://is1-ssl.mzstatic.com/image/thumb/Podcasts211/v4/99/3c/55/993c558f-e880-6420-58ca-bd7a98b68322/mza_13198802302810718434.jpg/600x600bb.jpg",
    },
    {
      "title": "Huberman Lab",
      "creator": "Scicomm Media",
      "image": "https://is1-ssl.mzstatic.com/image/thumb/Podcasts221/v4/9a/d3/19/9ad31912-0b5a-a16e-2d7c-9fd074698b9c/mza_8994222203629500925.jpg/600x600bb.jpg",
    },
    {
      "title": "Finshots Daily",
      "creator": "Finshots",
      "image": "https://is1-ssl.mzstatic.com/image/thumb/Podcasts114/v4/b5/e4/39/b5e4395d-3334-30aa-dc4a-afa27464c041/mza_4139100016695234083.jpg/600x600bb.jpg",
    },
    {
      "title": "Lex Fridman Podcast",
      "creator": "Lex Fridman",
      "image": "https://is1-ssl.mzstatic.com/image/thumb/Podcasts211/v4/ea/42/d7/ea42d7b1-8d4e-dd97-da5d-c508756550ca/mza_16782152345430036863.jpg/600x600bb.jpg",
    },
    {
      "title": "On Purpose with Jay Shetty",
      "creator": "iHeartPodcasts",
      "image": "https://is1-ssl.mzstatic.com/image/thumb/Podcasts211/v4/ce/28/ed/ce28ed58-1943-22fe-c13c-a022c296bfd9/mza_9074901717975655208.jpg/600x600bb.jpg",
    },
    {
      "title": "TED Talks Daily",
      "creator": "TED",
      "image": "https://is1-ssl.mzstatic.com/image/thumb/Podcasts116/v4/2e/cf/99/2ecf996f-71f7-604f-b0a0-43116b9d6619/mza_10257768296573848480.png/600x600bb.jpg",
    },
    {
      "title": "WTF is with Nikhil Kamath",
      "creator": "Nikhil Kamath",
      "image": "https://is1-ssl.mzstatic.com/image/thumb/Podcasts221/v4/e9/bf/52/e9bf5260-23d2-c17f-4ccc-53bfff1fcbc6/mza_14068779774742314751.jpeg/600x600bb.jpg",
    },
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _finishOnboarding() async {
    setState(() => _isLoading = true);
    await ref.read(currentUserProvider.notifier).signUp(
      name: widget.name,
      email: widget.email,
      password: widget.password,
      gender: widget.gender,
      phoneNumber: widget.phoneNumber,
      favoriteArtists: widget.favoriteArtists,
      favoritePodcasts: _selectedPodcasts.toList(),
    );

    if (mounted) {
      // Pop all the way back to root
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _allPodcasts.where((p) {
      if (_searchQuery.isEmpty) return true;
      return p["title"]!.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          p["creator"]!.toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();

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
          TextButton(
            onPressed: _isLoading ? null : _finishOnboarding,
            child: const Text(
              "Done",
              style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Headline matching Chose Podcasts.png
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20.0),
                  child: Text(
                    "Now choose some podcasts.",
                    style: TextStyle(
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

                // Search Bar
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

                // Podcast items list
                Expanded(
                  child: ListView.builder(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final item = filtered[index];
                      final title = item["title"]!;
                      final creator = item["creator"]!;
                      final image = item["image"]!;
                      final isSelected = _selectedPodcasts.contains(title);

                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E1E1E),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: image.startsWith('http')
                                ? Image.network(
                                    image,
                                    width: 52,
                                    height: 52,
                                    fit: BoxFit.cover,
                                    errorBuilder: (ctx, err, stack) => Container(
                                      width: 52,
                                      height: 52,
                                      color: const Color(0xFF282828),
                                      child: const Icon(Icons.podcasts, color: Colors.white54, size: 24),
                                    ),
                                  )
                                : Image.asset(
                                    image,
                                    width: 52,
                                    height: 52,
                                    fit: BoxFit.cover,
                                    errorBuilder: (ctx, err, stack) => Container(
                                      width: 52,
                                      height: 52,
                                      color: const Color(0xFF282828),
                                      child: const Icon(Icons.podcasts, color: Colors.white54, size: 24),
                                    ),
                                  ),
                          ),
                          title: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          subtitle: Text(
                            creator,
                            maxLines: 1,
                            style: const TextStyle(
                              color: Colors.white60,
                              fontSize: 13,
                            ),
                          ),
                          trailing: IconButton(
                            icon: Icon(
                              isSelected ? Icons.check_circle : Icons.add_circle_outline,
                              color: isSelected ? const Color(0xFF1ED760) : Colors.white60,
                              size: 28,
                            ),
                            onPressed: () {
                              setState(() {
                                if (isSelected) {
                                  _selectedPodcasts.remove(title);
                                } else {
                                  _selectedPodcasts.add(title);
                                }
                              });
                            },
                          ),
                          onTap: () {
                            setState(() {
                              if (isSelected) {
                                _selectedPodcasts.remove(title);
                              } else {
                                _selectedPodcasts.add(title);
                              }
                            });
                          },
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),

            // Floating "Done" Pill Button
            Positioned(
              left: 0,
              right: 0,
              bottom: 24,
              child: Center(
                child: SizedBox(
                  width: 140,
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
                    onPressed: _isLoading ? null : _finishOnboarding,
                    child: _isLoading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(color: Colors.black, strokeWidth: 2.5),
                          )
                        : const Text(
                            "Done",
                            style: TextStyle(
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
