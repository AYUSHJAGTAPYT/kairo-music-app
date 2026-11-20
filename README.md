# 🎵 Kairo Music App

> High-fidelity, ad-free music streaming app with 1:1 Spotify UI/UX fidelity, multi-device Jam listening, Blend/Collaborative playlists, offline caching, and real-time backend synchronization.

---

## ✨ Features

- **Spotify 1:1 UI/UX**: Faithful dark theme, typography, album views, mini-player, full-screen player, and lyric synchronization.
- **Ad-Free High-Fidelity Streaming**: Lossless 320kbps audio powered by dual YouTube and JioSaavn engines.
- **Real-Time Group Sessions (Spotify Jam)**: Host and join synced group playback sessions across devices via Supabase Realtime.
- **Blend & Collaborative Playlists**: Create blended playlists with friends or collaborate in real-time.
- **Offline Download Manager**: Download playlists and tracks for offline playback with background download management.
- **Smart OTA Updates**: Dual-architecture (`arm64-v8a` + `armeabi-v7a`) auto-updates with background APK download and install prompts.

---

## 🚀 Getting Started

### 1. Prerequisites
- [Flutter SDK](https://docs.flutter.dev/get-started/install) (`>= 3.19.0` or latest stable)
- [Android Studio](https://developer.android.com/studio) with Android SDK (API 34+)
- Java 17+

### 2. Clone Repository
```bash
git clone https://github.com/AYUSHJAGTAPYT/kairo-music-app.git
cd kairo-music-app
```

### 3. Install Dependencies
```bash
flutter pub get
```

### 4. Run the App
Connect your Android phone or start an emulator, then run:
```bash
flutter run
```

### 5. Build Release APKs
To build dual architecture APKs matching production releases:
```bash
flutter build apk --release --split-per-abi
```
The output APKs will be located at:
- `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (Modern 64-bit phones)
- `build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk` (32-bit phones)

---

## 🛠️ Project Structure

```
lib/
├── main.dart               # App entrypoint and provider scope
├── main_scaffold.dart      # Persistent bottom navigation and mini-player
├── theme.dart              # Spotify design tokens, colors, typography
├── providers.dart          # Core Riverpod providers (player, queue, downloads)
├── models/                 # Data models (Track, Playlist, UserAccount, JamSession)
├── providers/              # Domain-specific state notifiers
├── screens/                # UI screens (Home, Search, Library, Playlist, Jam, etc.)
├── services/               # Audio streaming, Supabase API, Download manager, OTA
└── widgets/                # Reusable UI widgets, bottom sheets, control modals
```

---

## 🤝 Collaborating

1. Create a feature branch:
   ```bash
   git checkout -b feature/your-feature-name
   ```
2. Commit your changes:
   ```bash
   git commit -m "feat: add your feature description"
   ```
3. Push to your branch and open a Pull Request:
   ```bash
   git push origin feature/your-feature-name
   ```
