import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme.dart';
import '../services/jam_service.dart';
import '../services/search_service.dart';
import '../services/subscription_service.dart';
import '../providers/user_session_provider.dart';
import 'kairo_ui.dart';

class JamSessionModal extends ConsumerStatefulWidget {
  const JamSessionModal({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const JamSessionModal(),
    );
  }

  static Future<void> showJoinDialog(
    BuildContext context, [
    WidgetRef? ref,
    ProviderContainer? container,
  ]) async {
    final codeCtrl = TextEditingController();
    String? errorText;
    bool isJoining = false;
    final resolvedContainer = container ?? ProviderScope.containerOf(context);

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            backgroundColor: const Color(0xFF242424),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Row(
              children: [
                Icon(Icons.speaker_group_outlined, color: Color(0xFF1ED760)),
                SizedBox(width: 10),
                Text("Join a Live Jam", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Enter the 4-digit Jam Code (or JAM-XXXX) shared by the host to listen together:",
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: codeCtrl,
                  autofocus: true,
                  textCapitalization: TextCapitalization.characters,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFF1ED760),
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 2.0,
                    fontFamily: 'monospace',
                  ),
                  decoration: InputDecoration(
                    hintText: "e.g. 4821 or JAM-4821",
                    hintStyle: const TextStyle(color: Colors.white24, fontSize: 14, letterSpacing: 0),
                    filled: true,
                    fillColor: const Color(0xFF181818),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                    errorText: errorText,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text("Cancel", style: TextStyle(color: Colors.white70)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1ED760),
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                ),
                onPressed: isJoining
                    ? null
                    : () async {
                        final code = codeCtrl.text.trim();
                        if (code.isEmpty) {
                          setDialogState(() => errorText = "Please enter a Jam Code");
                          return;
                        }
                        setDialogState(() {
                          isJoining = true;
                          errorText = null;
                        });

                        try {
                          final user = (ref != null)
                              ? ref.read(currentUserProvider).value
                              : resolvedContainer.read(currentUserProvider).value;
                          final devId = await SubscriptionService.instance.getDeviceId();
                          final memberName = AppTheme.sanitizeDisplayName(user?.name, fallback: "Friend");
                          final memberPhone = user?.phoneNumber ?? "";
                          final avatarColor = Color(user?.avatarColorValue ?? 0xFF1ED760);

                          await JamService.instance.joinJam(
                            code: code,
                            memberName: memberName,
                            memberDeviceId: devId,
                            memberPhone: memberPhone,
                            avatarColor: avatarColor,
                          );

                          if (ctx.mounted) Navigator.pop(ctx);
                          if (context.mounted) {
                            JamSessionModal.show(context);
                            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                              SnackBar(
                                content: Text('Joined Jam $code!'),
                                backgroundColor: const Color(0xFF1ED760),
                              ),
                            );
                          }
                        } catch (e) {
                          if (ctx.mounted) {
                            setDialogState(() {
                              isJoining = false;
                              errorText = e.toString().replaceFirst('Exception: ', '');
                            });
                          }
                        }
                      },
                child: isJoining
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.black, strokeWidth: 2))
                    : const Text("Join Jam", style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    ).whenComplete(codeCtrl.dispose);
  }

  @override
  ConsumerState<JamSessionModal> createState() => _JamSessionModalState();
}

class _JamSessionModalState extends ConsumerState<JamSessionModal> {
  final JamService _jamService = JamService.instance;
  bool _showQr = false;
  bool _showAddSong = false;
  final TextEditingController _searchController = TextEditingController();
  List<SearchTrack> _searchResults = [];
  bool _isSearching = false;

