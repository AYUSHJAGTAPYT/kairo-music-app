# Replica Recon Map: Spotify Mobile (Android)

**Target App**: Spotify (`com.spotify.music`)  
**Target Platform**: Android (Physical Device Samsung SM-E176B, Android 14)  
**Extraction Method**: Live USB Debugging via ADB UIAutomator + Framebuffer screencap  
**Recon Date**: October 2026  
**Pipeline**: Antigravity Replica Skill (Stage 1: Recon)  

---

## 1. Sources & Evidence
| Source | Data Extracted | Validation |
|---|---|---|
| Connected Android Device (`RZGL70CPS8F`) | Real UI hierarchy, element classes, bounds, view IDs | `adb shell uiautomator dump` |
| Live Screen Captures | Pixel dimensions, layout spacing, color hexes, real cover artwork | `adb shell screencap -p` |
| Local UI Kit (`C:\Users\rutuj\Downloads\Spotify - Mobile UI Kit (Community)`) | Vector icons, typography specs, standard component layouts | Local Directory Cross-Check |
| Spotube Engine (`..\spotube`) | `flutter_new_pipe_extractor`, audio pipeline, player streams | Code Inspection |

---

## 2. Screen Inventory

| ID | Screen Name | Route / Entry Point | Purpose | Key Components | States Audited |
|---|---|---|---|---|---|
| **S01** | Home Feed | Bottom Nav Tab 1 (`Tab 1 of 5`) | Daily curated music discovery | Top Bar with Avatar "A" & Filter Pills, 8 Quick Picks Grid, "Jump back in" horizontal carousel, "Albums featuring songs you like" carousel, floating Mini-Player | Populated, Filtered (All/Music/Podcasts) |
| **S02** | Search & Explore | Bottom Nav Tab 2 (`Tab 2 of 5`) | Music, podcast, and artist search | Search Input Bar, Camera Scan CTA, Browse All category tiles, video preview cards | Empty, Typing, Category Results |
| **S03** | Your Library | Bottom Nav Tab 3 (`Tab 3 of 5`) | Saved playlists, pinned songs, followed artists | Header with Avatar & Search/Add icons, Content filter pills (`Playlists`, `Artists`), Sort bar (`Recents`), Pinned `Liked Songs` tile, Artist list (`B Praak`, `Neha Kakkar`, `Badshah`, `Arijit Singh`), "Add artists" button | List view, Filtered view |
| **S04** | Premium Store | Bottom Nav Tab 4 (`Tab 4 of 5`) | Subscription tiers & benefits | Plan comparison cards, ₹139/month standard plan, Razorpay/UPI gateway CTA | Active Trial, Subscription options |
| **S05** | Create Hub | Bottom Nav Tab 5 (`Tab 5 of 5`) | Playlist creation & social listening | Bottom modal sheet with: 1) `Playlist`, 2) `Collaborative playlist`, 3) `Blend` | Default, Dialog open, Form active |
| **S06** | Now Playing Fullscreen | Tap floating Mini-Player | Immersive song playback & lyrics | Header context, dynamic cover canvas, Track title & artist, green Liked checkmark, Time scrubber (`0:31`/`2:25`), Play/Pause, Shuffle, Prev/Next, Sleep Timer, Connect to Device (`TWS.`), Share, Queue, Lyrics preview card | Playing, Paused, Seeking, Lyrics open |
| **S07** | User Profile | Tap Avatar "A" in top bar | User profile details & account settings | Avatar header, user "Ayush Jagtap", "View profile", "Add account", "Recents", "Your Updates", "Settings and privacy" | View mode, Settings drawer |
| **S08** | Playlist View (Liked Songs) | Tap "Liked Songs" tile on S01 or S03 | 58 Liked songs playlist playback | Gradient header with cover art & user avatar, Download pill, Shuffle toggle, Giant Green Play FAB, 10+ real tracks with audio playback | Playing, Shuffle, Scrolled |

---

## 3. Deep Button & Section Audit (100% Extracted from Real App Dumps)

### S01: Home Screen
- **Avatar Button**: Center `(91, 168)`, Content Description: `"Go to profile and settings"`. Navigates to S07.
- **Filter Pills**:
  - `"All"`: Bounds `[215,143][258,193]`
  - `"Music"`: Bounds `[371,143][467,193]`
  - `"Podcasts"`: Bounds `[580,143][728,193]`
- **8-Tile Quick Picks Grid**:
  1. `Liked Songs` (`assets/covers/quick_liked.png`) -> opens S08.
  2. `Gym workout Hindi songs` (`assets/covers/quick_gym_hindi.png`) -> plays song.
  3. `Illuminati Radio` (`assets/covers/quick_illuminati.png`) -> plays song.
  4. `GYM Hindi Playlist 🦍` (`assets/covers/quick_gym_playlist.png`) -> plays song.
  5. `TRENDING BADDIE SONGS 🩷🎀` (`assets/covers/quick_baddie.png`) -> plays song.
  6. `KALYANI 🍁 [ Hindi Version ]` (`assets/covers/quick_kalyani.png`) -> plays song.
  7. `I-Pop Icons` (`assets/covers/quick_ipop.png`) -> plays song.
  8. `BRAZILIAN PHONK ᴮᴿ 2026 🔥` (`assets/covers/quick_phonk.png`) -> plays song.
