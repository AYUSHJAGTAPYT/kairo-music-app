# Spotify UI/UX Architecture & Flutter Implementation Guide

This document defines the exact Flutter widgets, state management, and design system required to create a 1:1 visual clone of the official Spotify app for `legit_spotify_app`.

## 1. Global Design System
### 1.1 Colors
- **Background:** `#121212`
- **Elevated Background (Cards/Menus):** `#282828`
- **Primary Accent (Spotify Green):** `#1DB954`
- **Text Primary:** `#FFFFFF`
- **Text Secondary:** `#B3B3B3`
- **Bottom Navigation Bar:** `#000000` with high opacity/blur.

### 1.2 Typography
- **Font Family:** Spotify uses "Circular". In Flutter, use a Google Font like `Montserrat` or package a local `.ttf` file.
- **Title Text:** Bold, White (e.g. Playlist Names, Headers).
- **Subtitle Text:** Medium, `#B3B3B3` (e.g. Artist names beneath tracks).

## 2. Core Layout Structure
The main layout of the app utilizes a `Scaffold` where the `bottomNavigationBar` contains both the Mini-Player and the standard Navigation items.

### 2.1 The Bottom Navigation & Mini-Player Stack
Spotify's signature UX is the Mini-Player hovering directly above the bottom navigation.
*   **Implementation:** Use a `Stack` at the bottom of the screen.
*   **Layer 1 (Base):** `BottomNavigationBar` (Home, Search, Library).
*   **Layer 2 (Floating):** A `Container` sitting directly above the nav bar representing the Mini-Player.
*   **Mini-Player UI:**
    *   Left: Small Album Art.
    *   Middle: Scrolling `Text` (Title & Artist).
    *   Right: Connect Icon, Play/Pause Icon.
    *   Bottom Edge: A 2px high `LinearProgressIndicator` acting as the track timeline.

## 3. Screen Specifications & Flutter Widgets

### 3.1 Home Screen (`HomeScreen.dart`)
*   **Layout:** `CustomScrollView`
*   **Top Bar:** `SliverAppBar` (Transparent, pinned = false) containing Profile Avatar, "All", "Music", "Podcasts" pill filters.
*   **Recently Played Grid:** `SliverGrid` (2 columns, 3 rows). Dark grey `#282828` tiles with an image on the left and white text on the right.
*   **Carousels:** Multiple `SliverToBoxAdapter` blocks, each containing a `Column` (Header text) and a horizontally scrolling `ListView.builder` for albums/artists.

### 3.2 Search Screen (`SearchScreen.dart`)
*   **Layout:** `CustomScrollView`
*   **Search Bar:** `SliverPersistentHeader` (Sticky) containing a white, pill-shaped `TextField` reading "What do you want to listen to?".
*   **Browse Categories:** `SliverGrid`. Each tile is a `Container` with a specific vibrant background color. Inside, place text at the top left, and use a `Transform.rotate` on a clipped `Image` at the bottom right to mimic the angled album covers.

### 3.3 Playlist / Album Screen (`PlaylistScreen.dart`)
This requires Spotify's iconic "Sliver" scroll effect.
*   **Layout:** `CustomScrollView`
*   **Header:** A `SliverAppBar` with `expandedHeight: 300`.
    *   `flexibleSpace`: Uses a `FlexibleSpaceBar`. The background is a vertical `LinearGradient` extracting the dominant color from the album art using the `palette_generator` package, fading down into `#121212`.
    *   When scrolled up, the album art shrinks and fades out, and the `SliverAppBar` turns solid color, pinning the Playlist name to the top.
*   **Action Row:** `SliverToBoxAdapter` containing the green circular Play/Shuffle button. Use a `Transform.translate` so it floats half-over the header and half-over the tracklist.
*   **Tracklist:** `SliverList` of `ListTile` widgets. 

### 3.4 Now Playing Screen (`NowPlayingScreen.dart`)
Triggered when tapping the Mini-Player. Usually presented as a full-screen modal bottom sheet.
*   **Background:** Dynamic `LinearGradient` derived from the current album art's primary color, fading to dark grey.
*   **Artwork:** Massive, nearly edge-to-edge `Image`.
*   **Controls:** A layout of `IconButton` widgets. The Play/Pause button is wrapped in a large white circular `Container` with a black icon.
*   **Lyrics:** A `DraggableScrollableSheet` at the bottom, colored slightly lighter than the background, capable of expanding over the artwork when pulled up.

## 4. State Management Integration (Riverpod)
To connect this UI to the Spotube backend:
1.  **`audioPlayerProvider`:** Provides the current track, playback state (playing/paused), and current duration position. The Mini-Player and Now Playing screen listen to this provider to update their UI instantly.
2.  **`playlistProvider`:** Fetches data from the Spotify API. The UI observes this and renders the `SliverList` accordingly.

## 5. Next Steps for Implementation
1.  **Setup Fonts and Colors:** Update `pubspec.yaml` with the font and create a `theme.dart` file.
2.  **Scaffold & Nav:** Build the `MainScaffold.dart` containing the custom Bottom Navigation and Mini-Player.
3.  **Mock Data:** Hardcode some UI screens to perfect the visual look before connecting the Spotube audio extraction backend.
