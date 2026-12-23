import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers.dart';
import '../providers/user_session_provider.dart';
import '../services/audio_device_service.dart';
import '../services/jam_service.dart';
import '../services/subscription_service.dart';
import '../theme.dart';
import 'audio_visualizer.dart';
import 'jam_session_modal.dart';

class ListeningOnModal extends ConsumerWidget {
  final BuildContext? hostContext;

  const ListeningOnModal({super.key, this.hostContext});

  static Future<void> show(BuildContext context) {
    // Refresh device info when opening modal
    AudioDeviceService.instance.refreshDeviceInfo();
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ListeningOnModal(hostContext: context),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeDevice = ref.watch(connectedDeviceProvider);
    final isPlaying = ref.watch(isPlayingProvider);
    final volume = ref.watch(audioVolumeProvider);
    final userAsync = ref.watch(currentUserProvider);
    final user = userAsync.value;
    final cleanName = AppTheme.sanitizeDisplayName(user?.name, fallback: 'Kairo User');
    final initial = AppTheme.safeInitial(cleanName, existingInitial: user?.avatarInitial);
    final avatarColor = Color(user?.avatarColorValue ?? 0xFFA855F7);

    final hwAsync = ref.watch(audioHardwareInfoProvider);
    final hw = hwAsync.value ?? AudioDeviceService.instance.currentDevice;
    final isWifiConnected = hw.isWifiConnected;
    final isBluetooth = hw.isBluetooth;
    final isWired = hw.deviceType == 'wired';

    // Build realistic device list according to actual hardware status
    final List<Map<String, dynamic>> devices = [];

    if (isBluetooth) {
      devices.add({
        "name": hw.deviceName,
        "type": "Bluetooth Audio",
        "icon": Icons.headphones_outlined,
        "isBluetooth": true,
      });
    }

    devices.add({
      "name": "This Phone",
      "type": isWired ? "Wired Headset" : "Internal Speaker",
      "icon": isWired ? Icons.headphones_outlined : Icons.phone_android_outlined,
      "isBluetooth": false,
    });

    return Container(
      height: MediaQuery.of(context).size.height * 0.88,
      decoration: const BoxDecoration(
        color: Color(0xFF181818),
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            // Drag Handle
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),

            // Header matching Listening on.png 1:1
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20.0),
              child: Row(
                children: [
                  AudioVisualizer(
                    isPlaying: isPlaying,
                    barCount: 4,
                    maxHeight: 22,
                    barWidth: 3,
                    barSpacing: 2,
                    color: const Color(0xFF1ED760),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Listening on",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Montserrat',
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Icon(
                              isBluetooth
                                  ? Icons.bluetooth
                                  : (isWired ? Icons.headphones : Icons.phone_android),
                              color: const Color(0xFF1ED760),
                              size: 14,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              activeDevice,
                              style: const TextStyle(
                                color: Color(0xFF1ED760),
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white, size: 26),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Select a Device Section
            Expanded(
              child: ListView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  const Text(
                    "Select a device",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Montserrat',
                    ),
                  ),
                  const SizedBox(height: 16),

                  ...devices.map((device) {
                    final name = device["name"] as String;
                    final type = device["type"] as String;
                    final icon = device["icon"] as IconData;
                    final isCurrent = activeDevice.toLowerCase() == name.toLowerCase() ||
                        (activeDevice == "This Phone" && name == "This Phone");

                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        icon,
                        color: isCurrent ? const Color(0xFF1ED760) : Colors.white70,
                        size: 28,
                      ),
                      title: Text(
                        name,
                        style: TextStyle(
                          color: isCurrent ? const Color(0xFF1ED760) : Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        type,
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 13,
                        ),
                      ),
                      trailing: isCurrent
                          ? const Icon(Icons.check_circle, color: Color(0xFF1ED760), size: 22)
                          : null,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        if (isCurrent) return;
                        AudioDeviceService.instance.openBluetoothSettings();
                      },
                    );
                  }),

                  const SizedBox(height: 12),

                  // Bluetooth or Wireless Audio row
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.bluetooth_audio,
                      color: Colors.white70,
                      size: 28,
                    ),
                    title: const Text(
                      "Bluetooth or Speakers",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      isBluetooth ? "Manage Bluetooth devices" : "Pair wireless earbuds or speakers",
                      style: const TextStyle(color: Colors.white54, fontSize: 13),
                    ),
                    trailing: const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white38, size: 14),
                    onTap: () {
                      AudioDeviceService.instance.openBluetoothSettings();
                    },
                  ),

                  // Wi-Fi Connection Notice (if not connected to Wi-Fi)
                  if (!isWifiConnected) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF222222),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF333333)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.wifi_off_rounded, color: Colors.white54, size: 22),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  "Not connected to Wi-Fi",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  "Connect to Wi-Fi to find Google Cast, TVs, and smart speakers nearby.",
                                  style: TextStyle(color: Color(0xFFB3B3B3), fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () => AudioDeviceService.instance.openCastSettings(),
                            child: const Text("SETUP", style: TextStyle(color: Color(0xFF1ED760), fontSize: 12)),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 32),

                  // Start a Group Session [BETA] Card matching Listening on.png
                  const Text(
                    "Start a Group Session  BETA",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Montserrat',
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    "Listen with friends, in real time. Pick what to play and control the music together.",
                    style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.3),
                  ),
                  const SizedBox(height: 18),

                  Center(
                    child: Container(
                      width: 56,
                      height: 56,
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
                  ),
                  const SizedBox(height: 18),

                  Center(
                    child: SizedBox(
                      width: 220,
                      height: 48,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1ED760),
                          foregroundColor: Colors.black,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                          elevation: 0,
                        ),
                        onPressed: () async {
                          final parentCtx = (hostContext != null && hostContext!.mounted)
                              ? hostContext!
                              : Navigator.of(context, rootNavigator: true).context;
                          final container = ProviderScope.containerOf(parentCtx);
                          Navigator.pop(context);
                          final jamService = JamService.instance;
                          if (!jamService.isInJam) {
                            final currentUser = container.read(currentUserProvider).value;
                            final devId = await SubscriptionService.instance.getDeviceId();
                            await jamService.startJam(
                              hostName: AppTheme.sanitizeDisplayName(currentUser?.name, fallback: "You"),
                              hostDeviceId: devId,
                            );
                          }
                          if (parentCtx.mounted) {
                            JamSessionModal.show(parentCtx);
                          }
                        },
                        child: const Text(
                          "Start Session",
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  Center(
                    child: SizedBox(
                      width: 140,
                      height: 36,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Colors.white38),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                        ),
                        onPressed: () {
                          final parentCtx = (hostContext != null && hostContext!.mounted)
                              ? hostContext!
                              : Navigator.of(context, rootNavigator: true).context;
                          final container = ProviderScope.containerOf(parentCtx);
                          Navigator.pop(context);
                          JamSessionModal.showJoinDialog(parentCtx, null, container);
                        },
                        child: const Text(
                          "Enter Jam Code",
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),
                ],
              ),
            ),

            // Live Volume Slider Bar at Bottom matching Listening on.png
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: const BoxDecoration(
                color: Color(0xFF121212),
                border: Border(top: BorderSide(color: Colors.white12, width: 0.5)),
              ),
              child: Row(
                children: [
                  Icon(
                    volume == 0 ? Icons.volume_off : Icons.volume_up,
                    color: Colors.white70,
                    size: 24,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 4,
                        activeTrackColor: const Color(0xFF1ED760),
                        inactiveTrackColor: Colors.white24,
                        thumbColor: Colors.white,
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                        overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                      ),
                      child: Slider(
                        value: volume,
                        min: 0.0,
                        max: 1.0,
                        onChanged: (val) {
                          ref.read(audioVolumeProvider.notifier).setVolume(val);
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
