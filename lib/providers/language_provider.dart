import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppLanguage {
  english('en', 'English (US)', 'English'),
  spanish('es', 'Spanish', 'Español'),
  hindi('hi', 'Hindi', 'हिंदी'),
  marathi('mr', 'Marathi', 'मराठी'),
  french('fr', 'French', 'Français'),
  german('de', 'German', 'Deutsch'),
  punjabi('pa', 'Punjabi', 'ਪੰਜਾਬੀ'),
  japanese('ja', 'Japanese', '日本語'),
  korean('ko', 'Korean', '한국어');

  final String code;
  final String englishName;
  final String nativeName;

  const AppLanguage(this.code, this.englishName, this.nativeName);

  static AppLanguage fromCode(String code) {
    return AppLanguage.values.firstWhere(
      (lang) => lang.code == code,
      orElse: () => AppLanguage.english,
    );
  }
}

class LanguageStateNotifier extends Notifier<AppLanguage> {
  static const _prefKey = 'kairo_app_language_code';
  static const _legacyPrefKey = 'spotify_app_language_code';

  @override
  AppLanguage build() {
    _loadFromPrefs();
    return AppLanguage.english;
  }

  Future<void> _loadFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final savedCode = prefs.getString(_prefKey) ?? prefs.getString(_legacyPrefKey);
    if (savedCode != null) {
      state = AppLanguage.fromCode(savedCode);
    }
  }

  Future<void> setLanguage(AppLanguage lang) async {
    state = lang;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, lang.code);
  }
}

final appLanguageProvider = NotifierProvider<LanguageStateNotifier, AppLanguage>(() {
  return LanguageStateNotifier();
});

class MusicLanguagesNotifier extends Notifier<Set<String>> {
  static const _prefKey = 'kairo_music_languages';
  static const _legacyPrefKey = 'spotify_music_languages';

  @override
  Set<String> build() {
    _loadFromPrefs();
    return {'English', 'Hindi', 'Punjabi'};
  }

  Future<void> _loadFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_prefKey) ?? prefs.getStringList(_legacyPrefKey);
    if (saved != null && saved.isNotEmpty) {
      state = saved.toSet();
    }
  }

  Future<void> toggleLanguage(String lang) async {
    final updated = Set<String>.from(state);
    if (updated.contains(lang)) {
      if (updated.length > 1) {
        updated.remove(lang);
      }
    } else {
      updated.add(lang);
    }
    state = updated;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_prefKey, updated.toList());
  }
}

final musicLanguagesProvider = NotifierProvider<MusicLanguagesNotifier, Set<String>>(() {
  return MusicLanguagesNotifier();
});

class AppStrings {
  final Map<String, String> _strings;
  const AppStrings(this._strings);

  String get navHome => _strings['navHome'] ?? 'Home';
  String get navSearch => _strings['navSearch'] ?? 'Search';
  String get navLibrary => _strings['navLibrary'] ?? 'Your Library';
  String get navPremium => _strings['navPremium'] ?? 'Premium';
  String get navCreate => _strings['navCreate'] ?? 'Create';

  String get greetingMorning => _strings['greetingMorning'] ?? 'Good morning';
  String get greetingAfternoon => _strings['greetingAfternoon'] ?? 'Good afternoon';
  String get greetingEvening => _strings['greetingEvening'] ?? 'Good evening';
  String get recentlyPlayed => _strings['recentlyPlayed'] ?? 'Recently played';
  String get madeForYou => _strings['madeForYou'] ?? 'Made For You';
  String get topCharts => _strings['topCharts'] ?? 'Top Charts';

  String get searchPlaceholder => _strings['searchPlaceholder'] ?? 'What do you want to listen to?';
  String get browseAll => _strings['browseAll'] ?? 'Browse all';
  String get topResult => _strings['topResult'] ?? 'Top result';
  String get songs => _strings['songs'] ?? 'Songs';
  String get artists => _strings['artists'] ?? 'Artists';
  String get albums => _strings['albums'] ?? 'Albums';

