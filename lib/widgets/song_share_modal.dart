import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/audio_player_service.dart';
import '../services/palette_service.dart';
import 'kairo_ui.dart';

class SongShareModal extends ConsumerWidget {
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shareUrl = "https://kairo.app/track/${Uri.encodeComponent(track.title)}";
    final paletteAsync = ref.watch(trackPaletteProvider(track));
    final topColor = paletteAsync.value?.gradientTop ?? const Color(0xFF5A141A);

    return Container(
      height: MediaQuery.of(context).size.height * 0.90,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            topColor,
            Color.lerp(topColor, Colors.black, 0.55)!,
            const Color(0xFF121212),
          ],
          stops: const [0.0, 0.45, 1.0],
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        child: Column(
          children: [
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
                  const SizedBox(width: 48),
                ],
              ),
            ),

            const Spacer(flex: 1),

            // Square Artwork Preview with soft depth matching Song Share.png
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 64.0),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = constraints.maxWidth;
                  return Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.45),
                          blurRadius: 20,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: KairoArtworkImage(
                      networkUrl: track.artworkUrl,
                      assetPath: track.assetArtwork,
                      width: size,
                      height: size,
                      borderRadius: BorderRadius.circular(12),
                    ),
                  );
                },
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
                    style: const TextStyle(color: Colors.white70, fontSize: 15),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),

            const Spacer(flex: 2),

            // Two-row breathable Share Targets Grid matching Song Share.png
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
              child: Wrap(
                spacing: 26,
                runSpacing: 18,
                alignment: WrapAlignment.start,
                children: [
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
                  _buildShareTarget(
                    icon: Icons.chat,
                    label: "WhatsApp",
                    backgroundColor: const Color(0xFF25D366),
                    iconColor: Colors.white,
                    onTap: () async {
                      final uri = Uri.parse(
                        "whatsapp://send?text=${Uri.encodeComponent('Listen to ${track.title} by ${track.artist} on Kairo: $shareUrl')}",
                      );
                      try {
                        if (await canLaunchUrl(uri)) {
                          await launchUrl(uri, mode: LaunchMode.externalApplication);
                          return;
                        }
                      } catch (_) {}
                      Clipboard.setData(ClipboardData(text: shareUrl));
                      if (context.mounted) {
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text("Link copied to clipboard!")),
                        );
                      }
                    },
                  ),
                  _buildShareTarget(
                    icon: Icons.alternate_email,
                    label: "Twitter",
                    backgroundColor: const Color(0xFF1DA1F2),
                    iconColor: Colors.white,
                    onTap: () async {
                      final uri = Uri.parse(
                        "https://twitter.com/intent/tweet?text=${Uri.encodeComponent('Listening to ${track.title} by ${track.artist} on Kairo! $shareUrl')}",
                      );
                      try {
                        if (await canLaunchUrl(uri)) {
                          await launchUrl(uri, mode: LaunchMode.externalApplication);
                          return;
                        }
                      } catch (_) {}
                      Clipboard.setData(ClipboardData(text: shareUrl));
                      if (context.mounted) {
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text("Share text copied to clipboard!")),
                        );
                      }
                    },
                  ),
                  _buildShareTarget(
                    icon: Icons.sms,
                    label: "Messages",
                    backgroundColor: const Color(0xFF4CAF50),
                    iconColor: Colors.white,
                    onTap: () async {
                      final uri = Uri.parse("sms:?body=${Uri.encodeComponent('Listen to ${track.title}: $shareUrl')}");
                      try {
                        if (await canLaunchUrl(uri)) {
                          await launchUrl(uri);
                          return;
                        }
                      } catch (_) {}
                      Clipboard.setData(ClipboardData(text: shareUrl));
                      if (context.mounted) {
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text("Link copied to clipboard!")),
                        );
                      }
                    },
                  ),
                  _buildShareTarget(
                    icon: Icons.more_horiz,
                    label: "More",
                    backgroundColor: Colors.white,
                    iconColor: Colors.black,
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: "${track.title} - ${track.artist}\n$shareUrl"));
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text("Copied details for '${track.title}'")),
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
    return PressableScale(
      pressedScale: 0.92,
      enableHaptic: true,
      onTap: onTap,
      child: SizedBox(
        width: 64,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: backgroundColor,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Icon(icon, color: iconColor, size: 24),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w500),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
