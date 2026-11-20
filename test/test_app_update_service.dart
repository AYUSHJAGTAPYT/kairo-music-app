import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:legit_spotify_app/services/app_update_service.dart';
import 'package:legit_spotify_app/services/app_security_service.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
  });

  test('AppUpdateService - version configuration and semver checks', () async {
    expect(AppUpdateService.currentVersion, '1.0.7');
    expect(AppUpdateService.currentBuildNumber, 10);

    final repo = await AppUpdateService.getGitHubRepo();
    expect(repo, 'intelligent-heisenberg/spotify');

    // Test saving custom repo
    await AppUpdateService.setGitHubRepo('myorg/my-spotify-app');
    final updatedRepo = await AppUpdateService.getGitHubRepo();
    expect(updatedRepo, 'myorg/my-spotify-app');
  });

  test('AppUpdateInfo model formatting and hidden URL security', () {
    const info = AppUpdateInfo(
      currentVersion: '1.0.7',
      latestVersion: '1.0.8',
      currentBuildNumber: 10,
      latestBuildNumber: 11,
      title: 'Spotify v1.0.8',
      releaseNotes: '• Real-time synced lyrics\n• Performance polish',
      apkUrl: 'https://jqzrcymlpakwncrsnuxp.supabase.co/storage/v1/object/public/updates/app-release.apk',
      apkSizeBytes: 85392011, // ~81.4 MB
      isUpdateAvailable: true,
      forceUpdate: true,
    );

    expect(info.isUpdateAvailable, true);
    expect(info.forceUpdate, true);
    expect(info.formattedSize, '81.4 MB');
    expect(info.latestVersion, '1.0.8');
  });

  test('SecurityStatus model parses violations and cleanliness properly', () {
    final clean = SecurityStatus.clean();
    expect(clean.isSecure, true);
    expect(clean.violations.isEmpty, true);

    final tampered = SecurityStatus.fromMap({
      'isSecure': false,
      'isRooted': true,
      'isEmulator': false,
      'isDebugger': false,
      'isTampered': true,
      'isHooked': false,
      'signatureSha256': 'UNKNOWN_SIG',
      'violations': ['DEVICE_ROOTED', 'APK_SIGNATURE_TAMPERED'],
    });

    expect(tampered.isSecure, false);
    expect(tampered.isRooted, true);
    expect(tampered.isTampered, true);
    expect(tampered.violations.length, 2);
    expect(tampered.violations.contains('DEVICE_ROOTED'), true);
    expect(tampered.violations.contains('APK_SIGNATURE_TAMPERED'), true);
  });
}
