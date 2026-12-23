import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme.dart';
import '../providers.dart';
import '../providers/user_session_provider.dart';
import '../services/jam_service.dart';
import '../screens/playlist_screen.dart';

class CollaborativePlaylistModal extends ConsumerStatefulWidget {
  final BuildContext? hostContext;

  const CollaborativePlaylistModal({super.key, this.hostContext});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CollaborativePlaylistModal(hostContext: context),
    );
  }

  @override
  ConsumerState<CollaborativePlaylistModal> createState() => _CollaborativePlaylistModalState();
}

class _CollaborativePlaylistModalState extends ConsumerState<CollaborativePlaylistModal> {
  final TextEditingController _nameController = TextEditingController(text: "Collaborative Mix");
  final List<Map<String, dynamic>> _collaborators = [];
  final TextEditingController _friendInputController = TextEditingController();
  Timer? _searchDebounce;
  List<Map<String, dynamic>> _searchResults = [];
  bool _isSearching = false;
  bool _isCreating = false;
  late final String _collabId;

  @override
  void initState() {
    super.initState();
    _collabId = "COL-${DateTime.now().millisecondsSinceEpoch % 100000}";
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _nameController.dispose();
    _friendInputController.dispose();
    super.dispose();
  }

  void _onSearchUser(String query) {
    _searchDebounce?.cancel();
    final clean = query.trim();
    if (clean.isEmpty) {
      setState(() {
        _searchResults = [];
        _isSearching = false;
      });
      return;
    }
    setState(() => _isSearching = true);
    _searchDebounce = Timer(const Duration(milliseconds: 300), () async {
      final results = await JamService.instance.searchRegisteredUsers(clean);
      if (mounted) {
        setState(() {
          _searchResults = results;
          _isSearching = false;
        });
      }
    });
  }

  void _addCollaborator(Map<String, dynamic> user) {
    final name = user['name'] as String? ?? 'Friend';
    final phone = user['phone_number'] as String? ?? '';
    final id = user['id']?.toString() ?? name;
    final color = Color(user['avatar_color'] as int? ?? 0xFF509BF5);

    if (_collaborators.any((c) => c['id'] == id)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$name is already added!')),
      );
      return;
    }

