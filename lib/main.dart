import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:audio_service/audio_service.dart';
import 'services/spotify_audio_handler.dart';
import 'theme.dart';
import 'main_scaffold.dart';
import 'screens/onboarding/start_screen.dart';
import 'screens/security_shield_screen.dart';
import 'providers/user_session_provider.dart';
import 'services/user_session_service.dart';
import 'services/app_security_service.dart';
import 'services/subscription_service.dart';
import 'services/download_manager_service.dart';
import 'services/jam_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Real Spotify is locked to portrait mode on mobile phones
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);
  
  // Initialize Background Media Notification & Lock Screen / Bluetooth Earbud Controls
  try {
    await AudioService.init(
      builder: () => SpotifyAudioHandler(),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.example.legit_spotify_app.channel.audio',
        androidNotificationChannelName: 'Kairo Playback',
        androidNotificationOngoing: false,
        androidStopForegroundOnPause: false,
        androidNotificationIcon: 'mipmap/ic_launcher',
        androidShowNotificationBadge: true,
      ),
    );
  } catch (e) {
    debugPrint("AudioService init error: $e");
  }

  // Initialize subscription service immediately
  await SubscriptionService.instance.init();

  // Initialize offline download manager and restore manifest
  await DownloadManagerService.instance.init();

  // Restore any active multi-device Jam session
  await JamService.instance.init();

  runApp(
    const ProviderScope(
      child: MyApp(),
    ),
  );
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userAsync = ref.watch(currentUserProvider);

    return MaterialApp(
      navigatorKey: navigatorKey,
      title: 'Kairo',
      theme: AppTheme.darkTheme,
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        overscroll: false,
        physics: const BouncingScrollPhysics(),
      ),
      home: AppSecurityGate(
        child: userAsync.when(
          data: (user) {
            final hasCompleted = UserSessionService.instance.hasCompletedOnboarding;
            if (user != null && hasCompleted) {
              return const MainScaffold();
            } else {
              return const StartScreen();
            }
          },
          loading: () => const Scaffold(
            backgroundColor: Color(0xFF121212),
            body: Center(
              child: CircularProgressIndicator(color: Color(0xFF1ED760)),
            ),
          ),
          error: (err, stack) => const StartScreen(),
        ),
      ),
      debugShowCheckedModeBanner: false,
    );
  }
}

/// Security shield gate that verifies device integrity, root, signature, and anti-tamper
class AppSecurityGate extends StatefulWidget {
  final Widget child;
  const AppSecurityGate({super.key, required this.child});

  @override
  State<AppSecurityGate> createState() => _AppSecurityGateState();
}

class _AppSecurityGateState extends State<AppSecurityGate> {
  SecurityStatus? _securityStatus;
  bool _isChecking = true;

  @override
  void initState() {
    super.initState();
    _checkSecurity();
  }

  Future<void> _checkSecurity() async {
    final status = await AppSecurityService.instance.checkSecurity();
    if (mounted) {
      setState(() {
        _securityStatus = status;
        _isChecking = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isChecking) {
      return const Scaffold(
        backgroundColor: Color(0xFF121212),
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFF1ED760)),
        ),
      );
    }

    // In release mode, hard-block compromised devices. In debug mode, allow developer workflows.
    if (!kDebugMode && _securityStatus != null && !_securityStatus!.isSecure) {
      return SecurityShieldScreen(securityStatus: _securityStatus!);
    }

    return widget.child;
  }
}