  String get settingsTitle => _strings['settingsTitle'] ?? 'Settings';
  String get account => _strings['account'] ?? 'Account';
  String get dataSaver => _strings['dataSaver'] ?? 'Data Saver';
  String get dataSaverSubtitle => _strings['dataSaverSubtitle'] ?? 'Sets audio quality to low and disables canvases';
  String get languages => _strings['languages'] ?? 'Languages';
  String get appLanguage => _strings['appLanguage'] ?? 'App Language';
  String get musicLanguages => _strings['musicLanguages'] ?? 'Languages for Music';
  String get playback => _strings['playback'] ?? 'Playback (Gapless)';
  String get playbackSubtitle => _strings['playbackSubtitle'] ?? 'Allows continuous audio playback between tracks';
  String get explicitContent => _strings['explicitContent'] ?? 'Explicit Content';
  String get explicitContentSubtitle => _strings['explicitContentSubtitle'] ?? 'Allow playback of explicit rated content';
  String get devices => _strings['devices'] ?? 'Devices';
  String get devicesSubtitle => _strings['devicesSubtitle'] ?? 'Connect to TV, Bluetooth speakers, or computers';
  String get carMode => _strings['carMode'] ?? 'Car Mode';
  String get carModeSubtitle => _strings['carModeSubtitle'] ?? 'Turn on automatically when connected to car Bluetooth';
  String get social => _strings['social'] ?? 'Social';
  String get audioQuality => _strings['audioQuality'] ?? 'Audio Quality';
  String get storage => _strings['storage'] ?? 'Storage';
  String get switchAccount => _strings['switchAccount'] ?? 'Switch account';
  String get logout => _strings['logout'] ?? 'Log out';

  String get lyrics => _strings['lyrics'] ?? 'Lyrics';
  String get queue => _strings['queue'] ?? 'Queue';
  String get listeningOn => _strings['listeningOn'] ?? 'Listening on';
}

final appStringsProvider = Provider<AppStrings>((ref) {
  final lang = ref.watch(appLanguageProvider);
  return AppStrings(_translations[lang] ?? _translations[AppLanguage.english]!);
});

