import 'dart:async';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme.dart';
import '../providers.dart';
import '../providers/user_session_provider.dart';
import '../models/user_account.dart';
import '../services/subscription_service.dart';
import '../widgets/subscription_paywall_modal.dart';
import '../widgets/mini_player.dart';
import '../widgets/kairo_ui.dart';
import 'playlist_screen.dart';
import 'settings_screen.dart';
import 'create_screen.dart';
import 'onboarding/signup_flow_screens.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  StreamSubscription<UserSubscription>? _subSubscription;
  UserSubscription? _subscription;
  double _cacheSizeMB = 0.0;
  String _audioQuality = "Very High (320kbps Lossless)";
  String _deviceId = "Loading...";

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    _subSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    // 1. Load subscription state
    final subService = SubscriptionService.instance;
    final sub = subService.currentSubscription ?? await subService.init();
    final devId = await subService.getDeviceId();

    // 2. Load audio quality preference
    final prefs = await SharedPreferences.getInstance();
    final savedQuality = prefs.getString('kairo_audio_quality') ?? prefs.getString('spotify_audio_quality') ?? "Very High (320kbps Lossless)";

    // 3. Compute real cache size (skipping in-flight APK download)
    double computedMb = 0.0;
    try {
      final tempDir = await getTemporaryDirectory();
      if (tempDir.existsSync()) {
        int totalBytes = 0;
        final list = tempDir.listSync(recursive: true, followLinks: false);
        for (final item in list) {
          if (item is File) {
            final base = item.uri.pathSegments.isNotEmpty ? item.uri.pathSegments.last : '';
            if (base.startsWith('kairo_update')) continue;
            totalBytes += item.lengthSync();
          }
        }
        computedMb = totalBytes / (1024 * 1024);
      }
    } catch (_) {}

    if (mounted) {
      setState(() {
        _subscription = sub;
        _deviceId = devId;
        _audioQuality = savedQuality;
        _cacheSizeMB = computedMb;
      });
    }

    // Subscribe to live subscription updates
    _subSubscription?.cancel();
    _subSubscription = subService.subscriptionStream.listen((updated) {
      if (mounted) {
        setState(() {
          _subscription = updated;
        });
      }
    });
  }

  Future<void> _clearCache() async {
    final freedMb = _cacheSizeMB;
    try {
      final tempDir = await getTemporaryDirectory();
      if (tempDir.existsSync()) {
        final list = tempDir.listSync(recursive: false);
        for (final item in list) {
          final base = item.uri.pathSegments.isNotEmpty ? item.uri.pathSegments.last : '';
          if (base.startsWith('kairo_update')) continue;
          try {
            item.deleteSync(recursive: true);
          } catch (_) {}
        }
      }
    } catch (_) {}

    if (mounted) {
      setState(() {
        _cacheSizeMB = 0.0;
      });
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF1ED760),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          content: Row(
            children: [
              const Icon(Icons.check_circle, color: Colors.black, size: 20),
              const SizedBox(width: 10),
              Text(
                "Cache cleared (${freedMb.toStringAsFixed(1)} MB freed)",
                style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final userAsync = ref.watch(currentUserProvider);
    final user = userAsync.value;

    final name = AppTheme.sanitizeDisplayName(user?.name, fallback: "Kairo User");
    final initial = AppTheme.safeInitial(name, existingInitial: user?.avatarInitial);
    final avatarColor = Color(user?.avatarColorValue ?? 0xFF1ED760);

    // Dynamic playlists from user library
    final allLibraryItems = ref.watch(userPlaylistsProvider);
    final userPlaylists = allLibraryItems.where((item) => item["type"] != "artist").toList();
    final followers = user?.followersCount ?? 0;
    final following = user?.followingCount ?? (user?.favoriteArtists.length ?? 0);

    final memberId = user?.displayMemberId ??
        (user != null && user.id.length >= 6 ? "MID-${user.id.substring(0, 6).toUpperCase()}" : "MID-KAIRO");
    final phone = (user != null && user.displayPhoneNumber.isNotEmpty) ? user.displayPhoneNumber : "Phone not linked";
    final email = (user != null && user.email.trim().isNotEmpty) ? user.email.trim() : "Not set";

    final isRevoked = _subscription?.state == SubscriptionState.revoked;
    final isSubActive = _subscription?.isActive ?? false;
    final daysRemaining = _subscription?.daysRemaining ?? 0;

    final displayPlaylists = userPlaylists;
    final playlistCount = displayPlaylists.length;

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Stack(
        children: [
          CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              // 1. Top Bar with Dynamic Ambient Gradient matching User Library.png
              SliverToBoxAdapter(
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        avatarColor.withValues(alpha: 0.85),
                        avatarColor.withValues(alpha: 0.35),
                        AppTheme.background,
                      ],
                      stops: const [0.0, 0.65, 1.0],
                    ),
                  ),
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                      child: Column(
                        children: [
                          // Top Navigation Row: Back Arrow & 3 Dots Menu
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.arrow_back, color: Colors.white, size: 26),
                                onPressed: () => Navigator.pop(context),
                              ),
                              IconButton(
                                icon: const Icon(Icons.more_horiz, color: Colors.white, size: 28),
                                onPressed: () => _showProfileOptions(context, user, name),
                              ),
                            ],
                          ),

                          const SizedBox(height: 8),

                          // Large Centered Circular Avatar matching User Library.png
                          Container(
                            width: 108,
                            height: 108,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: avatarColor,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.45),
                                  blurRadius: 20,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: Center(
                              child: Text(
                                initial,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 52,
                                  fontWeight: FontWeight.w900,
                                  fontFamily: 'Montserrat',
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 14),

                          // User Name
                          Text(
                            name,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              fontFamily: 'Montserrat',
                              letterSpacing: -0.5,
                            ),
                          ),

                          const SizedBox(height: 6),

                          // Member ID, Registered Phone & Email Details
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: Colors.black45,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: Colors.white12, width: 1),
                                ),
                                child: Text(
                                  memberId,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                              ),
                              Text(
                                phone,
                                style: const TextStyle(color: Colors.white60, fontSize: 12),
                              ),
                              const Text(
                                "•",
                                style: TextStyle(color: Colors.white24, fontSize: 12),
                              ),
                              Text(
                                email,
                                style: const TextStyle(color: Colors.white54, fontSize: 12),
                              ),
                            ],
                          ),

                          const SizedBox(height: 12),

                          // Dynamic Subscription Status Badge + Offline Renew Button
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: isRevoked
                                  ? const Color(0xFFE91429).withValues(alpha: 0.15)
                                  : (isSubActive
                                      ? const Color(0xFF1ED760).withValues(alpha: 0.12)
                                      : const Color(0xFFFFB800).withValues(alpha: 0.12)),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: isRevoked
                                    ? const Color(0xFFE91429).withValues(alpha: 0.5)
                                    : (isSubActive
                                        ? const Color(0xFF1ED760).withValues(alpha: 0.4)
                                        : const Color(0xFFFFB800).withValues(alpha: 0.4)),
                                width: 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: isRevoked
                                        ? const Color(0xFFE91429)
                                        : (isSubActive ? const Color(0xFF1ED760) : const Color(0xFFFFB800)),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  isRevoked
                                      ? "Access Revoked"
                                      : (isSubActive
                                          ? "Premium • $daysRemaining Days Left"
                                          : "Subscription Inactive"),
                                  style: TextStyle(
                                    color: isRevoked
                                        ? const Color(0xFFE91429)
                                        : (isSubActive ? const Color(0xFF1ED760) : const Color(0xFFFFB800)),
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                GestureDetector(
                                  onTap: () {
                                    if (isRevoked) {
                                      SubscriptionPaywallModal.show(context);
                                    } else {
                                      _showOfflineRenewalSheet(context, user, _subscription);
                                    }
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: isRevoked
                                          ? const Color(0xFFE91429).withValues(alpha: 0.25)
                                          : (isSubActive
                                              ? const Color(0xFF1ED760).withValues(alpha: 0.25)
                                              : const Color(0xFFFFB800).withValues(alpha: 0.25)),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      isRevoked ? "Resolve" : "Renew Plan",
                                      style: TextStyle(
                                        color: isRevoked
                                            ? const Color(0xFFE91429)
                                            : (isSubActive ? const Color(0xFF1ED760) : const Color(0xFFFFB800)),
                                        fontSize: 11,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 14),

                          // "Edit Profile" Pill Button matching User Library.png
                          SizedBox(
                            height: 34,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF282828),
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                padding: const EdgeInsets.symmetric(horizontal: 22),
                              ),
                              onPressed: () => _showEditProfileDialog(
                                context,
                                currentName: name,
                                currentPhone: phone,
                                currentColor: avatarColor.toARGB32(),
                              ),
                              child: const Text(
                                "Edit Profile",
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 22),

                          // 3 Stats in Row matching User Library.png
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              _buildStatColumn("$playlistCount", "PLAYLISTS"),
                              _buildStatColumn("$followers", "FOLLOWERS"),
                              _buildStatColumn("$following", "FOLLOWING"),
                            ],
                          ),

                          const SizedBox(height: 16),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // 2. Action Menu & Shortcuts
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                  child: Column(
                    children: [
                      _buildActionItem(
                        icon: Icons.workspace_premium_outlined,
                        iconColor: isSubActive ? const Color(0xFF1ED760) : const Color(0xFFFFB800),
                        title: "Membership Status & Renew",
                        subtitle: isSubActive
                            ? "Active • $daysRemaining days left (Offline Plan)"
                            : "Renewal Pending • Tap to view payment details",
                        onTap: () => _showOfflineRenewalSheet(context, user, _subscription),
                      ),
                      _buildActionItem(
                        icon: Icons.confirmation_number_outlined,
                        iconColor: Colors.white70,
                        title: "Redeem Voucher Code",
                        subtitle: "Activate account with an offline voucher key",
                        onTap: () => _showRedeemCodeDialog(context),
                      ),
                      _buildActionItem(
                        icon: Icons.graphic_eq,
                        iconColor: Colors.white70,
                        title: "Audio Quality",
                        subtitle: _audioQuality,
                        onTap: () => _showAudioQualitySheet(context),
                      ),
                      _buildActionItem(
                        icon: Icons.folder_outlined,
                        iconColor: Colors.white70,
                        title: "Offline Storage & Cache",
                        subtitle: "${_cacheSizeMB.toStringAsFixed(1)} MB cached • Tap to clear",
                        onTap: _clearCache,
                      ),
                      _buildActionItem(
                        icon: Icons.history,
                        iconColor: Colors.white70,
                        title: "Listening History",
                        subtitle: "Recently played tracks with 1-tap playback",
                        onTap: () => _showRecentsSheet(context),
                      ),
                      _buildActionItem(
                        icon: Icons.switch_account_outlined,
                        iconColor: Colors.white70,
                        title: "Switch Account",
                        subtitle: "Manage multiple Kairo profiles on this device",
                        onTap: () => _showSwitchAccountSheet(context),
                      ),
                      _buildActionItem(
                        icon: Icons.settings_outlined,
                        iconColor: Colors.white70,
                        title: "Settings and Privacy",
                        subtitle: "DJ Crossfade, SponsorBlock, Normalization, Updates",
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => const SettingsScreen()),
                          );
                        },
                      ),
                      _buildActionItem(
                        icon: Icons.logout,
                        iconColor: const Color(0xFFE91429),
                        title: "Log Out",
                        subtitle: "Log out of $name",
                        titleColor: const Color(0xFFE91429),
                        onTap: () => _confirmLogout(context, name),
                      ),
                    ],
                  ),
                ),
              ),

              const SliverToBoxAdapter(
                child: Divider(color: Colors.white12, thickness: 1, indent: 16, endIndent: 16),
              ),

              // 3. "Playlists" Section Header matching User Library.png
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        "Playlists",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          fontFamily: 'Montserrat',
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add, color: Colors.white70, size: 24),
                        tooltip: "Create playlist",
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

              // Playlists List matching User Library.png
              if (displayPlaylists.isEmpty)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                    child: Text(
                      "No playlists in your library yet. Tap + above to create one.",
                      style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                    ),
                  ),
                )
              else
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final pl = displayPlaylists[index];
                      final title = pl["title"] as String? ?? "Playlist";
                      final isLikedPl = pl["isLiked"] == true || title.toLowerCase() == "liked songs";
                      final count = isLikedPl
                          ? (user?.likedTracks.length ?? 0)
                          : ((pl["tracks"] as List?)?.length ?? 0);
                      final subtitle = "$count ${count == 1 ? 'song' : 'songs'}";
                      final image = pl["image"] as String? ?? "assets/liked-tracks.jpg";

                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        leading: KairoArtworkImage(
                          networkUrl: image.startsWith('http') ? image : null,
                          assetPath: image.startsWith('http') ? null : image,
                          width: 52,
                          height: 52,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        title: Text(
                          title,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        subtitle: Text(
                          subtitle,
                          style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                        ),
                        trailing: const Icon(Icons.chevron_right, color: Colors.white38, size: 22),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => PlaylistScreen(
                                title: title,
                                subtitle: "Playlist • $name",
                                coverImage: image.startsWith('http') ? "assets/liked-tracks.jpg" : image,
                                coverUrl: image.startsWith('http') ? image : null,
                              ),
                            ),
                          );
                        },
                      );
                    },
                    childCount: displayPlaylists.length > 4 ? 4 : displayPlaylists.length,
                  ),
                ),

              // "See all playlists" Row matching User Library.png
              SliverToBoxAdapter(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  title: const Text(
                    "See all playlists",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right, color: Colors.white38, size: 22),
                  onTap: () {
                    Navigator.of(context).popUntil((r) => r.isFirst);
                    KairoNavActions.switchTab?.call(2);
                  },
                ),
              ),

              const SliverToBoxAdapter(
                child: SizedBox(height: 120),
              ),
            ],
          ),

          // Mini Player Docked at Bottom
          const Positioned(
            left: 8,
            right: 8,
            bottom: 8,
            child: SafeArea(
              top: false,
              child: MiniPlayer(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatColumn(String count, String label) {
    return Column(
      children: [
        Text(
          count,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w900,
            fontFamily: 'Montserrat',
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white60,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.8,
          ),
        ),
      ],
    );
  }

  Widget _buildActionItem({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    Color? titleColor,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 2.0),
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: const Color(0xFF282828),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: iconColor, size: 22),
      ),
      title: Text(
        title,
        style: TextStyle(
          color: titleColor ?? Colors.white,
          fontSize: 15,
          fontWeight: FontWeight.bold,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: const Icon(Icons.chevron_right, color: Colors.white38, size: 20),
      onTap: onTap,
    );
  }

  // ==========================================
  // OFFLINE RENEWAL BOTTOM SHEET
  // ==========================================
  void _showOfflineRenewalSheet(BuildContext context, UserAccount? user, UserSubscription? sub) {
    final memberId = user?.displayMemberId ?? "MID-KAIRO";
    final phone = (user != null && user.displayPhoneNumber.isNotEmpty) ? user.displayPhoneNumber : "Not linked";
    final isRevoked = sub?.state == SubscriptionState.revoked;
    final isSubActive = sub?.isActive ?? false;
    final daysRemaining = sub?.daysRemaining ?? 0;
    final pricing = SubscriptionService.instance.pricing;
    final redeemController = TextEditingController();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1E1E1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        bool isRedeeming = false;
        String? redeemError;

        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 16,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          "Kairo Premium Renewal",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Montserrat',
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: isRevoked
                              ? const Color(0xFFE91429).withValues(alpha: 0.2)
                              : (isSubActive
                                  ? const Color(0xFF1ED760).withValues(alpha: 0.2)
                                  : const Color(0xFFFFB800).withValues(alpha: 0.2)),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isRevoked
                                ? const Color(0xFFE91429)
                                : (isSubActive ? const Color(0xFF1ED760) : const Color(0xFFFFB800)),
                            width: 1,
                          ),
                        ),
                        child: Text(
                          isRevoked ? "REVOKED" : (isSubActive ? "ACTIVE • ${daysRemaining}d" : "PENDING"),
                          style: TextStyle(
                            color: isRevoked
                                ? const Color(0xFFE91429)
                                : (isSubActive ? const Color(0xFF1ED760) : const Color(0xFFFFB800)),
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.white70, size: 22),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    "Members pay offline. Share your Device ID or Phone Number with your administrator to activate or extend your plan.",
                    style: TextStyle(color: Colors.white60, fontSize: 13, height: 1.4),
                  ),

                  const SizedBox(height: 18),

                  // Member Credentials Card with 1-Tap Copy
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF282828),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white12, width: 1),
                    ),
                    child: Column(
                      children: [
                        _buildCredentialRow(
                          label: "Member ID",
                          value: memberId,
                          onCopy: () {
                            Clipboard.setData(ClipboardData(text: memberId));
                            HapticFeedback.lightImpact();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text("Member ID copied to clipboard")),
                            );
                          },
                        ),
                        const Divider(color: Colors.white12, height: 20),
                        _buildCredentialRow(
                          label: "Phone Number",
                          value: phone,
                          onCopy: () {
                            Clipboard.setData(ClipboardData(text: phone));
                            HapticFeedback.lightImpact();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text("Phone number copied to clipboard")),
                            );
                          },
                        ),
                        const Divider(color: Colors.white12, height: 20),
                        _buildCredentialRow(
                          label: "Device Token ID",
                          value: _deviceId,
                          onCopy: () {
                            Clipboard.setData(ClipboardData(text: _deviceId));
                            HapticFeedback.lightImpact();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text("Device ID copied to clipboard")),
                            );
                          },
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 18),

                  // Offline Plan Rates
                  const Text(
                    "Official Plan Rates (INR ₹)",
                    style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),

                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildPlanRateChip("1 Month", "₹${pricing.price1m}", "Daily Access"),
                        const SizedBox(width: 8),
                        _buildPlanRateChip("2 Months", "₹${pricing.price2m}", "Standard"),
                        const SizedBox(width: 8),
                        _buildPlanRateChip("3 Months", "₹${pricing.price3m}", "Most Popular", isHighlight: true),
                        const SizedBox(width: 8),
                        _buildPlanRateChip("6 Months", "₹${pricing.price6m}", "Best Value"),
                        const SizedBox(width: 8),
                        _buildPlanRateChip("1 Year", "₹${pricing.price1y}", "Annual VIP"),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Redeem Code Section
                  const Text(
                    "Have an Offline Activation Voucher?",
                    style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),

                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: redeemController,
                          textCapitalization: TextCapitalization.characters,
                          style: const TextStyle(color: Colors.white, fontSize: 14, letterSpacing: 1.0),
                          decoration: InputDecoration(
                            hintText: "e.g. SP-3M-20261231-A1B2C3D4",
                            hintStyle: const TextStyle(color: Colors.white30, fontSize: 12),
                            filled: true,
                            fillColor: const Color(0xFF282828),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1ED760),
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: isRedeeming
                            ? null
                            : () async {
                                final key = redeemController.text.trim();
                                if (key.isEmpty) return;
                                setSheetState(() {
                                  isRedeeming = true;
                                  redeemError = null;
                                });
                                final result = await SubscriptionService.instance.redeemVoucherCode(key);
                                if (!ctx.mounted) return;
                                setSheetState(() {
                                  isRedeeming = false;
                                });
                                if (result.success) {
                                  Navigator.pop(ctx);
                                  HapticFeedback.mediumImpact();
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      backgroundColor: const Color(0xFF1ED760),
                                      content: Text(
                                        result.message,
                                        style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  );
                                } else {
                                  setSheetState(() {
                                    redeemError = result.message;
                                  });
                                }
                              },
                        child: isRedeeming
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                            : const Text("Redeem", style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),

                  if (redeemError != null) ...[
                    const SizedBox(height: 6),
                    Text(redeemError!, style: const TextStyle(color: Color(0xFFE91429), fontSize: 12)),
                  ],

                  const SizedBox(height: 16),

                  // Refresh Button
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Colors.white24),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      icon: const Icon(Icons.refresh, color: Colors.white, size: 18),
                      label: const Text(
                        "Check Live Status from Admin",
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      onPressed: () async {
                        final refreshed = await SubscriptionService.instance.refreshSubscriptionState();
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                refreshed.isActive
                                    ? "Premium Active! (${refreshed.daysRemaining} days remaining)"
                                    : (SubscriptionService.instance.isOffline
                                        ? "You're offline. Reconnect or redeem an activation key."
                                        : "Renewal still pending on admin records."),
                              ),
                              backgroundColor: refreshed.isActive ? const Color(0xFF1ED760) : Colors.orangeAccent,
                            ),
                          );
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  ).whenComplete(redeemController.dispose);
  }

  Widget _buildCredentialRow({
    required String label,
    required String value,
    required VoidCallback onCopy,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: Colors.white54, fontSize: 11, fontWeight: FontWeight.bold)),
            const SizedBox(height: 2),
            Text(value, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
          ],
        ),
        IconButton(
          icon: const Icon(Icons.copy, color: Color(0xFF1ED760), size: 18),
          onPressed: onCopy,
          tooltip: "Copy $label",
        ),
      ],
    );
  }

  Widget _buildPlanRateChip(String title, String price, String badge, {bool isHighlight = false}) {
    return Container(
      width: 104,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: isHighlight ? const Color(0xFF1ED760).withValues(alpha: 0.15) : const Color(0xFF282828),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isHighlight ? const Color(0xFF1ED760) : Colors.white12,
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(price, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text(badge, style: TextStyle(color: isHighlight ? const Color(0xFF1ED760) : Colors.white38, fontSize: 9, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  // ==========================================
  // DIRECT REDEEM CODE DIALOG
  // ==========================================
  void _showRedeemCodeDialog(BuildContext context) {
    final controller = TextEditingController();
    bool isRedeeming = false;
    String? errorText;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          backgroundColor: const Color(0xFF282828),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text(
            "Redeem Voucher Key",
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "Enter the offline activation key provided upon offline payment renewal:",
                style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.35),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                textCapitalization: TextCapitalization.characters,
                style: const TextStyle(color: Colors.white, fontSize: 14, letterSpacing: 0.8),
                decoration: InputDecoration(
                  hintText: "SP-3M-20261231-XXXXXXXX",
                  hintStyle: const TextStyle(color: Colors.white30, fontSize: 12),
                  filled: true,
                  fillColor: const Color(0xFF383838),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                ),
              ),
              if (errorText != null) ...[
                const SizedBox(height: 8),
                Text(errorText!, style: const TextStyle(color: Color(0xFFE91429), fontSize: 12)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text("Cancel", style: TextStyle(color: Colors.white60)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1ED760)),
              onPressed: isRedeeming
                  ? null
                  : () async {
                      final key = controller.text.trim();
                      if (key.isEmpty) return;
                      setDlgState(() {
                        isRedeeming = true;
                        errorText = null;
                      });
                      final result = await SubscriptionService.instance.redeemVoucherCode(key);
                      if (!ctx.mounted) return;
                      setDlgState(() {
                        isRedeeming = false;
                      });
                      if (result.success) {
                        Navigator.pop(ctx);
                        HapticFeedback.mediumImpact();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            backgroundColor: const Color(0xFF1ED760),
                            content: Text(
                              result.message,
                              style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
                            ),
                          ),
                        );
                      } else {
                        setDlgState(() {
                          errorText = result.message;
                        });
                      }
                    },
              child: isRedeeming
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                  : const Text("Redeem", style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // AUDIO QUALITY QUICK TOGGLE SHEET
  // ==========================================
  void _showAudioQualitySheet(BuildContext context) {
    const qualities = [
      "Very High (320kbps Lossless)",
      "High (160kbps)",
      "Normal (96kbps)",
      "Automatic (Recommended)",
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20.0, vertical: 8.0),
                child: Text(
                  "Streaming Audio Quality",
                  style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
              ...qualities.map((q) {
                final isSelected = _audioQuality == q;
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  title: Text(
                    q,
                    style: TextStyle(
                      color: isSelected ? const Color(0xFF1ED760) : Colors.white,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                  trailing: isSelected ? const Icon(Icons.check, color: Color(0xFF1ED760)) : null,
                  onTap: () async {
                    setState(() => _audioQuality = q);
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setString('kairo_audio_quality', q);
                    if (ctx.mounted) Navigator.pop(ctx);
                    HapticFeedback.selectionClick();
                  },
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // EDIT PROFILE DIALOG
  // ==========================================
  void _showEditProfileDialog(
    BuildContext context, {
    required String currentName,
    required String currentPhone,
    required int currentColor,
  }) {
    final nameController = TextEditingController(text: currentName);
    final phoneController = TextEditingController(text: currentPhone);
    int selectedColor = currentColor;

    final colors = [
      0xFF1ED760, // Spotify Green
      0xFF509BF5, // Blue
      0xFFE91429, // Red
      0xFFBA5D00, // Orange
      0xFF8400E7, // Purple
      0xFFE8115B, // Pink
      0xFFC78461, // Terracotta
      0xFF006450, // Teal
    ];

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF282828),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text("Edit Profile", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text("Display Name", style: TextStyle(color: Colors.white70, fontSize: 12)),
                const SizedBox(height: 6),
                TextField(
                  controller: nameController,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: const Color(0xFF3E3E3E),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 14),
                const Text("Registered Phone Number", style: TextStyle(color: Colors.white70, fontSize: 12)),
                const SizedBox(height: 6),
                TextField(
                  controller: phoneController,
                  keyboardType: TextInputType.phone,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: const Color(0xFF3E3E3E),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 16),
                const Text("Avatar Color Theme", style: TextStyle(color: Colors.white70, fontSize: 12)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: colors.map((col) {
                    final isSelected = selectedColor == col;
                    return GestureDetector(
                      onTap: () => setDialogState(() => selectedColor = col),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(col),
                          border: isSelected ? Border.all(color: Colors.white, width: 2.5) : null,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text("Cancel", style: TextStyle(color: Colors.white70)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1ED760)),
              onPressed: () async {
                final newName = nameController.text.trim();
                final newPhone = phoneController.text.trim();
                if (newName.isNotEmpty) {
                  await ref.read(currentUserProvider.notifier).updateProfile(
                    name: newName,
                    phoneNumber: newPhone,
                    avatarColorValue: selectedColor,
                  );
                }
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text("Save", style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // SWITCH ACCOUNT SHEET
  // ==========================================
  void _showSwitchAccountSheet(BuildContext context) {
    final accounts = ref.read(allAccountsProvider);
    final activeUser = ref.read(currentUserProvider).value;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text("Switch account", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              if (accounts.isNotEmpty)
                ...accounts.map((acc) {
                  final isActive = activeUser?.id == acc.id;
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: Color(acc.avatarColorValue)),
                      child: Center(
                        child: Text(
                          acc.avatarInitial,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    title: Text(acc.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    subtitle: Text(
                      isActive ? "Active Profile" : acc.email,
                      style: TextStyle(color: isActive ? const Color(0xFF1ED760) : Colors.white54, fontSize: 12),
                    ),
                    trailing: isActive ? const Icon(Icons.check_circle, color: Color(0xFF1ED760)) : null,
                    onTap: () async {
                      if (!isActive) {
                        await ref.read(currentUserProvider.notifier).switchAccount(acc.id);
                      }
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                  );
                }),
              const Divider(color: Colors.white12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.add_circle_outline, color: Colors.white, size: 28),
                title: const Text("Add another Kairo account", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const SignupEmailScreen()),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // LISTENING HISTORY SHEET
  // ==========================================
  void _showRecentsSheet(BuildContext context) {
    final queue = ref.read(playbackQueueProvider);
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF181818),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Container(
        height: MediaQuery.of(context).size.height * 0.75,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text("Listening History", style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white70),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.builder(
                  itemCount: queue.length,
                  itemBuilder: (c, i) {
                    final t = queue[i];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: (t.artworkUrl != null && t.artworkUrl!.isNotEmpty)
                            ? Image.network(
                                t.artworkUrl!,
                                width: 48,
                                height: 48,
                                fit: BoxFit.cover,
                                errorBuilder: (c, e, s) => (t.assetArtwork != null)
                                    ? Image.asset(t.assetArtwork!, width: 48, height: 48, fit: BoxFit.cover)
                                    : Container(width: 48, height: 48, color: const Color(0xFF282828), child: const Icon(Icons.music_note, color: Colors.white54, size: 22)),
                              )
                            : (t.assetArtwork != null)
                                ? Image.asset(t.assetArtwork!, width: 48, height: 48, fit: BoxFit.cover)
                                : Container(width: 48, height: 48, color: const Color(0xFF282828), child: const Icon(Icons.music_note, color: Colors.white54, size: 22)),
                      ),
                      title: Text(t.title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold), maxLines: 1),
                      subtitle: Text(t.artist, style: const TextStyle(color: Colors.white54, fontSize: 13), maxLines: 1),
                      trailing: const Icon(Icons.play_arrow, color: Color(0xFF1ED760)),
                      onTap: () {
                        ref.read(playbackQueueProvider.notifier).playIndex(i);
                        Navigator.pop(ctx);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // 3-DOTS PROFILE OPTIONS
  // ==========================================
  void _showProfileOptions(BuildContext context, UserAccount? user, String name) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF222222),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.share, color: Colors.white),
                title: const Text("Share Profile", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                onTap: () {
                  Navigator.pop(ctx);
                  Clipboard.setData(ClipboardData(text: "https://kairo.app/user/${user?.id ?? 'profile'}"));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text("Profile link copied for $name")),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.workspace_premium_outlined, color: Color(0xFF1ED760)),
                title: const Text("Membership & Offline Renewal", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                onTap: () {
                  Navigator.pop(ctx);
                  _showOfflineRenewalSheet(context, user, _subscription);
                },
              ),
              ListTile(
                leading: const Icon(Icons.switch_account_outlined, color: Colors.white),
                title: const Text("Switch Account", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                onTap: () {
                  Navigator.pop(ctx);
                  _showSwitchAccountSheet(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.logout, color: Color(0xFFE91429)),
                title: Text("Log out of $name", style: const TextStyle(color: Color(0xFFE91429), fontWeight: FontWeight.bold)),
                onTap: () {
                  Navigator.pop(ctx);
                  _confirmLogout(context, name);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _confirmLogout(BuildContext context, String name) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF282828),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text("Log Out", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Text("Are you sure you want to log out of $name?", style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Cancel", style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFE91429)),
            onPressed: () async {
              Navigator.pop(ctx);
              await ref.read(currentUserProvider.notifier).logout();
              if (context.mounted) {
                Navigator.of(context).popUntil((route) => route.isFirst);
              }
            },
            child: const Text("Log Out", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}