    setState(() {
      _collaborators.add({
        'id': id,
        'name': name,
        'phone': phone,
        'color': color,
      });
      _friendInputController.clear();
      _searchResults = [];
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Added $name as collaborator!'),
        backgroundColor: const Color(0xFF1ED760),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  void _createCollaborativePlaylist() async {
    final title = _nameController.text.trim().isNotEmpty ? _nameController.text.trim() : "Collaborative Playlist";
    final user = ref.read(currentUserProvider).value;
    final userName = AppTheme.sanitizeDisplayName(user?.name, fallback: "You");
    final parentCtx = (widget.hostContext != null && widget.hostContext!.mounted)
        ? widget.hostContext!
        : Navigator.of(context, rootNavigator: true).context;
    final container = ProviderScope.containerOf(parentCtx);

    setState(() => _isCreating = true);

    await container.read(userPlaylistsProvider.notifier).addPlaylist(
      title,
      type: "collaborative",
      image: "assets/covers/gym_hindi.jpg",
      userName: userName,
    );

    await container.read(currentUserProvider.notifier).savePlaylistTracks(title, []);

    if (!mounted) return;
    Navigator.pop(context);

    final memberNames = [
      userName,
      ..._collaborators.map((c) => (c['name'] as String? ?? 'Friend').split(' ').first),
    ].join(', ');
    final memberCount = _collaborators.length + 1;

    if (parentCtx.mounted) {
      ScaffoldMessenger.maybeOf(parentCtx)?.showSnackBar(
        SnackBar(
          content: Text('Collaborative playlist "$title" created with $memberCount ${memberCount == 1 ? "member" : "members"}!'),
          backgroundColor: const Color(0xFF1ED760),
          duration: const Duration(seconds: 2),
        ),
      );

      Navigator.push(
        parentCtx,
        MaterialPageRoute(
          builder: (_) => PlaylistScreen(
            title: title,
            subtitle: "Collaborative • $memberCount ${memberCount == 1 ? 'member' : 'members'} ($memberNames)",
            coverImage: "assets/covers/gym_hindi.jpg",
            headerColor: const Color(0xFF1565C0),
            initialTracks: const [],
          ),
        ),
      );
    }
  }

  void _shareCollabLink() {
    final link = "https://kairo.app/collab/join?id=$_collabId";
    Clipboard.setData(ClipboardData(text: link));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text("Invite link copied: $link"),
        backgroundColor: const Color(0xFF1ED760),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _shareViaWhatsApp() async {
    final msg = Uri.encodeComponent(
      "Join my Collaborative Playlist on Kairo Music! Add and curate songs together in real-time:\n"
      "Link: https://kairo.app/collab/join?id=$_collabId",
    );
    final url = Uri.parse("https://wa.me/?text=$msg");
    try {
      if (await canLaunchUrl(url)) {
        await launchUrl(url, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider).value;
    final myName = user?.name ?? "You";
    final myColor = Color(user?.avatarColorValue ?? 0xFF1ED760);

    return Container(
      height: MediaQuery.of(context).size.height * 0.88,
      decoration: const BoxDecoration(
        color: Color(0xFF121212),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFF535353),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 10),
                  Center(
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: const BoxDecoration(
                        color: Color(0xFF1565C0),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.group_add_rounded, color: Colors.white, size: 32),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Center(
                    child: Text(
                      "Create Collaborative Playlist",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Montserrat',
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Center(
                    child: Text(
                      "Invite friends to add, remove, and curate songs together in one playlist.",
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFFB3B3B3), fontSize: 13, height: 1.35),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Playlist Name Field
                  const Text("PLAYLIST NAME", style: TextStyle(color: Color(0xFF888888), fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1.0)),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF242424),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white10),
                    ),
                    child: TextField(
                      controller: _nameController,
                      style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                      decoration: const InputDecoration(
                        contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Collaborators List
                  Row(
                    children: [
                      const Text("COLLABORATORS", style: TextStyle(color: Color(0xFF888888), fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1.0)),
                      const Spacer(),
                      Text("${_collaborators.length + 1} members", style: const TextStyle(color: Color(0xFF1ED760), fontSize: 11, fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Creator Member Tile (Only the real user)
                  _buildMemberRow("$myName (Creator)", isOwner: true, color: myColor),
                  ..._collaborators.map((c) => _buildMemberRow(
                        c['name'] as String,
                        subtitle: c['phone'] as String?,
                        color: c['color'] as Color? ?? const Color(0xFF509BF5),
                        onRemove: () => setState(() => _collaborators.remove(c)),
                      )),

                  const SizedBox(height: 12),

                  // Search Real Registered Friends Input
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFF181818),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.white10),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.person_search, color: Color(0xFF1ED760), size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _friendInputController,
                            style: const TextStyle(color: Colors.white, fontSize: 13),
                            decoration: const InputDecoration(
                              hintText: "Search friend by name or mobile number...",
                              hintStyle: TextStyle(color: Colors.white38, fontSize: 12),
                              border: InputBorder.none,
                            ),
                            onChanged: _onSearchUser,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Real Search Results Dropdown
                  if (_isSearching) ...[
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Center(child: CircularProgressIndicator(color: Color(0xFF1ED760), strokeWidth: 2)),
                    ),
                  ] else if (_searchResults.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E1E1E),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Column(
                        children: _searchResults.map((u) {
                          final name = u['name'] as String? ?? 'User';
                          final phone = u['phone_number'] as String? ?? '';
                          final colorVal = u['avatar_color'] as int? ?? 0xFF1ED760;

                          return ListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                            leading: CircleAvatar(
                              radius: 16,
                              backgroundColor: Color(colorVal),
                              child: Text(AppTheme.safeInitial(name), style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 12)),
                            ),
                            title: Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                            subtitle: phone.isNotEmpty ? Text(phone, style: const TextStyle(color: Colors.white54, fontSize: 11)) : null,
                            trailing: const Icon(Icons.add_circle, color: Color(0xFF1ED760), size: 22),
                            onTap: () => _addCollaborator(u),
                          );
                        }).toList(),
                      ),
                    ),
                  ],

                  const SizedBox(height: 24),

                  // Primary Create Button
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1ED760),
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                        elevation: 0,
                      ),
                      onPressed: _isCreating ? null : _createCollaborativePlaylist,
                      child: _isCreating
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.black, strokeWidth: 2))
                          : const Text("CREATE COLLABORATIVE PLAYLIST", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Share Real Invite Links
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Colors.white24),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                          ),
                          icon: const Icon(Icons.link, color: Colors.white70, size: 16),
                          label: const Text("Copy Invite", style: TextStyle(color: Colors.white, fontSize: 12)),
                          onPressed: _shareCollabLink,
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFF25D366)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                        ),
                        icon: const Icon(Icons.chat_bubble_outline, color: Color(0xFF25D366), size: 16),
                        label: const Text("WhatsApp", style: TextStyle(color: Colors.white, fontSize: 12)),
                        onPressed: _shareViaWhatsApp,
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMemberRow(String name, {String? subtitle, bool isOwner = false, Color color = const Color(0xFF509BF5), VoidCallback? onRemove}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF242424),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color),
            child: Center(
              child: Text(AppTheme.safeInitial(name), style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 14)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                ),
                if (subtitle != null && subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    style: const TextStyle(color: Colors.white38, fontSize: 11),
                  ),
              ],
            ),
          ),
          if (isOwner)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: const Color(0xFF1ED760).withValues(alpha: 0.2), borderRadius: BorderRadius.circular(4)),
              child: const Text("CREATOR", style: TextStyle(color: Color(0xFF1ED760), fontSize: 9, fontWeight: FontWeight.bold)),
            )
          else if (onRemove != null)
            IconButton(
              icon: const Icon(Icons.close, color: Colors.white38, size: 18),
              onPressed: onRemove,
            ),
        ],
      ),
    );
  }
}