final Map<AppLanguage, Map<String, String>> _translations = {
  AppLanguage.english: {
    'navHome': 'Home',
    'navSearch': 'Search',
    'navLibrary': 'Your Library',
    'navPremium': 'Premium',
    'navCreate': 'Create',
    'greetingMorning': 'Good morning',
    'greetingAfternoon': 'Good afternoon',
    'greetingEvening': 'Good evening',
    'recentlyPlayed': 'Recently played',
    'madeForYou': 'Made For You',
    'topCharts': 'Top Charts',
    'searchPlaceholder': 'What do you want to listen to?',
    'browseAll': 'Browse all',
    'topResult': 'Top result',
    'songs': 'Songs',
    'artists': 'Artists',
    'albums': 'Albums',
    'settingsTitle': 'Settings',
    'account': 'Account',
    'dataSaver': 'Data Saver',
    'dataSaverSubtitle': 'Sets audio quality to low and disables canvases',
    'languages': 'Languages',
    'appLanguage': 'App Language',
    'musicLanguages': 'Languages for Music',
    'playback': 'Playback (Gapless)',
    'playbackSubtitle': 'Allows continuous audio playback between tracks',
    'explicitContent': 'Explicit Content',
    'explicitContentSubtitle': 'Allow playback of explicit rated content',
    'devices': 'Devices',
    'devicesSubtitle': 'Connect to TV, Bluetooth speakers, or computers',
    'carMode': 'Car Mode',
    'carModeSubtitle': 'Turn on automatically when connected to car Bluetooth',
    'social': 'Social',
    'audioQuality': 'Audio Quality',
    'storage': 'Storage',
    'switchAccount': 'Switch account',
    'logout': 'Log out',
    'lyrics': 'Lyrics',
    'queue': 'Queue',
    'listeningOn': 'Listening on',
  },
  AppLanguage.spanish: {
    'navHome': 'Inicio',
    'navSearch': 'Buscar',
    'navLibrary': 'Tu biblioteca',
    'navPremium': 'Premium',
    'navCreate': 'Crear',
    'greetingMorning': 'Buenos días',
    'greetingAfternoon': 'Buenas tardes',
    'greetingEvening': 'Buenas noches',
    'recentlyPlayed': 'Escuchado recientemente',
    'madeForYou': 'Hecho para ti',
    'topCharts': 'Listas de éxitos',
    'searchPlaceholder': '¿Qué quieres escuchar?',
    'browseAll': 'Explorar todo',
    'topResult': 'Resultado principal',
    'songs': 'Canciones',
    'artists': 'Artistas',
    'albums': 'Álbumes',
    'settingsTitle': 'Configuración',
    'account': 'Cuenta',
    'dataSaver': 'Ahorro de datos',
    'dataSaverSubtitle': 'Establece la calidad de audio en baja',
    'languages': 'Idiomas',
    'appLanguage': 'Idioma de la aplicación',
    'musicLanguages': 'Idiomas para música',
    'playback': 'Reproducción continua',
    'playbackSubtitle': 'Permite la reproducción sin pausas entre pistas',
    'explicitContent': 'Contenido explícito',
    'explicitContentSubtitle': 'Permitir reproducción de contenido para adultos',
    'devices': 'Dispositivos',
    'devicesSubtitle': 'Conéctate a altavoces Bluetooth o TV',
    'carMode': 'Modo automóvil',
    'carModeSubtitle': 'Se activa automáticamente al conectar a Bluetooth del auto',
    'social': 'Social',
    'audioQuality': 'Calidad del audio',
    'storage': 'Almacenamiento',
    'switchAccount': 'Cambiar de cuenta',
    'logout': 'Cerrar sesión',
    'lyrics': 'Letras',
    'queue': 'Cola',
    'listeningOn': 'Escuchando en',
  },
  AppLanguage.hindi: {
    'navHome': 'होम',
    'navSearch': 'सर्च',
    'navLibrary': 'आपकी लाइब्रेरी',
    'navPremium': 'प्रीमियम',
    'navCreate': 'बनाएं',
    'greetingMorning': 'शुभ प्रभात',
    'greetingAfternoon': 'शुभ दोपहर',
    'greetingEvening': 'शुभ संध्या',
    'recentlyPlayed': 'हाल ही में बजाया गया',
    'madeForYou': 'सिर्फ आपके लिए',
    'topCharts': 'टॉप चार्ट्स',
    'searchPlaceholder': 'आप क्या सुनना चाहते हैं?',
    'browseAll': 'सभी ब्राउज़ करें',
    'topResult': 'शीर्ष परिणाम',
    'songs': 'गाने',
    'artists': 'कलाकार',
    'albums': 'एल्बम',
    'settingsTitle': 'सेटिंग्स',
    'account': 'खाता',
    'dataSaver': 'डेटा सेवर',
    'dataSaverSubtitle': 'डेटा की बचत के लिए ऑडियो गुणवत्ता कम करता है',
    'languages': 'भाषाएं',
    'appLanguage': 'ऐप की भाषा',
    'musicLanguages': 'संगीत की भाषाएं',
    'playback': 'निरंतर प्लेबैक',
    'playbackSubtitle': 'ट्रैक के बीच निर्बाध ऑडियो चलाने की अनुमति देता है',
    'explicitContent': 'स्पष्ट सामग्री',
    'explicitContentSubtitle': 'रेटेड सामग्री बजाने की अनुमति दें',
    'devices': 'डिवाइस',
    'devicesSubtitle': 'टीवी, ब्लूटूथ स्पीकर या कंप्यूटर से कनेक्ट करें',
    'carMode': 'कार मोड',
    'carModeSubtitle': 'कार ब्लूटूथ से कनेक्ट होने पर स्वचालित चालू होता है',
    'social': 'सोशल',
    'audioQuality': 'ऑडियो गुणवत्ता',
    'storage': 'स्टोरेज',
    'switchAccount': 'खाता बदलें',
    'logout': 'लॉग आउट',
    'lyrics': 'गाने के बोल',
    'queue': 'कतार',
    'listeningOn': 'इस पर सुन रहे हैं',
  },
  AppLanguage.marathi: {
    'navHome': 'होम',
    'navSearch': 'शोधा',
    'navLibrary': 'तुमची लायब्ररी',
    'navPremium': 'प्रीमियम',
    'navCreate': 'तयार करा',
    'greetingMorning': 'शुभ सकाळ',
    'greetingAfternoon': 'शुभ दुपार',
    'greetingEvening': 'शुभ संध्याकाळ',
    'recentlyPlayed': 'नुकतेच वाजवलेले',
    'madeForYou': 'फक्त तुमच्यासाठी',
    'topCharts': 'टॉप चार्ट्स',
    'searchPlaceholder': 'तुम्हाला काय ऐकायचे आहे?',
    'browseAll': 'सर्व ब्राउझ करा',
    'topResult': 'शीर्ष निकाल',
    'songs': 'गाणी',
    'artists': 'कलाकार',
    'albums': 'अल्बम',
    'settingsTitle': 'सेटिंग्ज',
    'account': 'खाते',
    'dataSaver': 'डेटा सेव्हर',
    'dataSaverSubtitle': 'डेटा बचतीसाठी ऑडिओ गुणवत्ता कमी करते',
    'languages': 'भाषा',
    'appLanguage': 'ॲपची भाषा',
    'musicLanguages': 'संगीताच्या भाषा',
    'playback': 'सलग प्लेबॅक',
    'playbackSubtitle': 'गाण्यांमध्ये कोणताही खंड न पडता वाजवा',
    'explicitContent': 'स्पष्ट सामग्री',
    'explicitContentSubtitle': 'रेटेड सामग्री वाजवण्याची परवानगी द्या',
    'devices': 'डिव्हाइसेस',
    'devicesSubtitle': 'टीव्ही किंवा ब्लूटूथ स्पीकरशी कनेक्ट करा',
    'carMode': 'कार मोड',
    'carModeSubtitle': 'कार ब्लूटूथशी जोडल्यावर आपोआप सुरू होते',
    'social': 'सोशल',
    'audioQuality': 'ऑडिओ गुणवत्ता',
    'storage': 'स्टोरेज',
    'switchAccount': 'खाते बदला',
    'logout': 'लॉग आउट',
    'lyrics': 'गाण्याचे बोल',
    'queue': 'रांग',
    'listeningOn': 'यावर ऐकत आहे',
  },
  AppLanguage.french: {
    'navHome': 'Accueil',
    'navSearch': 'Rechercher',
    'navLibrary': 'Bibliothèque',
    'navPremium': 'Premium',
    'navCreate': 'Créer',
    'greetingMorning': 'Bonjour',
    'greetingAfternoon': 'Bon après-midi',
    'greetingEvening': 'Bonsoir',
    'recentlyPlayed': 'Récemment écoutés',
    'madeForYou': 'Conçu pour vous',
    'topCharts': 'Meilleurs classements',
    'searchPlaceholder': 'Que voulez-vous écouter ?',
    'browseAll': 'Parcourir tout',
    'topResult': 'Meilleur résultat',
    'songs': 'Titres',
    'artists': 'Artistes',
    'albums': 'Albums',
    'settingsTitle': 'Préférences',
    'account': 'Compte',
    'dataSaver': 'Économiseur de données',
    'dataSaverSubtitle': 'Réduit la qualité audio pour économiser les données',
    'languages': 'Langues',
    'appLanguage': 'Langue de l’application',
    'musicLanguages': 'Langues pour la musique',
    'playback': 'Lecture sans interruption',
    'playbackSubtitle': 'Permet une lecture fluide entre les pistes',
    'explicitContent': 'Contenu explicite',
    'explicitContentSubtitle': 'Autoriser la lecture de contenus explicites',
    'devices': 'Appareils',
    'devicesSubtitle': 'Connectez-vous à une enceinte ou à la télé',
    'carMode': 'Mode Voiture',
    'carModeSubtitle': 'S’active automatiquement lors de la connexion Bluetooth',
    'social': 'Réseaux',
    'audioQuality': 'Qualité sonore',
    'storage': 'Stockage',
    'switchAccount': 'Changer de compte',
    'logout': 'Déconnexion',
    'lyrics': 'Paroles',
    'queue': 'File d’attente',
    'listeningOn': 'Écoute sur',
  },
  AppLanguage.german: {
    'navHome': 'Start',
    'navSearch': 'Suchen',
    'navLibrary': 'Bibliothek',
    'navPremium': 'Premium',
    'navCreate': 'Erstellen',
    'greetingMorning': 'Guten Morgen',
    'greetingAfternoon': 'Guten Tag',
    'greetingEvening': 'Guten Abend',
    'recentlyPlayed': 'Zuletzt gehört',
    'madeForYou': 'Für dich erstellt',
    'topCharts': 'Top-Listen',
    'searchPlaceholder': 'Was möchtest du hören?',
    'browseAll': 'Alle durchsuchen',
    'topResult': 'Bester Treffer',
    'songs': 'Songs',
    'artists': 'Künstler',
    'albums': 'Alben',
    'settingsTitle': 'Einstellungen',
    'account': 'Konto',
    'dataSaver': 'Datensparmodus',
    'dataSaverSubtitle': 'Reduziert die Audioqualität zur Dateneinsparung',
    'languages': 'Sprachen',
    'appLanguage': 'App-Sprache',
    'musicLanguages': 'Sprachen für Musik',
    'playback': 'Nahtlose Wiedergabe',
    'playbackSubtitle': 'Unterbrechungsfreie Wiedergabe zwischen Tracks',
    'explicitContent': 'Explizite Inhalte',
    'explicitContentSubtitle': 'Wiedergabe expliziter Inhalte erlauben',
    'devices': 'Geräte',
    'devicesSubtitle': 'Mit TV oder Bluetooth-Lautsprechern verbinden',
    'carMode': 'Auto-Modus',
    'carModeSubtitle': 'Automatisch aktivieren bei Bluetooth-Verbindung im Auto',
    'social': 'Social',
    'audioQuality': 'Audioqualität',
    'storage': 'Speicher',
    'switchAccount': 'Konto wechseln',
    'logout': 'Abmelden',
    'lyrics': 'Songtext',
    'queue': 'Warteschlange',
    'listeningOn': 'Wiedergabe auf',
  },
  AppLanguage.punjabi: {
    'navHome': 'ਹੋਮ',
    'navSearch': 'ਖੋਜ',
    'navLibrary': 'ਲਾਇਬ੍ਰੇਰੀ',
    'navPremium': 'ਪ੍ਰੀਮੀਅਮ',
    'navCreate': 'ਬਣਾਓ',
    'greetingMorning': 'ਸ਼ੁਭ ਸਵੇਰ',
    'greetingAfternoon': 'ਸ਼ੁਭ ਦੁਪਹਿਰ',
    'greetingEvening': 'ਸ਼ੁਭ ਸ਼ਾਮ',
    'recentlyPlayed': 'ਹਾਲ ਹੀ ਵਿੱਚ ਸੁਣਿਆ',
    'madeForYou': 'ਤੁਹਾਡੇ ਲਈ ਖ਼ਾਸ',
    'topCharts': 'ਸਿਖਰਲੇ ਚਾਰਟ',
    'searchPlaceholder': 'ਤੁਸੀਂ ਕੀ ਸੁਣਨਾ ਚਾਹੁੰਦੇ ਹੋ?',
    'browseAll': 'ਸਭ ਬ੍ਰਾਊਜ਼ ਕਰੋ',
    'topResult': 'ਸਿਖਰਲਾ ਨਤੀਜਾ',
    'songs': 'ਗਾਣੇ',
    'artists': 'ਕਲਾਕਾਰ',
    'albums': 'ਐਲਬਮਾਂ',
    'settingsTitle': 'ਸੈਟਿੰਗਾਂ',
    'account': 'ਖਾਤਾ',
    'dataSaver': 'ਡਾਟਾ ਸੇਵਰ',
    'dataSaverSubtitle': 'ਡਾਟਾ ਬਚਾਉਣ ਲਈ ਆਡੀਓ ਗੁਣਵੱਤਾ ਘਟਾਉਂਦਾ ਹੈ',
    'languages': 'ਭਾਸ਼ਾਵਾਂ',
    'appLanguage': 'ਐਪ ਦੀ ਭਾਸ਼ਾ',
    'musicLanguages': 'ਸੰਗੀਤ ਦੀਆਂ ਭਾਸ਼ਾਵਾਂ',
    'playback': 'ਨਿਰੰਤਰ ਪਲੇਬੈਕ',
    'playbackSubtitle': 'ਗੀਤਾਂ ਵਿਚਕਾਰ ਬਿਨਾਂ ਰੁਕੇ ਚਲਾਓ',
    'explicitContent': 'ਸਪੱਸ਼ਟ ਸਮੱਗਰੀ',
    'explicitContentSubtitle': 'ਰੇਟ ਕੀਤੀ ਸਮੱਗਰੀ ਚਲਾਉਣ ਦੀ ਆਗਿਆ ਦਿਓ',
    'devices': 'ਡਿਵਾਈਸਾਂ',
    'devicesSubtitle': 'ਟੀਵੀ ਜਾਂ ਬਲੂਟੁੱਥ ਸਪੀਕਰਾਂ ਨਾਲ ਕਨੈਕਟ ਕਰੋ',
    'carMode': 'ਕਾਰ ਮੋਡ',
    'carModeSubtitle': 'ਕਾਰ ਬਲੂਟੁੱਥ ਨਾਲ ਜੁੜਨ \'ਤੇ ਆਪਣੇ-ਆਪ ਚਾਲੂ ਹੁੰਦਾ ਹੈ',
    'social': 'ਸੋਸ਼ਲ',
    'audioQuality': 'ਆਡੀਓ ਗੁਣਵੱਤਾ',
    'storage': 'ਸਟੋਰੇਜ',
    'switchAccount': 'ਖਾਤਾ ਬਦਲੋ',
    'logout': 'ਲੌਗ ਆਉਟ',
    'lyrics': 'ਬੋਲ',
    'queue': 'ਕਤਾਰ',
    'listeningOn': '\'ਤੇ ਸੁਣ ਰਿਹਾ ਹੈ',
  },
  AppLanguage.japanese: {
    'navHome': 'ホーム',
    'navSearch': '検索',
    'navLibrary': 'マイライブラリ',
    'navPremium': 'Premium',
    'navCreate': '作成',
    'greetingMorning': 'おはようございます',
    'greetingAfternoon': 'こんにちは',
    'greetingEvening': 'こんばんは',
    'recentlyPlayed': '最近再生した曲',
    'madeForYou': 'あなた専用',
    'topCharts': 'トップチャート',
    'searchPlaceholder': '何を聴きますか？',
    'browseAll': 'すべてを参照',
    'topResult': 'トップ結果',
    'songs': '曲',
    'artists': 'アーティスト',
    'albums': 'アルバム',
    'settingsTitle': '設定',
    'account': 'アカウント',
    'dataSaver': 'データ節約モード',
    'dataSaverSubtitle': '音質を下げてデータ通信量を節約します',
    'languages': '言語',
    'appLanguage': 'アプリの言語',
    'musicLanguages': '音楽の言語',
    'playback': 'クロスフェード再生',
    'playbackSubtitle': '曲間のギャップなしでスムーズに再生',
    'explicitContent': '露骨な表現を含むコンテンツ',
    'explicitContentSubtitle': '対象コンテンツの再生を許可する',
    'devices': 'デバイス',
    'devicesSubtitle': 'テレビやBluetoothスピーカーに接続',
    'carMode': 'ドライブモード',
    'carModeSubtitle': '車のBluetoothに接続されたら自動でオン',
    'social': 'ソーシャル',
    'audioQuality': '音質',
    'storage': 'ストレージ',
    'switchAccount': 'アカウントを切り替え',
    'logout': 'ログアウト',
    'lyrics': '歌詞',
    'queue': '再生キュー',
    'listeningOn': '再生中',
  },
  AppLanguage.korean: {
    'navHome': '홈',
    'navSearch': '검색',
    'navLibrary': '내 라이브러리',
    'navPremium': 'Premium',
    'navCreate': '만들기',
    'greetingMorning': '좋은 아침이에요',
    'greetingAfternoon': '즐거운 오후예요',
    'greetingEvening': '편안한 저녁이에요',
    'recentlyPlayed': '최근 재생한 항목',
    'madeForYou': '맞춤 추천',
    'topCharts': '인기 차트',
    'searchPlaceholder': '어떤 음악을 듣고 싶으세요?',
    'browseAll': '모두 찾아보기',
    'topResult': '상위 결과',
    'songs': '곡',
    'artists': '아티스트',
    'albums': '앨범',
    'settingsTitle': '설정',
    'account': '계정',
    'dataSaver': '데이터 절약 모드',
    'dataSaverSubtitle': '음질을 낮춰 데이터를 절약합니다',
    'languages': '언어',
    'appLanguage': '앱 언어',
    'musicLanguages': '음악 언어',
    'playback': '논스톱 재생',
    'playbackSubtitle': '트랙 간 끊김 없이 자연스럽게 재생',
    'explicitContent': '성인 콘텐츠',
    'explicitContentSubtitle': '성인 콘텐츠 재생 허용',
    'devices': '기기 연결',
    'devicesSubtitle': 'TV 또는 블루투스 스피커에 연결',
    'carMode': '차량 모드',
    'carModeSubtitle': '차량 블루투스 연결 시 자동 실행',
    'social': '소셜',
    'audioQuality': '음질',
    'storage': '저장공간',
    'switchAccount': '계정 전환',
    'logout': '로그아웃',
    'lyrics': '가사',
    'queue': '재생 대기열',
    'listeningOn': '듣고 있는 기기',
  },
};
