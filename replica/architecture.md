# Replica Architecture Specification: Spotify Clone

## 1. System Architecture
- **Framework**: Flutter 3.x (compiled to native Android ARM64)
- **UI System**: Material UI (`material_ui/material_ui.dart`) styled to Spotify's exact design tokens
- **Visual Assets**:
  - Offline assets extracted directly from physical device (`assets/covers/`)
  - Vector glyphs and community Figma design system (`assets/ui_kit/`)
- **State Management**: Flutter Riverpod (`NotifierProvider`, `StreamProvider`)
- **Audio Extraction & Playback Pipeline**:
  - `NewPipeExtractor` (`flutter_new_pipe_extractor`): Native Java OkHttp extractor running on Android. Extracts direct adaptive audio streams (`m4a`, `opus`, `webm`) from YouTube and YouTube Music without hitting web bot limits or `/sorry/` captchas.
  - `YoutubeExplode` (`youtube_explode_dart`): Secondary fallback extractor.
  - Curated High-Fidelity CDN audio fallback streams: Guarantees 100% audio continuity even in zero-network or throttled scenarios.
  - `JustAudio` (`just_audio`): Low-latency audio playback engine with position, duration, and buffering streams.

## 2. Screen & Route Inventory
```
MainScaffold (IndexedStack + persistent floating MiniPlayer)
├── Tab 1: HomeScreen (S01)
│    ├── ProfileScreen (S07)
│    ├── PlaylistScreen (S08)
│    └── NowPlayingScreen (S06, Modal Sheet)
├── Tab 2: SearchScreen (S02)
│    └── Search Results / Category Views
├── Tab 3: LibraryScreen (S03)
│    ├── Liked Songs (S08)
│    └── Artist Catalog
├── Tab 4: PremiumScreen (S04)
│    └── Explore Premium Standard (₹139/mo)
└── Tab 5: CreateScreen (S05)
     ├── Create Playlist Dialog (wired to Riverpod)
     ├── Collaborative Playlist Dialog
     ├── Blend Pairing Screen
     └── Jam Session Screen
```

## 3. Data Models
- `TrackMetadata`: `title`, `artist`, `album`, `artworkUrl`, `assetArtwork`, `duration`
- `PlayerState`: `isPlaying`, `position`, `duration`, `isShuffle`, `isLiked`
- `Playlist`: `id`, `name`, `owner`, `trackCount`, `tracks`

## 4. Verification Gate
- Zero analyzer warnings (`flutter analyze`)
- Zero build errors (`flutter build apk --debug`)
- Live device testing via ADB on Samsung Galaxy (`RZGL70CPS8F`)
