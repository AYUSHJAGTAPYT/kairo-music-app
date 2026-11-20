import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:legit_spotify_app/providers/language_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('Spotify App Language and Music Languages Switcher Test', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    // 1. Initial State: English
    expect(container.read(appLanguageProvider), AppLanguage.english);
    expect(container.read(appStringsProvider).navHome, 'Home');
    expect(container.read(appStringsProvider).navSearch, 'Search');
    expect(container.read(appStringsProvider).settingsTitle, 'Settings');

    // 2. Switch to Spanish
    await container.read(appLanguageProvider.notifier).setLanguage(AppLanguage.spanish);
    expect(container.read(appLanguageProvider), AppLanguage.spanish);
    expect(container.read(appStringsProvider).navHome, 'Inicio');
    expect(container.read(appStringsProvider).navSearch, 'Buscar');
    expect(container.read(appStringsProvider).settingsTitle, 'Configuración');

    // 3. Switch to Hindi
    await container.read(appLanguageProvider.notifier).setLanguage(AppLanguage.hindi);
    expect(container.read(appLanguageProvider), AppLanguage.hindi);
    expect(container.read(appStringsProvider).navHome, 'होम');
    expect(container.read(appStringsProvider).navSearch, 'सर्च');
    expect(container.read(appStringsProvider).settingsTitle, 'सेटिंग्स');

    // 4. Switch to Marathi
    await container.read(appLanguageProvider.notifier).setLanguage(AppLanguage.marathi);
    expect(container.read(appLanguageProvider), AppLanguage.marathi);
    expect(container.read(appStringsProvider).navHome, 'होम');
    expect(container.read(appStringsProvider).navSearch, 'शोधा');
    expect(container.read(appStringsProvider).settingsTitle, 'सेटिंग्ज');

    // 5. Switch to Japanese
    await container.read(appLanguageProvider.notifier).setLanguage(AppLanguage.japanese);
    expect(container.read(appLanguageProvider), AppLanguage.japanese);
    expect(container.read(appStringsProvider).navHome, 'ホーム');
    expect(container.read(appStringsProvider).navSearch, '検索');
    expect(container.read(appStringsProvider).settingsTitle, '設定');

    // 6. Switch to French
    await container.read(appLanguageProvider.notifier).setLanguage(AppLanguage.french);
    expect(container.read(appLanguageProvider), AppLanguage.french);
    expect(container.read(appStringsProvider).navHome, 'Accueil');
    expect(container.read(appStringsProvider).navSearch, 'Rechercher');
    expect(container.read(appStringsProvider).settingsTitle, 'Préférences');

    // 7. Switch to German
    await container.read(appLanguageProvider.notifier).setLanguage(AppLanguage.german);
    expect(container.read(appLanguageProvider), AppLanguage.german);
    expect(container.read(appStringsProvider).navHome, 'Start');
    expect(container.read(appStringsProvider).navSearch, 'Suchen');
    expect(container.read(appStringsProvider).settingsTitle, 'Einstellungen');

    // 8. Switch to Punjabi
    await container.read(appLanguageProvider.notifier).setLanguage(AppLanguage.punjabi);
    expect(container.read(appLanguageProvider), AppLanguage.punjabi);
    expect(container.read(appStringsProvider).navHome, 'ਹੋਮ');
    expect(container.read(appStringsProvider).navSearch, 'ਖੋਜ');
    expect(container.read(appStringsProvider).settingsTitle, 'ਸੈਟਿੰਗਾਂ');

    // 9. Music Languages Multi-Select
    final initialMusic = container.read(musicLanguagesProvider);
    expect(initialMusic.contains('Hindi'), true);

    await container.read(musicLanguagesProvider.notifier).toggleLanguage('Spanish');
    expect(container.read(musicLanguagesProvider).contains('Spanish'), true);

    await container.read(musicLanguagesProvider.notifier).toggleLanguage('Spanish');
    expect(container.read(musicLanguagesProvider).contains('Spanish'), false);

    print('ALL SPOTIFY LANGUAGE SWITCHING TESTS PASSED 100%!');
  });
}
