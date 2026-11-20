import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/audio_player_service.dart';

class SongShareModal extends StatelessWidget {
  final TrackMetadata track;

  const SongShareModal({super.key, required this.track});

  static Future<void> show(BuildContext context, TrackMetadata track) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (context) => SongShareModal(track: track),
    );
  }

  Widget _buildPlaceholder() {
    return Container(
      color: const Color(0xFF282828),
      child: const Center(
        child: Icon(Icons.music_note, color: Colors.white54, size: 64),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shareUrl = "https://kairo.app/track/${track.title.toLowerCase().replaceAll(' ', '_')}";

    return Container(
      height: MediaQuery.of(context).size.height * 0.90,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF5A141A), // Red-amber gradient matching Song Share.png
            Color(0xFF28070B),
            Color(0xFF121212),
          ],
          stops: [0.0, 0.45, 1.0],
        ),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            // Top Bar: 'X' on left, 'Share' centered
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white, size: 28),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const Expanded(
                    child: Center(
                      child: Text(
                        "Share",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Montserrat',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 48), // Balance close button
                ],
              ),
            ),

            const Spacer(flex: 1),

            // Square Artwork Preview
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 60.0),
              child: AspectRatio(
                aspectRatio: 1,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: (track.artworkUrl != null && track.artworkUrl!.isNotEmpty)
                      ? Image.network(
                          track.artworkUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) => (track.assetArtwork != null)
                              ? Image.asset(track.assetArtwork!, fit: BoxFit.cover, errorBuilder: (c, e, s) => _buildPlaceholder())
                              : _buildPlaceholder(),
                        )
                      : (track.assetArtwork != null)
                          ? Image.asset(track.assetArtwork!, fit: BoxFit.cover, errorBuilder: (c, e, s) => _buildPlaceholder())
                          : _buildPlaceholder(),
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Track Title & Artist
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32.0),
              child: Column(
                children: [
                  Text(
                    track.title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Montserrat',
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    track.artist,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 15,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),

            const Spacer(flex: 2),

            // Share Target Icons Row matching Song Share.png
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  // 1. Copy Link
                  _buildShareTarget(
                    icon: Icons.link,
                    label: "Copy Link",
                    backgroundColor: Colors.white,
                    iconColor: Colors.black,
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: shareUrl));
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text("Link copied to clipboard!"),
                          duration: Duration(seconds: 2),
                        ),
                      );
                    },
                  ),

                  // 2. WhatsApp
                  _buildShareTarget(
                    icon: Icons.chat,
                    label: "WhatsApp",
                    backgroundColor: const Color(0xFF25D366),
                    iconColor: Colors.white,
                    onTap: () async {
                      final uri = Uri.parse("whatsapp://send?text=${Uri.encodeComponent('Listen to ${track.title} on Kairo: $shareUrl')}");
                      if (await canLaunchUrl(uri)) {
                        await launchUrl(uri);
                      } else {
                        Clipboard.setData(ClipboardData(text: shareUrl));
                        if (context.mounted) {
                          Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text("WhatsApp not installed. Link copied to clipboard!")),
                          );
                        }
                      }
                    },
                  ),

                  // 3. Twitter / X
                  _buildShareTarget(
                    icon: Icons.alternate_email,
                    label: "Twitter",
                    backgroundColor: const Color(0xFF1DA1F2),
                    iconColor: Colors.white,
                    onTap: () async {
                      final uri = Uri.parse("https://twitter.com/intent/tweet?text=${Uri.encodeComponent('Listening to ${track.title} by ${track.artist} on Kairo! $shareUrl')}");
                      await launchUrl(uri, mode: LaunchMode.externalApplication);
                    },
                  ),

                  // 4. Messages (SMS)
                  _buildShareTarget(
                    icon: Icons.sms,
                    label: "Messages",
                    backgroundColor: const Color(0xFF4CAF50),
                    iconColor: Colors.white,
                    onTap: () async {
                      final uri = Uri.parse("sms:?body=${Uri.encodeComponent('Listen to ${track.title}: $shareUrl')}");
                      if (await canLaunchUrl(uri)) {
                        await launchUrl(uri);
                      }
                    },
                  ),

                  // 5. More (Native Share)
                  _buildShareTarget(
                    icon: Icons.more_horiz,
                    label: "More",
                    backgroundColor: const Color(0xFF333333),
                    iconColor: Colors.white,
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: "$shareUrl\n${track.title} - ${track.artist}"));
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text("Shared ${track.title} to system clipboard!")),
                      );
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildShareTarget({
    required IconData icon,
    required String label,
    required Color backgroundColor,
    required Color iconColor,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: backgroundColor,
            ),
            child: Icon(icon, color: iconColor, size: 26),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
