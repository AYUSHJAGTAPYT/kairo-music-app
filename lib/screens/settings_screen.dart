import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme.dart';
import '../widgets/mini_player.dart';
import 'profile_screen.dart';
import '../widgets/listening_on_modal.dart';
import '../providers/user_session_provider.dart';
import '../providers/language_provider.dart';
import 'onboarding/signup_flow_screens.dart';
import '../services/app_update_service.dart';
import '../services/subscription_service.dart';
import '../widgets/update_modal.dart';
import '../services/sponsorblock_service.dart';
import '../services/playback_effects_service.dart';
import '../services/audio_player_service.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _dataSaver = false;
  bool _explicitContent = true;
  bool _gaplessPlayback = true;
  bool _carMode = false;
  bool _keepScreenOn = false;
  bool _privateSession = false;
  bool _friendActivity = true;
  String _audioQuality = "Very High (320kbps Lossless)";
  bool _isCheckingUpdate = false;
  bool _canvasEnabled = true;
  String _videoQuality = "Auto (720p HD)";
  double? _cacheMb;
  int _crossfadeSeconds = PlaybackEffectsService().crossfadeSeconds;
  bool _normalizeVolume = PlaybackEffectsService().normalizeVolume;
  SpotifyVolumeLevel _volumeLevel = PlaybackEffectsService().volumeLevel;
  bool _sponsorBlockEnabled = SponsorBlockService().isEnabled;

  @override
  void initState() {
    super.initState();
    _crossfadeSeconds = PlaybackEffectsService().crossfadeSeconds;
    _normalizeVolume = PlaybackEffectsService().normalizeVolume;
    _volumeLevel = PlaybackEffectsService().volumeLevel;
    _sponsorBlockEnabled = SponsorBlockService().isEnabled;
    _loadSettings();
    _computeCacheSize();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _dataSaver = prefs.getBool('kairo_data_saver') ?? false;
      _explicitContent = prefs.getBool('kairo_explicit_content') ?? true;
      _gaplessPlayback = prefs.getBool('kairo_gapless_playback') ?? true;
      _carMode = prefs.getBool('kairo_car_mode') ?? false;
      _keepScreenOn = prefs.getBool('kairo_keep_screen_on') ?? false;
      _privateSession = prefs.getBool('kairo_private_session') ?? false;
      _friendActivity = prefs.getBool('kairo_friend_activity') ?? true;
      _canvasEnabled = prefs.getBool('kairo_canvas_enabled') ?? true;
      _audioQuality = prefs.getString('kairo_audio_quality') ??
          prefs.getString('spotify_audio_quality') ??
          "Very High (320kbps Lossless)";
      _videoQuality = prefs.getString('kairo_video_quality') ?? "Auto (720p HD)";
    });
  }

  Future<void> _saveBool(String key, bool val) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, val);
  }

  Future<void> _saveString(String key, String val) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, val);
  }

  Future<void> _computeCacheSize() async {
    try {
      final tempDir = await getTemporaryDirectory();
      int totalBytes = 0;
      if (tempDir.existsSync()) {
        for (final entry in tempDir.listSync(recursive: true, followLinks: false)) {
          if (entry is File) {
            final base = entry.uri.pathSegments.isNotEmpty ? entry.uri.pathSegments.last : '';
            if (base.startsWith('kairo_update')) continue;
            totalBytes += entry.lengthSync();
          }
        }
      }
      if (mounted) {
        setState(() => _cacheMb = totalBytes / (1024 * 1024));
      }
    } catch (_) {
      if (mounted) setState(() => _cacheMb = 0.0);
    }
  }

  Future<void> _clearCache() async {
    final freedMb = _cacheMb ?? 0.0;
    try {
      final tempDir = await getTemporaryDirectory();
      if (tempDir.existsSync()) {
        for (final entry in tempDir.listSync(recursive: false)) {
          final base = entry.uri.pathSegments.isNotEmpty ? entry.uri.pathSegments.last : '';
          if (base.startsWith('kairo_update')) continue;
          try {
            entry.deleteSync(recursive: true);
          } catch (_) {}
        }
      }
    } catch (_) {}
    await _computeCacheSize();
    if (mounted) {
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Cache cleared (${freedMb.toStringAsFixed(1)} MB freed)")),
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
    final email = (user?.email != null && user!.email.trim().isNotEmpty) ? user.email.trim() : "Not set";
    final sub = SubscriptionService.instance.currentSubscription;
    final planLabel = (sub != null && sub.isActive) ? sub.planDisplayTitle : "Free Tier";

    final strings = ref.watch(appStringsProvider);
    final currentLang = ref.watch(appLanguageProvider);
    final musicLangs = ref.watch(musicLanguagesProvider);

    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white, size: 24),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          strings.settingsTitle,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
            fontFamily: 'Montserrat',
          ),
        ),
        centerTitle: true,
      ),
      body: Stack(
        children: [
          ListView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            children: [
              // User Profile Header matching Settings.png
              GestureDetector(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const ProfileScreen()),
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12.0),
                  child: Row(
                    children: [
                      Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: avatarColor,
                        ),
                        child: Center(
                          child: Text(
                            initial,
                            style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                fontFamily: 'Montserrat',
                              ),
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              "View Profile",
                              style: TextStyle(color: Colors.white54, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right, color: Colors.white38, size: 24),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Setting Items matching Settings.png 1:1
              _buildSettingItem(
                title: strings.account,
                subtitle: "$name • $planLabel",
                onTap: () => _showAccountInfo(context, name, email, planLabel),
              ),

              _buildSwitchItem(
                title: strings.dataSaver,
                subtitle: strings.dataSaverSubtitle,
                value: _dataSaver,
                onChanged: (val) {
                  setState(() => _dataSaver = val);
                  _saveBool('kairo_data_saver', val);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text("${strings.dataSaver} ${val ? 'enabled' : 'disabled'}")),
                  );
                },
              ),

              _buildSettingItem(
                title: strings.languages,
                subtitle: "${currentLang.englishName} (${currentLang.nativeName}) • ${musicLangs.length} music languages",
                onTap: () => _showLanguagePicker(context),
              ),

              _buildSwitchItem(
                title: strings.playback,
                subtitle: strings.playbackSubtitle,
                value: _gaplessPlayback,
                onChanged: (val) {
                  setState(() => _gaplessPlayback = val);
                  _saveBool('kairo_gapless_playback', val);
                },
              ),

              // Crossfade (0s - 12s) matching Settings.png
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 4.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          "Crossfade",
                          style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
                        ),
                        Text(
                          _crossfadeSeconds == 0 ? "Off" : "${_crossfadeSeconds}s",
                          style: TextStyle(
                            color: _crossfadeSeconds == 0 ? Colors.white54 : const Color(0xFF1ED760),
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      "Allows you to crossfade between songs",
                      style: TextStyle(color: Colors.white54, fontSize: 13),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Text("Off", style: TextStyle(color: Colors.white38, fontSize: 11)),
                        Expanded(
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 3,
                              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                              activeTrackColor: const Color(0xFF1ED760),
                              inactiveTrackColor: Colors.white24,
                              thumbColor: Colors.white,
                            ),
                            child: Slider(
                              value: _crossfadeSeconds.toDouble(),
                              min: 0,
                              max: 12,
                              divisions: 12,
                              onChanged: (val) {
                                final secs = val.round();
                                setState(() => _crossfadeSeconds = secs);
                                PlaybackEffectsService().setCrossfadeSeconds(secs);
                              },
                            ),
                          ),
                        ),
                        const Text("12s", style: TextStyle(color: Colors.white38, fontSize: 11)),
                      ],
                    ),
                  ],
                ),
              ),

              _buildSwitchItem(
                title: "Normalize volume",
                subtitle: "Set the same volume level for all tracks",
                value: _normalizeVolume,
                onChanged: (val) {
                  setState(() => _normalizeVolume = val);
                  PlaybackEffectsService().setNormalizeVolume(val, AudioPlayerService().player);
                },
              ),

              _buildSettingItem(
                title: "Volume level",
                subtitle: PlaybackEffectsService().volumeLevelLabel,
                onTap: () => _showVolumeLevelPicker(context),
              ),

              _buildSwitchItem(
                title: "SponsorBlock",
                subtitle: "Auto-skip non-music dialogue, video intros and credits",
                value: _sponsorBlockEnabled,
                onChanged: (val) {
                  setState(() => _sponsorBlockEnabled = val);
                  SponsorBlockService().setEnabled(val);
                },
              ),

              _buildSwitchItem(
                title: "Canvas",
                subtitle: "Display short, looping visuals on tracks",
                value: _canvasEnabled,
                onChanged: (val) {
                  setState(() => _canvasEnabled = val);
                  _saveBool('kairo_canvas_enabled', val);
                },
              ),

              _buildSwitchItem(
                title: strings.explicitContent,
                subtitle: strings.explicitContentSubtitle,
                value: _explicitContent,
                onChanged: (val) {
                  setState(() => _explicitContent = val);
                  _saveBool('kairo_explicit_content', val);
                },
              ),

              _buildSettingItem(
                title: strings.devices,
                subtitle: strings.devicesSubtitle,
                onTap: () => ListeningOnModal.show(context),
              ),

              _buildSettingItem(
                title: strings.carMode,
                subtitle: _carMode ? "Enabled" : strings.carModeSubtitle,
                onTap: () => _showCarModeModal(context),
              ),

              _buildSettingItem(
                title: strings.social,
                subtitle: _privateSession ? "Private session active" : "Friend activity enabled",
                onTap: () => _showSocialModal(context),
              ),

              _buildSettingItem(
                title: strings.audioQuality,
                subtitle: "Streaming: $_audioQuality",
                onTap: () => _showAudioQualityPicker(context),
              ),

              _buildSettingItem(
                title: "Video Quality",
                subtitle: "Streaming: $_videoQuality",
                onTap: () => _showVideoQualityPicker(context),
              ),

              _buildSettingItem(
                title: strings.storage,
                subtitle: _cacheMb == null
                    ? "Calculating cache... • Clear cache"
                    : "${_cacheMb!.toStringAsFixed(1)} MB cached • Tap to clear cache",
                onTap: _clearCache,
              ),

              const SizedBox(height: 16),
              const Divider(color: Colors.white12),
              const SizedBox(height: 16),

              // Switch Account Row
              _buildSettingItem(
                title: strings.switchAccount,
                subtitle: "Use a different profile on this device",
                onTap: () => _showSwitchAccountSheet(context),
              ),

              const SizedBox(height: 24),

              // "Log out of [name]" Button
              Center(
                child: SizedBox(
                  width: 220,
                  height: 46,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Colors.white70, width: 1.2),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    onPressed: () => _handleLogout(name),
                    child: Text(
                      "${strings.logout} ($name)",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // "Delete Account & Personal Data" (Prompt 2 Data Deletion Compliance)
              Center(
                child: TextButton(
                  onPressed: () => _confirmDeleteAccount(user?.id ?? ''),
                  child: const Text(
                    "Delete account & personal data",
                    style: TextStyle(
                      color: Colors.redAccent,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 24),

              // Updates & Version Section (GitHub OTA Channel)
              _buildSectionHeader("UPDATES & ABOUT"),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: const Color(0xFF1ED760).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Center(
                    child: Icon(Icons.system_update_alt, color: Color(0xFF1ED760), size: 20),
                  ),
                ),
                title: const Text(
                  "Check for updates",
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                ),
                subtitle: const Text(
                  "v${AppUpdateService.currentVersion} • GitHub OTA Channel",
                  style: TextStyle(color: Colors.white54, fontSize: 13),
                ),
                trailing: _isCheckingUpdate
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF1ED760)),
                        ),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.settings_outlined, color: Colors.white38, size: 20),
                            tooltip: "Configure GitHub Repo",
                            onPressed: _showUpdateChannelSettings,
                          ),
                          const Icon(Icons.chevron_right, color: Colors.white38),
                        ],
                      ),
                onTap: _isCheckingUpdate ? null : _handleCheckForUpdates,
              ),

              const SizedBox(height: 16),

              // Spotify Version Display
              Center(
                child: GestureDetector(
                  onLongPress: _showUpdateChannelSettings,
                  child: const Text(
                    "Kairo for Android\nVersion ${AppUpdateService.currentVersion}+${AppUpdateService.currentBuildNumber} (Release)\nTap above or long-press to manage OTA channel",
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white38, fontSize: 11, height: 1.4),
                  ),
                ),
              ),

              const SizedBox(height: 120),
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

  void _handleLogout(String name) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF282828),
        title: Text("Log out of $name?", style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: const Text(
          "You will be returned to the Kairo welcome screen. All your playlists and settings will remain safely stored on this device.",
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Cancel", style: TextStyle(color: Colors.white70)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFE91429)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("Log out", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await ref.read(currentUserProvider.notifier).logout();
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    }
  }

  void _confirmDeleteAccount(String accountId) async {
    if (accountId.isEmpty) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF282828),
        title: const Text("Delete account permanently?", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: const Text(
          "This will permanently delete your Kairo account, personalized playlists, and listening history from this device. This action cannot be undone.",
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Cancel", style: TextStyle(color: Colors.white70)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFE91429)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("Delete permanently", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await ref.read(currentUserProvider.notifier).deleteAccount(accountId);
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    }
  }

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

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.0,
          fontFamily: 'Montserrat',
        ),
      ),
    );
  }

  Widget _buildSettingItem({
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: 4),
      title: Text(
        title,
        style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(color: Colors.white54, fontSize: 13),
      ),
      trailing: const Icon(Icons.chevron_right, color: Colors.white38, size: 22),
      onTap: onTap,
    );
  }

  Widget _buildSwitchItem({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: 4),
      title: Text(
        title,
        style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(color: Colors.white54, fontSize: 13),
      ),
      activeThumbColor: const Color(0xFF1ED760),
      value: value,
      onChanged: onChanged,
    );
  }

  void _showAccountInfo(BuildContext context, String name, String email, String planLabel) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF282828),
        title: const Text("Account Details", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Username: $name", style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 8),
            Text("Email: $email", style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 8),
            Text("Plan: $planLabel", style: const TextStyle(color: Color(0xFF1ED760), fontFeatures: [FontFeature.tabularFigures()])),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("OK", style: TextStyle(color: Color(0xFF1ED760), fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showAudioQualityPicker(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF222222),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16.0),
              child: Text("Streaming Audio Quality", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            ),
            ...["Automatic (Recommended)", "Normal (96kbps)", "High (160kbps)", "Very High (320kbps Lossless)"].map((q) => ListTile(
              title: Text(q, style: TextStyle(color: _audioQuality == q ? const Color(0xFF1ED760) : Colors.white)),
              trailing: _audioQuality == q ? const Icon(Icons.check, color: Color(0xFF1ED760)) : null,
              onTap: () {
                setState(() => _audioQuality = q);
                _saveString('kairo_audio_quality', q);
                Navigator.pop(ctx);
              },
            )),
          ],
        ),
      ),
    );
  }

  void _showVideoQualityPicker(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF222222),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16.0),
              child: Text("Video Streaming Quality", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            ),
            ...["Auto (720p HD)", "Medium (480p)", "Data Saver (360p)"].map((q) => ListTile(
              title: Text(q, style: TextStyle(color: _videoQuality == q ? const Color(0xFF1ED760) : Colors.white)),
              trailing: _videoQuality == q ? const Icon(Icons.check, color: Color(0xFF1ED760)) : null,
              onTap: () {
                setState(() => _videoQuality = q);
                _saveString('kairo_video_quality', q);
                Navigator.pop(ctx);
              },
            )),
          ],
        ),
      ),
    );
  }

  void _showVolumeLevelPicker(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF222222),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16.0),
              child: Text("Volume Level Normalization", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            ),
            ...[
              {'level': SpotifyVolumeLevel.quiet, 'title': 'Quiet', 'sub': 'Preserves full dynamics • Recommended for night'},
              {'level': SpotifyVolumeLevel.normal, 'title': 'Normal', 'sub': 'Balanced 85% • Recommended for most tracks'},
              {'level': SpotifyVolumeLevel.loud, 'title': 'Loud', 'sub': 'Full gain • Ideal for workouts & loud environments'},
            ].map((item) {
              final lvl = item['level'] as SpotifyVolumeLevel;
              final isSel = _volumeLevel == lvl;
              return ListTile(
                title: Text(item['title'] as String, style: TextStyle(color: isSel ? const Color(0xFF1ED760) : Colors.white, fontWeight: FontWeight.w600)),
                subtitle: Text(item['sub'] as String, style: const TextStyle(color: Colors.white54, fontSize: 12)),
                trailing: isSel ? const Icon(Icons.check, color: Color(0xFF1ED760)) : null,
                onTap: () {
                  setState(() => _volumeLevel = lvl);
                  PlaybackEffectsService().setVolumeLevel(lvl, AudioPlayerService().player);
                  Navigator.pop(ctx);
                },
              );
            }),
          ],
        ),
      ),
    );
  }

  void _showLanguagePicker(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Consumer(
        builder: (ctx, ref, _) {
          final currentLang = ref.watch(appLanguageProvider);
          final musicLangs = ref.watch(musicLanguagesProvider);
          final strings = ref.watch(appStringsProvider);

          return DraggableScrollableSheet(
            initialChildSize: 0.80,
            minChildSize: 0.5,
            maxChildSize: 0.95,
            expand: false,
            builder: (ctx, scrollController) => ListView(
              controller: scrollController,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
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
                Text(
                  strings.languages,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Montserrat',
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  strings.appLanguage.toUpperCase(),
                  style: const TextStyle(
                    color: Color(0xFF1ED760),
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 8),
                ...AppLanguage.values.map((lang) {
                  final isSelected = currentLang == lang;
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      lang.englishName,
                      style: TextStyle(
                        color: isSelected ? const Color(0xFF1ED760) : Colors.white,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                        fontSize: 16,
                      ),
                    ),
                    subtitle: Text(
                      lang.nativeName,
                      style: const TextStyle(color: Colors.white54, fontSize: 13),
                    ),
                    trailing: isSelected ? const Icon(Icons.check_circle, color: Color(0xFF1ED760), size: 22) : null,
                    onTap: () {
                      ref.read(appLanguageProvider.notifier).setLanguage(lang);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text("Language switched to ${lang.englishName} (${lang.nativeName})"),
                          duration: const Duration(seconds: 2),
                          backgroundColor: const Color(0xFF282828),
                        ),
                      );
                    },
                  );
                }),
                const SizedBox(height: 24),
                const Divider(color: Colors.white12),
                const SizedBox(height: 16),
                Text(
                  strings.musicLanguages.toUpperCase(),
                  style: const TextStyle(
                    color: Color(0xFF1ED760),
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  "Choose the languages you want to hear in music recommendations and search",
                  style: TextStyle(color: Colors.white54, fontSize: 12),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    "Hindi", "English", "Punjabi", "Marathi", "Tamil", "Telugu",
                    "Spanish", "Korean", "Japanese", "French", "German"
                  ].map((musicLang) {
                    final isSelected = musicLangs.contains(musicLang);
                    return FilterChip(
                      label: Text(musicLang),
                      selected: isSelected,
                      selectedColor: const Color(0xFF1ED760),
                      backgroundColor: const Color(0xFF2A2A2A),
                      labelStyle: TextStyle(
                        color: isSelected ? Colors.black : Colors.white,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        fontSize: 13,
                      ),
                      checkmarkColor: Colors.black,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(
                          color: isSelected ? const Color(0xFF1ED760) : Colors.white12,
                        ),
                      ),
                      onSelected: (_) {
                        ref.read(musicLanguagesProvider.notifier).toggleLanguage(musicLang);
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 36),
              ],
            ),
          );
        },
      ),
    );
  }

  void _showCarModeModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF222222),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Center(
                  child: Text("Car Mode", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(height: 16),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text("Car View", style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                  subtitle: const Text("Turns on automatically when connected to car Bluetooth", style: TextStyle(color: Colors.white54, fontSize: 13)),
                  activeThumbColor: const Color(0xFF1ED760),
                  value: _carMode,
                  onChanged: (val) {
                    setModalState(() => _carMode = val);
                    setState(() => _carMode = val);
                    _saveBool('kairo_car_mode', val);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text("Keep Screen On", style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                  subtitle: const Text("Keeps Kairo open and visible while driving", style: TextStyle(color: Colors.white54, fontSize: 13)),
                  activeThumbColor: const Color(0xFF1ED760),
                  value: _keepScreenOn,
                  onChanged: (val) {
                    setModalState(() => _keepScreenOn = val);
                    setState(() => _keepScreenOn = val);
                    _saveBool('kairo_keep_screen_on', val);
                  },
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showSocialModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF222222),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Center(
                  child: Text("Social & Privacy", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(height: 16),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text("Private Session", style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                  subtitle: const Text("Start a private session to listen anonymously", style: TextStyle(color: Colors.white54, fontSize: 13)),
                  activeThumbColor: const Color(0xFF1ED760),
                  value: _privateSession,
                  onChanged: (val) {
                    setModalState(() => _privateSession = val);
                    setState(() => _privateSession = val);
                    _saveBool('kairo_private_session', val);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text("Listening Activity", style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                  subtitle: const Text("Share what I listen to with my followers", style: TextStyle(color: Colors.white54, fontSize: 13)),
                  activeThumbColor: const Color(0xFF1ED760),
                  value: _friendActivity,
                  onChanged: (val) {
                    setModalState(() => _friendActivity = val);
                    setState(() => _friendActivity = val);
                    _saveBool('kairo_friend_activity', val);
                  },
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _handleCheckForUpdates() async {
    setState(() => _isCheckingUpdate = true);

    try {
      final info = await AppUpdateService.checkForUpdate();

      if (!mounted) return;
      setState(() => _isCheckingUpdate = false);

      if (info.isUpdateAvailable) {
        UpdateModal.show(context, info);
      } else if (info.errorMessage != null && info.errorMessage!.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF282828),
            content: Row(
              children: [
                const Icon(Icons.info_outline, color: Color(0xFF1ED760), size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    info.errorMessage!,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
              ],
            ),
            action: SnackBarAction(
              label: "Configure",
              textColor: const Color(0xFF1ED760),
              onPressed: _showUpdateChannelSettings,
            ),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF1ED760),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            content: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.black, size: 18),
                const SizedBox(width: 10),
                Text(
                  "You're up to date! (v${AppUpdateService.currentVersion})",
                  style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ],
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isCheckingUpdate = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.redAccent,
            content: Text("Failed to check for updates: $e"),
          ),
        );
      }
    }
  }

  void _showUpdateChannelSettings() async {
    final currentRepo = await AppUpdateService.getGitHubRepo();
    final controller = TextEditingController(text: currentRepo);

    if (!mounted) return;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFF535353),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              "GitHub OTA Channel Settings",
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold, fontFamily: 'Montserrat'),
            ),
            const SizedBox(height: 8),
            const Text(
              "Specify the GitHub repository (owner/repo) where release APKs are published.",
              style: TextStyle(color: Colors.white60, fontSize: 13),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              style: const TextStyle(color: Colors.white, fontSize: 14),
              decoration: InputDecoration(
                filled: true,
                fillColor: const Color(0xFF282828),
                hintText: "e.g. AYUSHJAGTAPYT/kairo-music-app",
                hintStyle: const TextStyle(color: Colors.white38),
                prefixIcon: const Icon(Icons.code, color: Color(0xFF1ED760)),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (kDebugMode)
                  ActionChip(
                    backgroundColor: const Color(0xFF282828),
                    side: const BorderSide(color: Color(0xFF1ED760), width: 0.8),
                    label: const Text("Local Wi-Fi Server (192.168.0.100)", style: TextStyle(color: Color(0xFF1ED760), fontSize: 11, fontWeight: FontWeight.w600)),
                    onPressed: () {
                      controller.text = "http://192.168.0.100:8888/api/release";
                    },
                  ),
                ActionChip(
                  backgroundColor: const Color(0xFF282828),
                  side: const BorderSide(color: Colors.white24, width: 0.8),
                  label: const Text("Default Channel", style: TextStyle(color: Colors.white70, fontSize: 11)),
                  onPressed: () {
                    controller.text = AppUpdateService.defaultGitHubRepo;
                  },
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                if (kDebugMode) ...[
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white30),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        if (!mounted) return;
                        UpdateModal.show(
                          context,
                          const AppUpdateInfo(
                            currentVersion: AppUpdateService.currentVersion,
                            latestVersion: "9.9.9",
                            currentBuildNumber: AppUpdateService.currentBuildNumber,
                            latestBuildNumber: 999,
                            title: "Kairo Preview Update",
                            releaseNotes: "Preview update flow in debug mode.",
                            apkUrl: "https://github.com/AYUSHJAGTAPYT/kairo-music-app/releases/latest",
                            apkSizeBytes: 85392011,
                            isUpdateAvailable: true,
                          ),
                        );
                      },
                      child: const Text("Preview UI"),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1ED760),
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    ),
                    onPressed: () async {
                      final newRepo = controller.text.trim();
                      if (newRepo.isNotEmpty) {
                        await AppUpdateService.setGitHubRepo(newRepo);
                      }
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            backgroundColor: const Color(0xFF282828),
                            content: Text("GitHub repo updated to: $newRepo"),
                          ),
                        );
                      }
                    },
                    child: const Text("Save Repo", style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ).whenComplete(controller.dispose);
  }
}
