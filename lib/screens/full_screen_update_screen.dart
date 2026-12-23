import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../services/app_update_service.dart';

/// Full-screen mandatory update screen matching Spotify's official mobile aesthetic.
/// Prevents bypass or old version usage, streams the update silently to private cache,
/// and triggers the Android native package installer without revealing the download URL.
class FullScreenUpdateScreen extends StatefulWidget {
  final AppUpdateInfo updateInfo;

  const FullScreenUpdateScreen({super.key, required this.updateInfo});

  @override
  State<FullScreenUpdateScreen> createState() => _FullScreenUpdateScreenState();
}

class _FullScreenUpdateScreenState extends State<FullScreenUpdateScreen> {
  bool _isDownloading = false;
  double _progress = 0.0;
  String _downloadStatus = "";
  String? _errorMessage;

  Future<void> _startUpdate() async {
    if (widget.updateInfo.apkUrl.trim().isEmpty) {
      setState(() {
        _isDownloading = false;
        _errorMessage = "Update package is currently being deployed. Please check back shortly.";
      });
      return;
    }

    setState(() {
      _isDownloading = true;
      _errorMessage = null;
      _progress = 0.0;
      _downloadStatus = "Connecting...";
    });

    try {
      await AppUpdateService.downloadAndInstall(
        apkUrl: widget.updateInfo.apkUrl,
        onProgress: (progress, received, total) {
          if (!mounted) return;
          final recMb = (received / (1024 * 1024)).toStringAsFixed(1);
          final totMb = total > 0 ? (total / (1024 * 1024)).toStringAsFixed(1) : "?";
          final pct = (progress * 100).toInt();

          setState(() {
            _progress = progress.clamp(0.0, 1.0);
            _downloadStatus = "$recMb MB of $totMb MB ($pct%)";
          });
        },
      );

      if (mounted) {
        setState(() {
          _isDownloading = false;
          _downloadStatus = "Package installer ready. Tap Update to re-open if needed.";
        });
      }
    } catch (e) {
      if (mounted) {
        String msg = e.toString();
        if (msg.contains("SocketException") || msg.contains("ClientException")) {
          msg = "Network connection failed. Check your internet connection and retry.";
        } else if (msg.contains("TimeoutException")) {
          msg = "Download timed out. Please tap retry.";
        }
        setState(() {
          _isDownloading = false;
          _errorMessage = msg;
        });
      }
    }
  }

  List<String> _parseReleaseNotes(String raw) {
    final clean = raw
        .replaceAll(RegExp(r'[\u{1F300}-\u{1F6FF}\u{1F900}-\u{1F9FF}\u{2600}-\u{26FF}\u{2700}-\u{27BF}]', unicode: true), '')
        .trim();
    if (clean.isEmpty) {
      return [
        "Critical security updates and stability improvements",
        "High-fidelity lossless audio streaming enhancements",
        "Performance optimizations and background playback reliability",
      ];
    }

    final lines = clean
        .split('\n')
        .map((l) => l.trim().replaceAll(RegExp(r'^[•\-\*\d\.]+\s*'), '').trim())
        .where((l) => l.isNotEmpty)
        .toList();

    return lines.isNotEmpty
        ? lines
        : [
            "Critical security updates and stability improvements",
            "High-fidelity lossless audio streaming enhancements",
            "Performance optimizations and background playback reliability",
          ];
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.updateInfo;
    final notes = _parseReleaseNotes(info.releaseNotes);

    return PopScope(
      canPop: !info.forceUpdate,
      child: Scaffold(
        backgroundColor: const Color(0xFF121212),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28.0, vertical: 20.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Spacer(flex: 1),

                // Spotify App Icon with subtle border
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF1ED760).withValues(alpha: 0.25),
                        blurRadius: 30,
                        spreadRadius: 2,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: Image.asset(
                      "assets/icon.jpg",
                      width: 88,
                      height: 88,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),

                const SizedBox(height: 28),

                // Title
                const Text(
                  "Kairo Update Required",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Montserrat',
                    letterSpacing: -0.4,
                  ),
                ),

                const SizedBox(height: 8),

                Text(
                  "Version ${info.latestVersion} is now available.",
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),

                const SizedBox(height: 28),

                // Release notes container
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E1E1E),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "WHAT'S NEW",
                        style: TextStyle(
                          color: Colors.white54,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.2,
                          fontFamily: 'Montserrat',
                        ),
                      ),
                      const SizedBox(height: 12),
                      ...notes.take(4).map((note) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4.0),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                margin: const EdgeInsets.only(top: 6, right: 12),
                                width: 5,
                                height: 5,
                                decoration: const BoxDecoration(
                                  color: Color(0xFF1ED760),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  note,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 13,
                                    height: 1.4,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),

                const Spacer(flex: 2),

                // Progress or Action States
                if (_isDownloading) ...[
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            "Downloading update...",
                            style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
                          ),
                          Text(
                            _downloadStatus,
                            style: const TextStyle(
                              color: Color(0xFF1ED760),
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: _progress > 0 ? _progress : null,
                          backgroundColor: const Color(0xFF2E2E2E),
                          valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF1ED760)),
                          minHeight: 6,
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Center(
                        child: Text(
                          "Please keep Kairo open while downloading",
                          style: TextStyle(color: Colors.white38, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  if (_errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline, color: Colors.redAccent, size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // Primary Update Button
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1ED760),
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
                        elevation: 0,
                      ),
                      onPressed: () {
                        HapticFeedback.mediumImpact();
                        _startUpdate();
                      },
                      child: const Text(
                        "Update Now",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.2,
                          fontFamily: 'Montserrat',
                        ),
                      ),
                    ),
                  ),
                  if (!info.forceUpdate) ...[
                    const SizedBox(height: 10),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text(
                        "Maybe Later",
                        style: TextStyle(
                          color: Colors.white54,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],

                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
