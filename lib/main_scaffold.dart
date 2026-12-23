import 'dart:async';
import 'dart:ui';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'screens/home_screen.dart';
import 'screens/search_screen.dart';
import 'screens/library_screen.dart';
import 'screens/premium_screen.dart';
import 'screens/create_screen.dart';
import 'screens/full_screen_update_screen.dart';
import 'widgets/mini_player.dart';
import 'widgets/floating_download_bar.dart';
import 'widgets/kairo_ui.dart';
import 'theme.dart';
import 'providers/language_provider.dart';
import 'services/app_update_service.dart';

class MainScaffold extends ConsumerStatefulWidget {
  const MainScaffold({super.key});

  @override
  ConsumerState<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends ConsumerState<MainScaffold> {
  int _currentIndex = 0;
  Timer? _updatePollTimer;
  bool _isUpdatePresented = false;
  bool _sessionDismissed = false;

  final List<Widget> _screens = const [
    HomeScreen(),
    SearchScreen(),
    LibraryScreen(),
    PremiumScreen(),
    CreateScreen(),
  ];

  @override
  void initState() {
    super.initState();
    KairoNavActions.switchTab = (index) {
      if (mounted && index >= 0 && index < _screens.length) {
        setState(() => _currentIndex = index);
      }
    };

    // Fast initial check 1.5 seconds after launch
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (mounted) {
        _checkForUpdate();
      }
    });

    // Periodic check every 15 minutes for live update availability
    _updatePollTimer = Timer.periodic(const Duration(minutes: 15), (_) {
      if (mounted && !_isUpdatePresented) {
        _checkForUpdate();
      }
    });
  }

  @override
  void dispose() {
    if (KairoNavActions.switchTab != null) {
      KairoNavActions.switchTab = null;
    }
    _updatePollTimer?.cancel();
    super.dispose();
  }

  Future<void> _checkForUpdate() async {
    try {
      final info = await AppUpdateService.checkForUpdate();
      if (info.isUpdateAvailable && mounted && !_isUpdatePresented) {
        if (!info.forceUpdate && _sessionDismissed) {
          return;
        }
        _isUpdatePresented = true;
        await Navigator.of(context).push(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => FullScreenUpdateScreen(updateInfo: info),
          ),
        );
        if (!info.forceUpdate) {
          _sessionDismissed = true;
        }
        _isUpdatePresented = false;
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(appStringsProvider);

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Stack(
        children: [
          // Screen Stack for all 5 Tabs (preserves scroll & search state smoothly)
          IndexedStack(
            index: _currentIndex,
            children: _screens,
          ),

          // Persistent Floating Mini-Player and 5-Tab Navigation Bar
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const FloatingDownloadBar(),
                const MiniPlayer(),
                ClipRect(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.86),
                        border: const Border(
                          top: BorderSide(color: Colors.white10, width: 0.5),
                        ),
                      ),
                      child: SafeArea(
                        top: false,
                        child: BottomNavigationBar(
                          currentIndex: _currentIndex,
                          onTap: (index) {
                            HapticFeedback.selectionClick();
                            if (index == _currentIndex) {
                              KairoNavActions.triggerTabReselect(index);
                            } else {
                              setState(() {
                                _currentIndex = index;
                              });
                            }
                          },
                          backgroundColor: Colors.transparent,
                          elevation: 0,
                          selectedItemColor: Colors.white,
                          unselectedItemColor: AppTheme.textSecondary,
                          selectedFontSize: 10,
                          unselectedFontSize: 10,
                          selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w700),
                          unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500),
                          type: BottomNavigationBarType.fixed,
                          items: [
                            BottomNavigationBarItem(
                              icon: const Icon(Icons.home_outlined, size: 24),
                              activeIcon: const Icon(Icons.home_filled, size: 24),
                              label: strings.navHome,
                            ),
                            BottomNavigationBarItem(
                              icon: const Icon(Icons.search_outlined, size: 24),
                              activeIcon: const Icon(Icons.search, size: 24),
                              label: strings.navSearch,
                            ),
                            BottomNavigationBarItem(
                              icon: const Icon(Icons.library_music_outlined, size: 24),
                              activeIcon: const Icon(Icons.library_music, size: 24),
                              label: strings.navLibrary,
                            ),
                            BottomNavigationBarItem(
                              icon: const Icon(Icons.workspace_premium_outlined, size: 24),
                              activeIcon: const Icon(Icons.workspace_premium, size: 24),
                              label: strings.navPremium,
                            ),
                            BottomNavigationBarItem(
                              icon: const Icon(Icons.add, size: 24),
                              activeIcon: const Icon(Icons.add_circle, size: 24),
                              label: strings.navCreate,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