  // Real verified trending hits with legitimate Saavn CDN covers (Zero Unsplash dummy URLs!)
  final List<Map<String, String>> _popularJamPicks = [
    {
      "title": "Starboy",
      "artist": "The Weeknd, Daft Punk",
      "art": "https://c.saavncdn.com/artists/The_Weeknd_002_20241003071400_500x500.jpg",
    },
    {
      "title": "Kesariya",
      "artist": "Arijit Singh, Pritam",
      "art": "https://c.saavncdn.com/artists/Arijit_Singh_002_20230323062147_500x500.jpg",
    },
    {
      "title": "Cheques",
      "artist": "Shubh",
      "art": "https://c.saavncdn.com/artists/Shubh_003_20230519082506_500x500.jpg",
    },
    {
      "title": "Softly",
      "artist": "Karan Aujla, Ikky",
      "art": "https://c.saavncdn.com/artists/Karan_Aujla_005_20260925061936_500x500.jpg",
    },
    {
      "title": "Winning Speech",
      "artist": "Karan Aujla",
      "art": "https://c.saavncdn.com/artists/Karan_Aujla_005_20260925061936_500x500.jpg",
    },
    {
      "title": "G.O.A.T.",
      "artist": "Diljit Dosanjh",
      "art": "https://c.saavncdn.com/artists/Diljit_Dosanjh_005_20231025073054_500x500.jpg",
    },
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _shareJamLink(String code) {
    final link = "https://kairo.app/jam/join?code=$code";
    Clipboard.setData(ClipboardData(text: link));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text("Jam link copied: $link"),
        backgroundColor: const Color(0xFF1ED760),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _shareViaWhatsApp(String code) async {
    final msg = Uri.encodeComponent(
      "Join my Kairo Music Jam session! Listen and queue songs together in real-time:\n"
      "Code: $code\n"
      "Link: https://kairo.app/jam/join?code=$code",
    );
    final url = Uri.parse("https://wa.me/?text=$msg");
    try {
      if (await canLaunchUrl(url)) {
        await launchUrl(url, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
  }

  void _searchTracks(String q) async {
    if (q.trim().isEmpty) {
      setState(() {
        _searchResults = [];
        _isSearching = false;
      });
      return;
    }
    setState(() => _isSearching = true);
    try {
      final res = await SearchEngineService().search(q);
      if (mounted) {
        setState(() {
          _searchResults = res.tracks;
          _isSearching = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  void _confirmEndJam() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF242424),
        title: const Text("End Jam Session?", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: const Text(
          "This will end the shared group listening session for all participants.",
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Cancel", style: TextStyle(color: Colors.white70)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFE91429)),
            onPressed: () {
              _jamService.endJam();
              Navigator.pop(ctx);
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text("Jam session ended")),
              );
            },
            child: const Text("End Jam", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<JamSession?>(
      stream: _jamService.sessionStream,
      initialData: _jamService.currentSession,
      builder: (context, snapshot) {
        final session = snapshot.data ?? _jamService.currentSession;
        if (session == null) {
          return Container(
            padding: const EdgeInsets.all(24),
            decoration: const BoxDecoration(
              color: Color(0xFF121212),
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: const Center(
              child: Text("No active Jam session", style: TextStyle(color: Colors.white70)),
            ),
          );
        }

        return Container(
          height: MediaQuery.of(context).size.height * 0.90,
          decoration: const BoxDecoration(
            color: Color(0xFF121212),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              // Drag Handle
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

              // Top Live Status Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        color: Color(0xFF1ED760),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      "JAMMING LIVE • ${session.code}",
                      style: const TextStyle(
                        color: Color(0xFF1ED760),
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: Icon(_showQr ? Icons.view_list_rounded : Icons.qr_code_2_rounded, color: Colors.white70),
                      tooltip: _showQr ? "Show Queue" : "Show Jam QR",
                      onPressed: () => setState(() => _showQr = !_showQr),
                    ),
                    IconButton(
                      icon: const Icon(Icons.share_outlined, color: Colors.white70),
                      tooltip: "Share Link",
                      onPressed: () => _shareJamLink(session.code),
                    ),
                  ],
                ),
              ),
              const Divider(color: Color(0xFF242424), height: 1),

              // Content Area
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // QR Code View (Optional Toggle)
                      if (_showQr) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: const Color(0xFF242424),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Colors.white10),
                          ),
                          child: Column(
                            children: [
                              const Text(
                                "SCAN TO JOIN JAM",
                                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: QrImageView(
                                  data: "https://kairo.app/jam/join?code=${session.code}",
                                  version: QrVersions.auto,
                                  size: 140,
                                  backgroundColor: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                "Code: ${session.code}",
                                style: const TextStyle(
                                  color: Color(0xFF1ED760),
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.2,
                                  fontFamily: 'monospace',
                                ),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      side: const BorderSide(color: Color(0xFF1ED760)),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                                    ),
                                    icon: const Icon(Icons.copy_rounded, size: 16, color: Color(0xFF1ED760)),
                                    label: const Text("Copy Link", style: TextStyle(color: Colors.white, fontSize: 12)),
                                    onPressed: () => _shareJamLink(session.code),
                                  ),
                                  const SizedBox(width: 10),
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF25D366),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                                    ),
                                    icon: const Icon(Icons.chat_bubble_outline, size: 16, color: Colors.white),
                                    label: const Text("WhatsApp", style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                                    onPressed: () => _shareViaWhatsApp(session.code),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                      ],

                      // Currently Playing Card in Jam
                      if (session.currentTrack != null) ...[
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFF242424),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFF1ED760).withValues(alpha: 0.3)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF1ED760).withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      "NOW PLAYING IN JAM",
                                      style: TextStyle(color: Color(0xFF1ED760), fontSize: 9, fontWeight: FontWeight.w900),
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    "Queued by ${session.currentTrack!.addedBy}",
                                    style: const TextStyle(color: Colors.white54, fontSize: 11),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: session.currentTrack!.artworkUrl.isNotEmpty
                                        ? Image.network(
                                            session.currentTrack!.artworkUrl,
                                            width: 52,
                                            height: 52,
                                            fit: BoxFit.cover,
                                            errorBuilder: (ctx, err, stack) => _fallbackCover(),
                                          )
                                        : _fallbackCover(),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          session.currentTrack!.title,
                                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          session.currentTrack!.artist,
                                          style: const TextStyle(color: Colors.white70, fontSize: 12),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (_jamService.canControlPlayback) ...[
                                    IconButton(
                                      icon: Icon(
                                        session.isPlaying ? Icons.pause_circle_filled_rounded : Icons.play_circle_filled_rounded,
                                        color: const Color(0xFF1ED760),
                                        size: 38,
                                      ),
                                      onPressed: _jamService.togglePlayPause,
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.skip_next_rounded, color: Colors.white, size: 28),
                                      onPressed: _jamService.playNextTrack,
                                    ),
                                  ] else ...[
                                    const Tooltip(
                                      message: "Host controls playback",
                                      child: Icon(Icons.lock_outline_rounded, color: Colors.white38, size: 20),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                      ] else ...[
                        // Clean empty state when starting Jam without current track
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1A1A1A),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1ED760).withValues(alpha: 0.15),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.music_note, color: Color(0xFF1ED760), size: 24),
                              ),
                              const SizedBox(width: 14),
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text("No song playing right now", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                                    SizedBox(height: 2),
                                    Text("Add songs from the search below to start jamming!", style: TextStyle(color: Colors.white54, fontSize: 11)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                      ],

                      // Participants Section
                      Row(
                        children: [
                          const Text(
                            "PARTICIPANTS",
                            style: TextStyle(color: Color(0xFFB3B3B3), fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1.0),
                          ),
                          const Spacer(),
                          Text(
                            "${session.members.length} listening",
                            style: const TextStyle(color: Color(0xFF1ED760), fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            ...session.members.map((m) => _buildMemberAvatar(m)),
                            // Add Friend Button
                            GestureDetector(
                              onTap: () => _showInviteFriendDialog(session.code),
                              child: Container(
                                margin: const EdgeInsets.only(right: 12),
                                width: 50,
                                height: 50,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white24, style: BorderStyle.solid),
                                ),
                                child: const Icon(Icons.person_add_alt_1_rounded, color: Color(0xFF1ED760), size: 22),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Shared Jam Queue
                      Row(
                        children: [
                          const Text(
                            "SHARED JAM QUEUE",
                            style: TextStyle(color: Color(0xFFB3B3B3), fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1.0),
                          ),
                          const Spacer(),
                          GestureDetector(
                            onTap: () => setState(() => _showAddSong = !_showAddSong),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFF1ED760).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(_showAddSong ? Icons.close : Icons.add_rounded, size: 14, color: const Color(0xFF1ED760)),
                                  const SizedBox(width: 4),
                                  Text(
                                    _showAddSong ? "Close Search" : "Add Song",
                                    style: const TextStyle(color: Color(0xFF1ED760), fontSize: 11, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Add Song Search Field (when open)
                      if (_showAddSong) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF181818),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white10),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              TextField(
                                controller: _searchController,
                                style: const TextStyle(color: Colors.white, fontSize: 14),
                                decoration: InputDecoration(
                                  hintText: "Search tracks to queue in Jam...",
                                  hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                                  prefixIcon: const Icon(Icons.search, color: Color(0xFF1ED760), size: 18),
                                  filled: true,
                                  fillColor: const Color(0xFF242424),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                                ),
                                onChanged: _searchTracks,
                              ),
                              const SizedBox(height: 10),
                              if (_isSearching)
                                const Center(child: Padding(padding: EdgeInsets.all(12.0), child: CircularProgressIndicator(color: Color(0xFF1ED760), strokeWidth: 2)))
                              else if (_searchResults.isNotEmpty) ...[
                                ..._searchResults.take(5).map((t) => _buildAddTrackTile(t.title, t.artist, t.artworkUrl, audioUrl: t.fullStreamUrl ?? t.previewUrl)),
                              ] else ...[
                                const Text("Popular Picks to Queue:", style: TextStyle(color: Colors.white54, fontSize: 11)),
                                const SizedBox(height: 8),
                                ..._popularJamPicks.map((p) => _buildAddTrackTile(p["title"]!, p["artist"]!, p["art"]!)),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],

                      // Queue List
                      if (session.queue.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: const Color(0xFF181818),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Center(
                            child: Text(
                              "Queue is empty. Tap 'Add Song' above to queue songs!",
                              style: TextStyle(color: Colors.white38, fontSize: 12),
                            ),
                          ),
                        )
                      else ...[
                        ...session.queue.asMap().entries.map((entry) {
                          final idx = entry.key;
                          final track = entry.value;
                          return _buildQueueTrackTile(track, idx);
                        }),
                      ],

                      const SizedBox(height: 24),

                      // Guest Controls Toggle & End Jam (Host Only)
                      if (session.isHost) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF242424),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.tune_rounded, color: Colors.white70, size: 20),
                              const SizedBox(width: 12),
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text("Allow guests to control", style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
                                    Text("Guests can pause, skip, and reorder songs", style: TextStyle(color: Colors.white38, fontSize: 11)),
                                  ],
                                ),
                              ),
                              Switch(
                                value: session.allowGuestControl,
                                activeTrackColor: const Color(0xFF1ED760),
                                onChanged: _jamService.toggleGuestControl,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                      ],

                      // End / Leave Jam Button
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFFE91429), width: 1.2),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                          ),
                          onPressed: session.isHost
                              ? _confirmEndJam
                              : () {
                                  _jamService.leaveJam();
                                  Navigator.pop(context);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text("Left Jam session")),
                                  );
                                },
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.power_settings_new_rounded, color: Color(0xFFE91429), size: 18),
                              const SizedBox(width: 8),
                              Text(
                                session.isHost ? "END JAM SESSION" : "LEAVE JAM SESSION",
                                style: const TextStyle(color: Color(0xFFE91429), fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 30),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMemberAvatar(JamMember m) {
    final initial = m.name.isNotEmpty ? m.name.substring(0, 1).toUpperCase() : "M";
    return Container(
      margin: const EdgeInsets.only(right: 12),
      child: Column(
        children: [
          Stack(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: m.avatarColor,
                ),
                child: Center(
                  child: Text(
                    initial,
                    style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                ),
              ),
              if (m.isHost)
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: const BoxDecoration(color: Colors.black, shape: BoxShape.circle),
                    child: const Icon(Icons.star_rounded, color: Color(0xFFFFB800), size: 14),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            m.isHost ? "Host" : m.name.split(" ").first,
            style: const TextStyle(color: Colors.white70, fontSize: 11),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildQueueTrackTile(JamTrack track, int idx) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Text("${idx + 1}", style: const TextStyle(color: Colors.white38, fontSize: 12)),
          const SizedBox(width: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: track.artworkUrl.isNotEmpty
                ? Image.network(track.artworkUrl, width: 38, height: 38, fit: BoxFit.cover, errorBuilder: (ctx, err, stack) => _fallbackCover())
                : _fallbackCover(),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(track.title, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold), maxLines: 1, overflow: TextOverflow.ellipsis),
                Row(
                  children: [
                    Text(track.artist, style: const TextStyle(color: Colors.white54, fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: track.contributorColor.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: Text(
                        track.addedBy,
                        style: TextStyle(color: track.contributorColor, fontSize: 9, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (_jamService.canControlPlayback)
            IconButton(
              icon: const Icon(Icons.remove_circle_outline, color: Colors.white38, size: 18),
              onPressed: () => _jamService.removeSongFromQueue(idx),
            ),
        ],
      ),
    );
  }

  Widget _buildAddTrackTile(String title, String artist, String artworkUrl, {String? audioUrl}) {
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        _jamService.addSongToQueue(
          title: title,
          artist: artist,
          artworkUrl: artworkUrl,
          audioUrl: audioUrl,
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Added "$title" to Jam Queue!'), backgroundColor: const Color(0xFF1ED760), duration: const Duration(seconds: 1)),
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6.0),
        child: Row(
          children: [
            KairoArtworkImage(
              networkUrl: artworkUrl,
              width: 34,
              height: 34,
              borderRadius: BorderRadius.circular(4),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold), maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(artist, style: const TextStyle(color: Colors.white54, fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            const Icon(Icons.add_circle_outline_rounded, color: Color(0xFF1ED760), size: 20),
          ],
        ),
      ),
    );
  }

  /// Authentic Real-User Invite Dialog: WhatsApp Invite, Jam Code Copy, or Real Supabase User Search
  void _showInviteFriendDialog(String jamCode) {
    final searchUserCtrl = TextEditingController();
    List<Map<String, dynamic>> searchMatches = [];
    bool isSearchingUsers = false;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          return Container(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(dialogCtx).viewInsets.bottom + 20,
            ),
            decoration: const BoxDecoration(
              color: Color(0xFF242424),
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: SingleChildScrollView(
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
                  const SizedBox(height: 16),
                  const Text(
                    "Invite Friends to Jam",
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    "Share your Jam Code $jamCode with friends so they can join live from their phone.",
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  const SizedBox(height: 16),

                  // Share Options Box
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF181818),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white10),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text("JAM CODE", style: TextStyle(color: Colors.white38, fontSize: 10, fontWeight: FontWeight.bold)),
                              Text(
                                jamCode,
                                style: const TextStyle(
                                  color: Color(0xFF1ED760),
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                  fontFamily: 'monospace',
                                  letterSpacing: 1.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFF1ED760)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          ),
                          onPressed: () => _shareJamLink(jamCode),
                          child: const Text("Copy Link", style: TextStyle(color: Colors.white, fontSize: 11)),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF25D366),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          ),
                          icon: const Icon(Icons.chat_bubble_outline, size: 14, color: Colors.white),
                          label: const Text("WhatsApp", style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                          onPressed: () => _shareViaWhatsApp(jamCode),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Search Registered Kairo Users
                  const Text("OR SEARCH REGISTERED FRIENDS", style: TextStyle(color: Colors.white38, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 0.8)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: searchUserCtrl,
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                    decoration: InputDecoration(
                      hintText: "Enter friend's name or mobile number...",
                      hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                      prefixIcon: const Icon(Icons.person_search_rounded, color: Color(0xFF1ED760), size: 20),
                      filled: true,
                      fillColor: const Color(0xFF181818),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                    ),
                    onChanged: (val) async {
                      if (val.trim().isEmpty) {
                        setDialogState(() {
                          searchMatches = [];
                          isSearchingUsers = false;
                        });
                        return;
                      }
                      setDialogState(() => isSearchingUsers = true);
                      final matches = await _jamService.searchRegisteredUsers(val);
                      if (dialogCtx.mounted) {
                        setDialogState(() {
                          searchMatches = matches;
                          isSearchingUsers = false;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 12),

                  if (isSearchingUsers)
                    const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(color: Color(0xFF1ED760), strokeWidth: 2)))
                  else if (searchMatches.isNotEmpty) ...[
                    ...searchMatches.map((u) {
                      final name = u['name'] as String? ?? 'User';
                      final phone = u['phone_number'] as String? ?? '';
                      final initial = AppTheme.safeInitial(name, existingInitial: u['avatar_initial'] as String?);
                      final colorVal = u['avatar_color'] as int? ?? 0xFF1ED760;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF181818),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 18,
                              backgroundColor: Color(colorVal),
                              child: Text(initial, style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 14)),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                                  if (phone.isNotEmpty)
                                    Text(phone, style: const TextStyle(color: Colors.white54, fontSize: 11)),
                                ],
                              ),
                            ),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF1ED760),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                              ),
                              onPressed: () {
                                final member = JamMember(
                                  id: u['id']?.toString() ?? 'usr-${DateTime.now().millisecondsSinceEpoch}',
                                  name: name,
                                  phone: phone,
                                  avatarColor: Color(colorVal),
                                  isHost: false,
                                  joinedAt: DateTime.now(),
                                );
                                _jamService.addParticipant(member);
                                Navigator.pop(dialogCtx);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('Added $name to Jam!'), backgroundColor: const Color(0xFF1ED760)),
                                );
                              },
                              child: const Text("Add to Jam", style: TextStyle(color: Colors.black, fontSize: 11, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                      );
                    }),
                  ] else if (searchUserCtrl.text.trim().isNotEmpty) ...[
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Center(
                        child: Text("No registered Kairo user found with that phone/name.", style: TextStyle(color: Colors.white54, fontSize: 12)),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                ],
              ),
            ),
          );
        },
      ),
    ).whenComplete(searchUserCtrl.dispose);
  }

  Widget _fallbackCover() {
    return Container(
      width: 40,
      height: 40,
      color: const Color(0xFF282828),
      child: const Icon(Icons.music_note, color: Colors.white54, size: 20),
    );
  }
}
