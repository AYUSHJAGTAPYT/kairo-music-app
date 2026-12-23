import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme.dart';
import '../providers.dart';
import '../providers/user_session_provider.dart';
import '../services/user_session_service.dart';
import '../services/audio_player_service.dart';
import '../services/search_service.dart';
import '../widgets/kairo_ui.dart';
import 'playlist_screen.dart';
import 'profile_screen.dart';
import 'now_playing_screen.dart';
import 'settings_screen.dart';
import '../services/subscription_service.dart';
import '../widgets/subscription_paywall_modal.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final ScrollController _scrollController = ScrollController();
  String _activeFilter = 'All';
  String _lastSeenAnnouncement = '';

  @override
  void initState() {
    super.initState();
    KairoNavActions.registerTabReselect(0, _scrollToTop);
    _loadDismissedBroadcast();
  }

  @override
  void dispose() {
    KairoNavActions.unregisterTabReselect(0);
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToTop() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _loadDismissedBroadcast() async {
    final prefs = await SharedPreferences.getInstance();
    final seen = prefs.getString('kairo_last_seen_broadcast') ?? prefs.getString('spotify_last_seen_broadcast') ?? '';
    if (mounted) {
      setState(() {
        _lastSeenAnnouncement = seen.trim();
      });
    }
  }

  Future<void> _dismissBroadcast(String announcement) async {
    final clean = announcement.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('kairo_last_seen_broadcast', clean);
    if (mounted) {
      setState(() {
        _lastSeenAnnouncement = clean;
      });
    }
  }

  final List<Map<String, dynamic>> _quickPicks = const [
    {
      "title": "Liked Songs",
      "image": "assets/liked-tracks.jpg",
      "isLikedSongs": true,
      "artist": "Your Library",
      "artworkUrl": null,
      "previewUrl": null,
    },
    {
      "title": "Majboor",
      "image": "assets/covers/majboor.jpg",
      "artist": "Sheheryar Rehan & Zoha Waseem",
      "artworkUrl": "https://is1-ssl.mzstatic.com/image/thumb/Music221/v4/49/91/6e/49916e47-ab4c-9f43-83aa-c950ef7e8a57/5034644936741.jpg/600x600bb.jpg",
      "previewUrl": "https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview211/v4/2c/af/11/2caf1109-a9a4-513a-4ac2-bae2608c83b7/mzaf_14946129935959018964.plus.aac.p.m4a",
    },
    {
      "title": "Illuminati",
      "image": "assets/covers/illuminati.jpg",
      "artist": "Sushin Shyam, Dabzee",
      "artworkUrl": "https://is1-ssl.mzstatic.com/image/thumb/Music221/v4/88/4e/29/884e290c-29ed-25d5-7b25-243b89097220/cover.jpg/600x600bb.jpg",
      "previewUrl": "https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview221/v4/43/a0/da/43a0daa2-504d-6b7c-c63a-0c8864608a6d/mzaf_7754996064757215177.plus.aac.p.m4a",
    },
    {
      "title": "Taambdi Chaamdi",
      "image": "assets/covers/taambdi_chaamdi.jpg",
      "artist": "Kratex & Shreyas",
      "artworkUrl": "https://is1-ssl.mzstatic.com/image/thumb/Music211/v4/ff/30/1c/ff301c54-3630-1ef8-e446-cb5ca509753e/853566706189.jpg/600x600bb.jpg",
      "previewUrl": "https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview211/v4/ec/f0/8e/ecf08edc-46ce-d7d6-9398-cb179a885564/mzaf_11517959554413740580.plus.aac.p.m4a",
    },
    {
      "title": "Gata Only",
      "image": "assets/covers/gata_only.jpg",
      "artist": "FloyyMenor, Cris MJ",
      "artworkUrl": "https://is1-ssl.mzstatic.com/image/thumb/Music211/v4/ff/1b/f4/ff1bf4af-9b8e-b616-2dce-8c41cd292d68/5063535181519_cover.jpg/600x600bb.jpg",
      "previewUrl": "https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview211/v4/50/18/a7/5018a78a-ee4a-301b-b844-ef38d21f3aa7/mzaf_1766887114284967318.plus.aac.p.m4a",
    },
    {
      "title": "KALYANI",
      "image": "assets/covers/kalyani.jpg",
      "artist": "ARJN, KDS, FIFTY4, RONN",
      "artworkUrl": "https://i.scdn.co/image/ab67616d0000b2738c681e9dd49d13f7d223f8bf",
      "previewUrl": "https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview221/v4/1e/52/4d/1e524db5-9208-1cb9-f158-59a7b0d1edd6/mzaf_12284810095310660609.plus.aac.p.m4a",
    },
    {
      "title": "BAILA LENTO",
      "image": "assets/covers/baila_lento.jpg",
      "artist": "sma\$her, MC DA\$ILVA",
      "artworkUrl": "https://is1-ssl.mzstatic.com/image/thumb/Music221/v4/4e/15/1e/4e151e73-fa16-4128-35a3-bfa8dee08dae/3386134.jpg/600x600bb.jpg",
      "previewUrl": "https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview211/v4/e2/23/d8/e223d80f-919f-690f-dc1b-779f33a2ef60/mzaf_15123841943804624026.plus.aac.p.m4a",
    },
    {
      "title": "BRAZILIAN PHONK 🔥",
      "image": "assets/covers/brazilian_phonk.jpg",
      "artist": "Phonk Montagem",
      "artworkUrl": "https://is1-ssl.mzstatic.com/image/thumb/Music221/v4/6e/8e/31/6e8e31eb-2867-d070-2777-557032c1f005/cover.jpg/600x600bb.jpg",
      "previewUrl": "https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview221/v4/cf/75/fc/cf75fc68-e7fb-256f-65a1-5d997ef70dd3/mzaf_14770675847097510339.plus.aac.p.m4a",
    },
  ];

  List<Map<String, dynamic>> get _dailyQuickPicks {
    if (_quickPicks.isEmpty) return _quickPicks;
    // Liked songs always stays pinned in top-left position (Index 0)
    final liked = _quickPicks.first;
    final others = _quickPicks.sublist(1);
    final now = DateTime.now();
    // Deterministic daily rotation seed: shifts tracks automatically every calendar day at midnight
    final dayOffset = (now.year * 365 + now.month * 31 + now.day) % others.length;
    final rotated = [...others.sublist(dayOffset), ...others.sublist(0, dayOffset)];
    return [liked, ...rotated];
  }

  Future<void> _refreshDailyContent() async {
    HapticFeedback.mediumImpact();
    ref.invalidate(currentUserProvider);
    await SubscriptionService.instance.refreshSubscriptionState();
    if (mounted) {
      setState(() {});
    }
  }

  void _playSong({
    required String title,
    required String artist,
    required String imageAsset,
    String? artworkUrl,
    String? previewUrl,
    String? directStreamUrl,
  }) {
    final track = TrackMetadata(
      title: title,
      artist: artist,
      artworkUrl: artworkUrl,
      assetArtwork: imageAsset,
      previewUrl: previewUrl,
      directStreamUrl: directStreamUrl,
      album: "Kairo Home",
    );

    final related = _quickPicks
        .where((item) => item["isLikedSongs"] != true && item["title"] != title)
        .map((item) => TrackMetadata(
      title: item["title"] as String,
      artist: item["artist"] as String,
      artworkUrl: item["artworkUrl"] as String?,
      assetArtwork: item["image"] as String?,
      previewUrl: item["previewUrl"] as String?,
      album: "Kairo Home",
    )).toList();

    final sub = SubscriptionService.instance.currentSubscription;
    if (sub == null || !sub.isActive) {
      SubscriptionPaywallModal.show(context);
      return;
    }

    ref.read(playbackQueueProvider.notifier).playSingleWithAutoplay(track, initialRelated: related);
    NowPlayingScreen.open(context);
  }

  @override
  Widget build(BuildContext context) {
    final userAsync = ref.watch(currentUserProvider);
    final user = userAsync.value;
    final cleanName = AppTheme.sanitizeDisplayName(user?.name, fallback: 'Kairo User');
    final initial = AppTheme.safeInitial(cleanName, existingInitial: user?.avatarInitial);
    final avatarColor = Color(user?.avatarColorValue ?? 0xFFA855F7);

    final List<String> topArtists = (user?.favoriteArtists.isNotEmpty == true)
        ? user!.favoriteArtists
        : const [
            "Arijit Singh",
            "Diljit Dosanjh",
            "Sidhu Moose Wala",
            "The Weeknd",
            "Drake",
            "Taylor Swift",
            "Billie Eilish",
          ];

    final showMusicSections = _activeFilter == 'All' || _activeFilter == 'Music';
    final showArtistSection = _activeFilter == 'All' || _activeFilter == 'Artists';

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refreshDailyContent,
          color: AppTheme.vividGreen,
          backgroundColor: AppTheme.surfaceCard,
          child: CustomScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            slivers: [
            // Top Bar: Profile Avatar (34dp) + Filter Pills (All, Music, Artists)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 12, 12),
                child: Row(
                  children: [
                    // Dynamic User Avatar - Tapping opens ProfileScreen
                    PressableScale(
                      enableHaptic: true,
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => const ProfileScreen()),
                        );
                      },
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: Center(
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
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: 'Montserrat',
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),

                    // Filter Pills matching music focus
                    _buildFilterPill("All"),
                    const SizedBox(width: 8),
                    _buildFilterPill("Music"),
                    const SizedBox(width: 8),
                    _buildFilterPill("Artists"),
                    const Spacer(),
                    IconButton(
                      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                      tooltip: "Notifications & Updates",
                      icon: const Icon(Icons.notifications_outlined, color: Colors.white, size: 22),
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        _showWhatsNewSheet(context, topArtists);
                      },
                    ),
                    IconButton(
                      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                      tooltip: "Settings",
                      icon: const Icon(Icons.settings_outlined, color: Colors.white, size: 22),
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => const SettingsScreen()),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),

            if (SubscriptionService.instance.isOffline)
              SliverToBoxAdapter(
                child: KairoOfflineBanner(
                  onViewDownloads: () {
                    KairoNavActions.setLibraryFilter?.call('Downloaded');
                    KairoNavActions.switchTab?.call(2);
                  },
                ),
              ),

            // Live Revocation Warning Banner (Displays if device access has been revoked by Admin)
            StreamBuilder<UserSubscription>(
              initialData: SubscriptionService.instance.currentSubscription,
              stream: SubscriptionService.instance.subscriptionStream,
              builder: (context, snapshot) {
                final sub = snapshot.data ?? SubscriptionService.instance.currentSubscription;
                if (sub?.state != SubscriptionState.revoked) {
                  return const SliverToBoxAdapter(child: SizedBox.shrink());
                }

                return SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    child: GestureDetector(
                      onTap: () => SubscriptionPaywallModal.show(context),
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF242424),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: const Color(0xFFE91429).withValues(alpha: 0.4),
                            width: 1.0,
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        child: Row(
                          children: [
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: const Color(0xFFE91429).withValues(alpha: 0.15),
                              ),
                              child: const Icon(Icons.block_rounded, color: Color(0xFFE91429), size: 16),
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'ACCOUNT ACCESS REVOKED',
                                    style: TextStyle(
                                      color: Color(0xFFE91429),
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'Access suspended by admin. Tap to contact or restore.',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      fontFamily: 'Montserrat',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded, color: Colors.white54, size: 18),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),

            // Live Admin Broadcast Announcement Banner (See-Once Persistent Engine)
            StreamBuilder<PlanPriceInfo>(
              initialData: SubscriptionService.instance.pricing,
              stream: SubscriptionService.instance.pricingStream,
              builder: (context, snapshot) {
                final announcement = (snapshot.data?.announcement ?? '').trim();
                final isDefault = announcement.isEmpty ||
                    announcement ==
                        'Unlock Kairo Premium for full ad-free listening and high fidelity audio.';

                // Persistent See-Once Guard:
                // Hide only if announcement matches what user already dismissed.
                if (isDefault ||
                    (_lastSeenAnnouncement.isNotEmpty && announcement == _lastSeenAnnouncement)) {
                  return const SliverToBoxAdapter(child: SizedBox.shrink());
                }

                return SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF242424),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.08),
                          width: 1.0,
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(0xFF1ED760).withValues(alpha: 0.15),
                            ),
                            child: const Icon(Icons.campaign_outlined, color: Color(0xFF1ED760), size: 18),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Text(
                                      'ANNOUNCEMENT',
                                      style: TextStyle(
                                        color: Color(0xFF1ED760),
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.8,
                                      ),
                                    ),
                                    const Spacer(),
                                    GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () => _dismissBroadcast(announcement),
                                      child: const Padding(
                                        padding: EdgeInsets.all(4.0),
                                        child: Icon(Icons.close, color: Colors.white54, size: 16),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  announcement,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    fontFamily: 'Montserrat',
                                    height: 1.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),

            // 8-Item Quick Picks Grid (2 columns x 4 rows)
            if (showMusicSections)
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 8.0,
                    crossAxisSpacing: 8.0,
                    childAspectRatio: 3.25,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final displayList = _dailyQuickPicks;
                      final item = displayList[index];
                      final bool isLiked = item["isLikedSongs"] == true;
                      final String? artUrl = item["artworkUrl"];
                      final String localImage = item["image"] as String;

                      return PressableScale(
                        enableHaptic: true,
                        pressedScale: 0.97,
                        borderRadius: BorderRadius.circular(4.0),
                        onTap: () {
                          if (isLiked) {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (context) => const PlaylistScreen()),
                            );
                          } else {
                            _playSong(
                              title: item["title"] as String,
                              artist: item["artist"] as String,
                              imageAsset: localImage,
                              artworkUrl: artUrl,
                              previewUrl: item["previewUrl"] as String?,
                            );
                          }
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppTheme.surfaceCard,
                            borderRadius: BorderRadius.circular(4.0),
                          ),
                          child: Row(
                            children: [
                              KairoArtworkImage(
                                networkUrl: artUrl,
                                assetPath: localImage,
                                width: 52,
                                height: 52,
                                showInsetOutline: false,
                                borderRadius: const BorderRadius.horizontal(left: Radius.circular(4.0)),
                              ),
                              const SizedBox(width: 8),

                              Expanded(
                                child: Text(
                                  item["title"] as String,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    fontFamily: 'Montserrat',
                                    height: 1.15,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 6),
                            ],
                          ),
                        ),
                      );
                    },
                    childCount: _quickPicks.length,
                  ),
                ),
              ),

            if (showMusicSections) ...[
              // Section: Jump back in
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, 26, 16, 14),
                  child: Text(
                    "Jump back in",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      fontFamily: 'Montserrat',
                      letterSpacing: -0.4,
                    ),
                  ),
                ),
              ),

              // Horizontal Jump Back In Cards (146x146 dp image)
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 205,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      _buildJumpBackCard(
                        context,
                        title: "POWER BEATS #ALPHA MALE",
                        subtitle: "Phonknight",
                        imageAsset: "assets/covers/gym_power.jpg",
                        artworkUrl: "https://is1-ssl.mzstatic.com/image/thumb/Music112/v4/4c/e3/75/4ce375b6-fe2a-15ef-fa90-1547936d132e/22UMGIM96673.rgb.jpg/600x600bb.jpg",
                        previewUrl: "https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview211/v4/f4/4a/46/f44a46b3-3c67-5b44-27c1-59168a2bb989/mzaf_8713149016650320735.plus.aac.p.m4a",
                      ),
                      _buildJumpBackCard(
                        context,
                        title: "Chaleya (Bollywood Hits)",
                        subtitle: "Anirudh, Arijit Singh, Shilpa",
                        imageAsset: "assets/covers/bollywood_dance.jpg",
                        artworkUrl: "https://is1-ssl.mzstatic.com/image/thumb/Music126/v4/1e/ff/32/1eff3216-190d-6fd9-8f68-acbba846e6ee/8903431956026_cover.jpg/600x600bb.jpg",
                        previewUrl: "https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview221/v4/55/fb/9c/55fb9c31-320a-5dba-0a3f-5e69552085a7/mzaf_13508224660474474886.plus.aac.p.m4a",
                      ),
                      _buildJumpBackCard(
                        context,
                        title: "Tum Hi Ho - I-Pop",
                        subtitle: "Mithoon, Arijit Singh",
                        imageAsset: "assets/covers/ipop_icons.jpg",
                        artworkUrl: "https://is1-ssl.mzstatic.com/image/thumb/Music221/v4/bb/23/ee/bb23eeed-0c35-4f1d-2b11-485622777ae4/8902894353007_cover.jpg/600x600bb.jpg",
                        previewUrl: "https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview211/v4/3a/8c/9b/3a8c9b0b-2def-750a-f615-1555bf941edf/mzaf_17229496441442805917.plus.aac.p.m4a",
                      ),
                    ],
                  ),
                ),
              ),

              // Section: Albums featuring songs you like
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, 22, 16, 14),
                  child: Text(
                    "Albums featuring songs you like",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      fontFamily: 'Montserrat',
                      letterSpacing: -0.4,
                    ),
                  ),
                ),
              ),

              SliverToBoxAdapter(
                child: SizedBox(
                  height: 205,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      _buildJumpBackCard(
                        context,
                        title: "BAILA LENTO",
                        subtitle: "EP • sma\$her, MC DA\$ILVA",
                        imageAsset: "assets/covers/baila_lento.jpg",
                        artworkUrl: "https://is1-ssl.mzstatic.com/image/thumb/Music221/v4/4e/15/1e/4e151e73-fa16-4128-35a3-bfa8dee08dae/3386134.jpg/600x600bb.jpg",
                        previewUrl: "https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview211/v4/e2/23/d8/e223d80f-919f-690f-dc1b-779f33a2ef60/mzaf_15123841943804624026.plus.aac.p.m4a",
                      ),
                      _buildJumpBackCard(
                        context,
                        title: "Kohram",
                        subtitle: "Album • Dhanda Nyoliwala",
                        imageAsset: "assets/covers/kohram.jpg",
                        artworkUrl: "https://is1-ssl.mzstatic.com/image/thumb/Music221/v4/4c/54/92/4c549254-a814-eb29-5143-4c1c5e934bcd/26UM1IM01491.rgb.jpg/600x600bb.jpg",
                        previewUrl: null,
                      ),
                      _buildJumpBackCard(
                        context,
                        title: "FE!N - Baddie Hits",
                        subtitle: "Travis Scott, Playboi Carti",
                        imageAsset: "assets/covers/baddie_songs.jpg",
                        artworkUrl: "https://is1-ssl.mzstatic.com/image/thumb/Music126/v4/7d/4f/94/7d4f9468-56e1-3a2d-7186-c8088170ef58/196871341899.jpg/600x600bb.jpg",
                        previewUrl: "https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview221/v4/ce/61/9a/ce619acc-40f8-5bf0-c6d8-5649dacc5d3c/mzaf_9048266760750013994.plus.aac.p.m4a",
                      ),
                    ],
                  ),
                ),
              ),
            ],

            // Section: Your Top Artists matching UI Kit Home.png
            if (showArtistSection) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 22, 16, 14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        "Your Top Artists",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          fontFamily: 'Montserrat',
                          letterSpacing: -0.4,
                        ),
                      ),
                      Text(
                        "${topArtists.length} followed",
                        style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),

              SliverToBoxAdapter(
                child: SizedBox(
                  height: 155,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: topArtists.length,
                    itemBuilder: (context, index) {
                      final artistName = topArtists[index];
                      final avatarUrl = UserSessionService.getArtistImage(artistName);
                      return _buildArtistCircleCard(context, artistName, avatarUrl);
                    },
                  ),
                ),
              ),
            ],

            // Section: Made For [User]
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 22, 16, 14),
                child: Text(
                  cleanName != 'Kairo User' ? "Made For $cleanName" : "Made For You",
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    fontFamily: 'Montserrat',
                    letterSpacing: -0.4,
                  ),
                ),
              ),
            ),

            SliverToBoxAdapter(
              child: SizedBox(
                height: 205,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    _buildCuratedMixCard(
                      context,
                      mixTitle: "Daily Mix 1",
                      subtitle: "${topArtists.take(2).join(', ')} and more",
                      imageAsset: "assets/liked-tracks.jpg",
                      artworkUrl: "https://is1-ssl.mzstatic.com/image/thumb/Music221/v4/88/4e/29/884e290c-29ed-25d5-7b25-243b89097220/cover.jpg/600x600bb.jpg",
                      artistSeed: topArtists.first,
                      headerColor: const Color(0xFF450AF5),
                    ),
                    _buildCuratedMixCard(
                      context,
                      mixTitle: "Discover Weekly",
                      subtitle: "Your weekly mixtape of fresh music",
                      imageAsset: "assets/covers/illuminati.jpg",
                      artworkUrl: "https://is1-ssl.mzstatic.com/image/thumb/Music211/v4/ff/30/1c/ff301c54-3630-1ef8-e446-cb5ca509753e/853566706189.jpg/600x600bb.jpg",
                      artistSeed: topArtists.length > 1 ? topArtists[1] : topArtists.first,
                      headerColor: const Color(0xFF1E3264),
                    ),
                    _buildCuratedMixCard(
                      context,
                      mixTitle: "Release Radar",
                      subtitle: "Catch all the latest music from artists you follow",
                      imageAsset: "assets/covers/kalyani.jpg",
                      artworkUrl: "https://i.scdn.co/image/ab67616d0000b2738c681e9dd49d13f7d223f8bf",
                      artistSeed: topArtists.length > 2 ? topArtists[2] : topArtists.first,
                      headerColor: const Color(0xFF006450),
                    ),
                  ],
                ),
              ),
            ),

            // Bottom Spacing for Floating Mini-Player and Navigation Bar
            const SliverToBoxAdapter(
              child: SizedBox(height: 120),
            ),
          ],
        ),
      ),
    ),
  );
}

  void _showWhatsNewSheet(BuildContext context, List<String> topArtists) {
    final feedArtists = topArtists.take(4).toList();
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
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
                "What's New",
                style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold, fontFamily: 'Montserrat'),
              ),
              const SizedBox(height: 4),
              const Text(
                "Latest releases from artists you follow",
                style: TextStyle(color: Colors.white54, fontSize: 13),
              ),
              const SizedBox(height: 14),
              ...feedArtists.map((artist) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: KairoArtworkImage(
                      networkUrl: UserSessionService.getArtistImage(artist),
                      width: 48,
                      height: 48,
                      shape: BoxShape.circle,
                    ),
                    title: Text(artist, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    subtitle: const Text("Explore top tracks & recent drops", style: TextStyle(color: Colors.white60, fontSize: 12)),
                    trailing: const Icon(Icons.chevron_right_rounded, color: Colors.white54),
                    onTap: () {
                      Navigator.pop(ctx);
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PlaylistScreen(
                            title: artist,
                            subtitle: "Artist • Kairo",
                            coverImage: "assets/user-placeholder.png",
                            coverUrl: UserSessionService.getArtistImage(artist),
                            isArtist: true,
                            artistName: artist,
                          ),
                        ),
                      );
                    },
                  )),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildArtistCircleCard(BuildContext context, String artistName, String avatarUrl) {
    return Padding(
      padding: const EdgeInsets.only(right: 16.0),
      child: PressableScale(
        enableHaptic: true,
        pressedScale: 0.95,
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => PlaylistScreen(
                title: artistName,
                subtitle: "Artist • Kairo",
                coverImage: avatarUrl.startsWith('http') ? "assets/user-placeholder.png" : avatarUrl,
                coverUrl: avatarUrl.startsWith('http') ? avatarUrl : null,
                isArtist: true,
                artistName: artistName,
              ),
            ),
          );
        },
        child: SizedBox(
          width: 104,
          child: Column(
            children: [
              KairoArtworkImage(
                networkUrl: avatarUrl.startsWith('http') ? avatarUrl : null,
                assetPath: avatarUrl.startsWith('http') ? null : avatarUrl,
                width: 100,
                height: 100,
                shape: BoxShape.circle,
                fallbackIcon: Icons.person,
              ),
              const SizedBox(height: 8),
              Text(
                artistName,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'Montserrat',
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              const Text(
                "Artist",
                style: TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 11,
                  fontFamily: 'Montserrat',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilterPill(String title) {
    final isSelected = _activeFilter == title;

    return PressableScale(
      enableHaptic: true,
      pressedScale: 0.94,
      borderRadius: BorderRadius.circular(20),
      onTap: () {
        setState(() {
          _activeFilter = title;
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.vividGreen : AppTheme.surfaceCard,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? Colors.transparent : Colors.white.withValues(alpha: 0.14),
            width: 1.0,
          ),
        ),
        child: Text(
          title,
          style: TextStyle(
            color: isSelected ? Colors.black : Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.bold,
            fontFamily: 'Montserrat',
          ),
        ),
      ),
    );
  }

  Widget _buildCuratedMixCard(
    BuildContext context, {
    required String mixTitle,
    required String subtitle,
    required String imageAsset,
    String? artworkUrl,
    required String artistSeed,
    required Color headerColor,
  }) {
    final seedTracks = _quickPicks
        .where((p) => p['isLikedSongs'] != true)
        .map((p) => SearchTrack(
              id: p['title'] as String,
              title: p['title'] as String,
              artist: p['artist'] as String,
              album: mixTitle,
              artworkUrl: p['artworkUrl'] as String? ?? '',
              duration: const Duration(minutes: 3),
              previewUrl: p['previewUrl'] as String?,
            ))
        .toList();

    return Padding(
      padding: const EdgeInsets.only(right: 14.0),
      child: PressableScale(
        enableHaptic: true,
        pressedScale: 0.96,
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PlaylistScreen(
                title: mixTitle,
                subtitle: subtitle,
                coverImage: imageAsset,
                coverUrl: artworkUrl,
                headerColor: headerColor,
                isArtist: false,
                artistName: artistSeed,
                initialTracks: seedTracks,
              ),
            ),
          );
        },
        child: SizedBox(
          width: 146,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              KairoArtworkImage(
                networkUrl: artworkUrl,
                assetPath: imageAsset,
                width: 146,
                height: 146,
                borderRadius: BorderRadius.circular(6),
              ),
              const SizedBox(height: 8),
              Text(
                mixTitle,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'Montserrat',
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 11,
                  fontFamily: 'Montserrat',
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildJumpBackCard(
    BuildContext context, {
    required String title,
    required String subtitle,
    required String imageAsset,
    String? artworkUrl,
    String? previewUrl,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 14.0),
      child: PressableScale(
        enableHaptic: true,
        pressedScale: 0.96,
        onTap: () {
          _playSong(
            title: title,
            artist: subtitle,
            imageAsset: imageAsset,
            artworkUrl: artworkUrl,
            previewUrl: previewUrl,
          );
        },
        child: SizedBox(
          width: 146,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              KairoArtworkImage(
                networkUrl: artworkUrl,
                assetPath: imageAsset,
                width: 146,
                height: 146,
                borderRadius: BorderRadius.circular(6),
              ),
              const SizedBox(height: 8),
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'Montserrat',
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 11,
                  fontFamily: 'Montserrat',
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