- **Section: "Jump back in"**:
  - Card 1: `GYM POWER #ALPHA MALE` (`assets/covers/card_gym_power.png`)
  - Card 2: `Bollywood Dance Music` (`assets/covers/card_bollywood_dance.png`)
  - Card 3: `Trending Valentine's Hits` (`assets/ui_kit/Album View.png`)
- **Section: "Albums featuring songs you like"**:
  - Card 1: `BAILA LENTO` (`assets/covers/album_baila_lento.png`)
  - Card 2: `Kohram` (`assets/covers/album_kohram.png`)
  - Card 3: `Prince (Soundtrack)` (`assets/ui_kit/Track View.png`)

### S05: Create Sheet (Dump: `real_spotify_create_dump.xml`)
- **Option 1**: `Playlist`
  - Subtitle: `"Create a playlist with songs or episodes"`
  - Action: Launches interactive modal to name playlist and add tracks to user library.
- **Option 2**: `Collaborative playlist`
  - Subtitle: `"Create a playlist together with friends"`
  - Action: Generates shareable join link and QR invite.
- **Option 3**: `Blend`
  - Subtitle: `"Combine your friends’ tastes into a playlist"`
  - Action: Launches Blend pairing screen with friend invite flow.

### S06: Now Playing Screen (Dump: `real_spotify_nowplaying_dump.xml`)
- **Header context**: `"Playing from Playlist"` / `"Liked Songs"`
- **More options button**: ID `com.spotify.music:id/more_options`, bounds `[933,134][1046,247]`
- **Artwork Canvas**: Bounds `[68,281][1012,1225]`
- **Track Title**: `"Majboor"`, ID `track_info_view_title`
- **Track Subtitle**: `"Sheheryar Rehan, Zoha Waseem"`, ID `track_info_view_subtitle`
- **Like/Saved Checkmark**: ID `add_to_button`, Content Description: `"Item added"`
- **Seekbar**: ID `seekbar`, bounds `[23,1639][1057,1729]`
- **Timestamps**: Position (`0:31`, ID `position_text`) / Duration (`2:25`, ID `duration_text`)
- **Shuffle Button**: Content Description: `"Stop shuffling tracks"`, bounds `[45,1840][158,1953]`
- **Previous Button**: Content Description: `"Previous"`, bounds `[244,1829][379,1964]`
- **Play/Pause Giant Button**: ID `nowplaying_elements_playpause_button`, bounds `[450,1806][630,1986]`
- **Next Button**: Content Description: `"Next"`, bounds `[701,1829][836,1964]`
- **Sleep Timer Button**: Content Description: `"Sleep timer"`, bounds `[922,1840][1035,1953]`
- **Connect Device Button**: Content Description: `"Connect to a device. Opens the devices menu"`, text: `"TWS."`
- **Share Button**: Content Description: `"Share"`, bounds `[773,2032][915,2174]`
- **Queue Button**: ID `queue_button`, Content Description: `"Go to Queue"`
- **Lyrics preview card**: Text `"Lyrics preview"` / `"Show lyrics"`

### S07: User Profile (Dump: `real_spotify_profile_dump.xml`)
- **User Avatar & Name**: `"Ayush Jagtap"`, bounds `[215,171][555,239]`
- **Profile Action**: `"View profile"`, bounds `[215,250][414,300]`
- **List Item 1**: `"Add account"`
- **List Item 2**: `"Recents"`
- **List Item 3**: `"Your Updates"`
- **List Item 4**: `"Settings and privacy"`

---

## 4. User Flows

### F01: Core Listening Flow
1. User opens App Shell (S01).
2. Taps "Liked Songs" or any song card (e.g. "Majboor").
3. `AudioPlayerService` activates `NewPipeExtractor` on Android to stream live audio.
4. Floating Mini-Player appears docking at bottom with crimson/canvas color `#6E0A10`.
5. Tapping Mini-Player slides up S06 (Now Playing Screen).
6. User can scrub seekbar, toggle shuffle, or pause/resume.

### F02: Social Creation Flow
1. User taps Tab 5 (`Create`).
2. S05 modal bottom sheet slides up showing 3 options: `Playlist`, `Collaborative playlist`, `Blend`.
3. Tapping `Playlist` opens interactive name input dialog; on submit, adds playlist to Riverpod state.
4. Tapping `Blend` displays friend pairing code and share invite.

### F03: Library Navigation Flow
1. User taps Tab 3 (`Your Library`).
2. Filter chips allow filtering by `Playlists` or `Artists`.
3. Pinned Liked Songs tile opens S08.
4. Tapping artist (`Arijit Singh`, `Badshah`) shows artist catalog.
