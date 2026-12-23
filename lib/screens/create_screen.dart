import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../theme.dart';
import '../providers.dart';
import '../providers/user_session_provider.dart';
import '../services/jam_service.dart';
import '../services/subscription_service.dart';
import '../widgets/blend_create_modal.dart';
import '../widgets/collaborative_playlist_modal.dart';
import '../widgets/jam_session_modal.dart';
import '../widgets/kairo_ui.dart';
import 'playlist_screen.dart';

class CreateScreen extends ConsumerWidget {
  const CreateScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          "Create",
          style: TextStyle(
            color: Colors.white,
            fontSize: 24,
            fontWeight: FontWeight.bold,
            fontFamily: 'Montserrat',
          ),
        ),
        centerTitle: false,
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 160.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 12),
            // 1. Playlist
            _buildCreateOption(
              context,
              icon: Icons.music_note,
              title: "Playlist",
              subtitle: "Create a playlist with songs or episodes",
              color: const Color(0xFF2E7D32),
              onTap: () => _showCreatePlaylistDialog(context, ref),
            ),
            const SizedBox(height: 18),

            // 2. Collaborative Playlist
            _buildCreateOption(
              context,
              icon: Icons.group_add_outlined,
              title: "Collaborative playlist",
              subtitle: "Create a playlist together with friends",
              color: const Color(0xFF1565C0),
              onTap: () => _openCollaborativeDialog(context, ref),
            ),
            const SizedBox(height: 18),

            // 3. Blend
            _buildCreateOption(
              context,
              icon: Icons.people_alt_outlined,
              title: "Blend",
              subtitle: "Combine your friends’ tastes into a playlist",
              color: const Color(0xFF7B1FA2),
              onTap: () => _openBlendScreen(context, ref),
            ),
            const SizedBox(height: 18),

            // 4. Jam
            _buildCreateOption(
              context,
              icon: Icons.speaker_group_outlined,
              title: "Jam",
              subtitle: "Listen together with friends in real-time",
              color: const Color(0xFF00897B),
              onTap: () => _openJamScreen(context, ref),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCreateOption(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return PressableScale(
      enableHaptic: true,
      pressedScale: 0.97,
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8.0),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.25),
                shape: BoxShape.circle,
                border: Border.all(color: color, width: 1.5),
              ),
              child: Icon(icon, color: Colors.white, size: 26),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Montserrat',
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.white38),
          ],
        ),
      ),
    );
  }

  // 1. Interactive Create Playlist Dialog
  void _showCreatePlaylistDialog(BuildContext context, WidgetRef ref) {
    final controller = TextEditingController(text: "My Playlist #${DateTime.now().second % 10 + 1}");

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          decoration: const BoxDecoration(
            color: Color(0xFF1E1E1E),
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                "Give your playlist a name.",
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'Montserrat',
                ),
              ),
              const SizedBox(height: 28),
              TextField(
                controller: controller,
                autofocus: true,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  fontFamily: 'Montserrat',
                ),
                decoration: const InputDecoration(
                  enabledBorder: UnderlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF1ED760), width: 2),
                  ),
                  focusedBorder: UnderlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF1ED760), width: 2.5),
                  ),
                ),
              ),
              const SizedBox(height: 36),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text(
                      "Cancel",
                      style: TextStyle(color: Colors.white70, fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1ED760),
                      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    onPressed: () async {
                      final raw = controller.text.trim();
                      final name = raw.isNotEmpty ? raw : "My Playlist";
                      final user = ref.read(currentUserProvider).value;
                      final cleanName = AppTheme.sanitizeDisplayName(user?.name, fallback: "Kairo User");
                      final container = ProviderScope.containerOf(context);
                      Navigator.pop(ctx);
                      await container.read(userPlaylistsProvider.notifier).addPlaylist(name, type: "playlist", userName: cleanName);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Created playlist "$name" in Your Library!')),
                      );
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PlaylistScreen(
                            title: name,
                            subtitle: "$cleanName • 0 songs",
                            coverImage: "assets/covers/gym_hindi.jpg",
                            headerColor: const Color(0xFF1E3264),
                            initialTracks: const [],
                          ),
                        ),
                      );
                    },
                    child: const Text(
                      "Create",
                      style: TextStyle(color: Colors.black, fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    ).whenComplete(controller.dispose);
  }

  // 2. Interactive Collaborative Playlist Flow
  void _openCollaborativeDialog(BuildContext context, WidgetRef ref) {
    CollaborativePlaylistModal.show(context);
  }

  // 3. Interactive Blend Flow
  void _openBlendScreen(BuildContext context, WidgetRef ref) {
    BlendCreateModal.show(context);
  }

  // 4. Interactive Jam Flow (Start or Join)
  void _openJamScreen(BuildContext context, WidgetRef ref) async {
    final jamService = JamService.instance;
    if (jamService.isInJam) {
      JamSessionModal.show(context);
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        decoration: const BoxDecoration(
          color: Color(0xFF1E1E1E),
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              "Kairo Jam",
              style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold, fontFamily: 'Montserrat'),
            ),
            const SizedBox(height: 6),
            const Text(
              "Listen together in real time. Choose how you want to jam:",
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
            const SizedBox(height: 20),

            // Option 1: Start a Jam
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                width: 46,
                height: 46,
                decoration: const BoxDecoration(color: Color(0xFF1ED760), shape: BoxShape.circle),
                child: const Icon(Icons.add_to_queue_rounded, color: Colors.black, size: 24),
              ),
              title: const Text("Start a Jam", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
              subtitle: const Text("Create a new live session and invite friends", style: TextStyle(color: Colors.white54, fontSize: 12)),
              trailing: const Icon(Icons.chevron_right, color: Colors.white38),
              onTap: () async {
                Navigator.pop(ctx);
                final user = ref.read(currentUserProvider).value;
                final devId = await SubscriptionService.instance.getDeviceId();
                final currentTrack = ref.read(currentTrackProvider);
                Map<String, dynamic>? initialTrack;
                if (currentTrack != null) {
                  initialTrack = {
                    'id': 'init-${DateTime.now().millisecondsSinceEpoch}',
                    'title': currentTrack.title,
                    'artist': currentTrack.artist,
                    'artworkUrl': currentTrack.artworkUrl ?? '',
                    'audioUrl': currentTrack.directStreamUrl ?? currentTrack.previewUrl,
                  };
                }
                await jamService.startJam(
                  hostName: AppTheme.sanitizeDisplayName(user?.name, fallback: "You"),
                  hostDeviceId: devId,
                  hostPhone: user?.phoneNumber,
                  initialTrack: initialTrack,
                );
                if (context.mounted) {
                  JamSessionModal.show(context);
                }
              },
            ),
            const Divider(color: Colors.white10, height: 24),

            // Option 2: Join a Jam
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: Colors.white10,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white24),
                ),
                child: const Icon(Icons.qr_code_scanner_rounded, color: Color(0xFF1ED760), size: 24),
              ),
              title: const Text("Join a Jam", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
              subtitle: const Text("Enter a 4-digit code to join a friend's Jam", style: TextStyle(color: Colors.white54, fontSize: 12)),
              trailing: const Icon(Icons.chevron_right, color: Colors.white38),
              onTap: () {
                final container = ProviderScope.containerOf(context);
                Navigator.pop(ctx);
                JamSessionModal.showJoinDialog(context, null, container);
              },
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}
