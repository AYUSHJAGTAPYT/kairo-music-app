import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:legit_spotify_app/services/user_session_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserSessionService.instance.resetForTesting();
  });

  test('Fresh install on brand-new phone starts with no active account and onboarding incomplete', () async {
    // Even if SubscriptionService wrote a device ID on first boot, this is a fresh install!
    SharedPreferences.setMockInitialValues({
      'spotify_device_id': 'SP-A1B2C3-D4E5F6',
    });
    final service = UserSessionService.instance;
    await service.init();

    expect(service.hasCompletedOnboarding, isFalse);
    expect(service.activeAccount, isNull);
    expect(service.isLoggedIn, isFalse);
  });

  test('Existing user with legacy account and playlists is preserved and bypasses onboarding', () async {
    // Existing install with their playlists and liked songs
    SharedPreferences.setMockInitialValues({
      'spotify_accounts_list_v1': '[{"id":"usr_default","name":"Kairo User","email":"user@kairo.app","playlists":[{"title":"My Roadtrip","subtitle":"Playlist"}],"likedTracks":[{"title":"Illuminati","artist":"Sushin Shyam"}]}]',
      'spotify_active_account_id_v1': 'usr_default',
    });

    final service = UserSessionService.instance;
    await service.init();

    // MUST be preserved and NOT purged!
    expect(service.hasCompletedOnboarding, isTrue);
    expect(service.activeAccount, isNotNull);
    expect(service.activeAccount?.playlists.any((p) => p['title'] == 'My Roadtrip'), isTrue);
    expect(service.isLoggedIn, isTrue);
  });

  test('Existing user who previously completed onboarding bypasses onboarding on update', () async {
    // User had completed onboarding previously
    SharedPreferences.setMockInitialValues({
      'kairo_has_completed_onboarding_v2': true,
      'kairo_user_name': 'Rutuja',
      'kairo_downloaded_playlists': ['Gym Hits', 'Bollywood 90s'],
    });

    final service = UserSessionService.instance;
    await service.init();

    // Must recover session and bypass onboarding!
    expect(service.hasCompletedOnboarding, isTrue);
    expect(service.activeAccount, isNotNull);
    expect(service.activeAccount?.name, 'Rutuja');
    expect(service.activeAccount?.playlists.any((p) => p['title'] == 'Gym Hits'), isTrue);
    expect(service.isLoggedIn, isTrue);
  });

  test('Returning user with existing custom account bypasses onboarding and enters directly', () async {
    SharedPreferences.setMockInitialValues({
      'kairo_accounts_list_v1': '[{"id":"usr_real_777","name":"Ankit Sharma","email":"ankit@gmail.com","avatarInitial":"A"}]',
      'kairo_active_account_id_v1': 'usr_real_777',
    });

    final service = UserSessionService.instance;
    await service.init();

    expect(service.hasCompletedOnboarding, isTrue);
    expect(service.activeAccount?.name, 'Ankit Sharma');
    expect(service.activeAccount?.email, 'ankit@gmail.com');
    expect(service.isLoggedIn, isTrue);
  });

  test('createAccount marks onboarding as complete and password-verified re-login works', () async {
    final service = UserSessionService.instance;
    await service.init();

    await service.createAccount(
      name: 'Rutuja',
      email: 'rutuja@example.com',
      phoneNumber: '+91 9876543210',
      password: 'Password123!',
      favoriteArtists: ['Arijit Singh', 'The Weeknd', 'Taylor Swift'],
    );

    expect(service.hasCompletedOnboarding, isTrue);
    expect(service.activeAccount?.email, 'rutuja@example.com');
    expect(service.activeAccount?.phoneNumber, '+91 9876543210');
    expect(service.isLoggedIn, isTrue);

    // Reject empty or wrong password
    final emptyPwLogin = await service.login('9876543210', '');
    expect(emptyPwLogin, isFalse);

    final wrongPwLogin = await service.login('9876543210', 'wrong');
    expect(wrongPwLogin, isFalse);

    // Valid password logs in cleanly
    final phoneLoginSuccess = await service.login('9876543210', 'Password123!');
    expect(phoneLoginSuccess, isTrue);
    expect(service.activeAccount?.name, 'Rutuja');

    // Logout resets onboarding flag and stays logged out across init()
    await service.logout();
    expect(service.hasCompletedOnboarding, isFalse);
    expect(service.activeAccount, isNull);

    await service.init();
    expect(service.hasCompletedOnboarding, isFalse);
    expect(service.activeAccount, isNull);
  });

  test('New user registration: 0 liked songs, all selected artists saved, and user name saved to prefs', () async {
    final service = UserSessionService.instance;
    await service.init();

    final user = await service.createAccount(
      name: 'Rutuja Patil',
      email: 'rutuja.patil@example.com',
      phoneNumber: '+91 9579838495',
      favoriteArtists: [
        'Arijit Singh',
        'Badshah',
        'Diljit Dosanjh',
        'The Weeknd',
        'Taylor Swift',
      ],
    );

    // 1. Zero liked songs by default (no hardcoded Illuminati or Taambdi Chaamdi)
    expect(user.likedTracks, isEmpty);
    expect(user.likedSongTitles, isEmpty);

    // 2. All 5 selected artists must be present in library playlists (no 3-artist truncation!)
    final artistItems = user.playlists.where((p) => p['type'] == 'artist').toList();
    expect(artistItems.length, 5);
    expect(artistItems.map((a) => a['title']).toList(), [
      'Arijit Singh',
      'Badshah',
      'Diljit Dosanjh',
      'The Weeknd',
      'Taylor Swift',
    ]);

    // 3. User name & phone saved in SharedPreferences for subscription / admin syncing
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('kairo_user_name'), 'Rutuja Patil');
    expect(prefs.getString('kairo_user_phone'), '+91 9579838495');
  });
}
