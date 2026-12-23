import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:palette_generator/palette_generator.dart';
import 'audio_player_service.dart';

class TrackPalette {
  final Color primary;
  final Color gradientTop;
  final Color gradientBottom;
  final Color lyricsCard;
  final Color miniPlayer;

  const TrackPalette({
    required this.primary,
    required this.gradientTop,
    required this.gradientBottom,
    required this.lyricsCard,
    required this.miniPlayer,
  });

  static const TrackPalette fallback = TrackPalette(
    primary: Color(0xFF282828),
    gradientTop: Color(0xFF381216),
    gradientBottom: Color(0xFF121212),
    lyricsCard: Color(0xFF8B2B1E),
    miniPlayer: Color(0xFF421014),
  );
}

class PaletteService {
  static final PaletteService instance = PaletteService._internal();
  PaletteService._internal();

  final Map<String, TrackPalette> _cache = {};

  String _cacheKey(TrackMetadata track) => "${track.title.trim().toLowerCase()}_${track.artist.trim().toLowerCase()}";

  static Color _ensureDarkReadableBg(Color c) {
    final hsl = HSLColor.fromColor(c);
    // Clamp lightness so white text always meets WCAG AA (>= 4.5:1 contrast)
    if (hsl.lightness > 0.36) {
      return hsl.withLightness(0.34).toColor();
    }
    return c;
  }

  /// Generates deterministic colors from track name if offline / image fails
  TrackPalette _generateFromSeed(String seed) {
    int hash = 0;
    for (int i = 0; i < seed.length; i++) {
      hash = seed.codeUnitAt(i) + ((hash << 5) - hash);
    }
    final hue = (hash.abs() % 360).toDouble();
    final primary = HSLColor.fromAHSL(1.0, hue, 0.65, 0.32).toColor();
    final top = HSLColor.fromAHSL(1.0, hue, 0.70, 0.25).toColor();
    final bottom = const Color(0xFF121212);
    final lyrics = HSLColor.fromAHSL(1.0, hue, 0.72, 0.30).toColor();
    final mini = HSLColor.fromAHSL(1.0, hue, 0.60, 0.20).toColor();

    return TrackPalette(
      primary: primary,
      gradientTop: top,
      gradientBottom: bottom,
      lyricsCard: lyrics,
      miniPlayer: mini,
    );
  }

  Future<TrackPalette> getPalette(TrackMetadata track) async {
    final key = _cacheKey(track);
    if (_cache.containsKey(key)) {
      return _cache[key]!;
    }

    ImageProvider? imageProvider;
    if (track.artworkUrl != null && track.artworkUrl!.isNotEmpty) {
      imageProvider = NetworkImage(track.artworkUrl!);
    } else if (track.assetArtwork != null && track.assetArtwork!.isNotEmpty) {
      imageProvider = AssetImage(track.assetArtwork!);
    }

    if (imageProvider == null) {
      final pal = _generateFromSeed(track.title + track.artist);
      return pal;
    }

    try {
      final generator = await PaletteGenerator.fromImageProvider(
        imageProvider,
        size: const Size(100, 100),
        maximumColorCount: 16,
      ).timeout(const Duration(seconds: 3));

      final dominant = generator.vibrantColor?.color ??
          generator.dominantColor?.color ??
          generator.darkVibrantColor?.color ??
          generator.mutedColor?.color ??
          const Color(0xFF3E1218);

      final darkVibrant = generator.darkVibrantColor?.color ??
          generator.darkMutedColor?.color ??
          Color.lerp(dominant, Colors.black, 0.55)!;

      final rawLyrics = generator.vibrantColor?.color ??
          generator.darkVibrantColor?.color ??
          Color.lerp(dominant, Colors.black, 0.25)!;

      final miniColor = generator.darkVibrantColor?.color ??
          Color.lerp(dominant, Colors.black, 0.6)!;

      final pal = TrackPalette(
        primary: dominant,
        gradientTop: _ensureDarkReadableBg(darkVibrant),
        gradientBottom: const Color(0xFF121212),
        lyricsCard: _ensureDarkReadableBg(rawLyrics),
        miniPlayer: _ensureDarkReadableBg(miniColor),
      );

      if (_cache.length > 80) {
        _cache.remove(_cache.keys.first);
      }
      _cache[key] = pal;
      return pal;
    } catch (_) {
      // Do not permanently cache synthetic offline fallback so real artwork extracts when back online
      return _generateFromSeed(track.title + track.artist);
    }
  }
}

final trackPaletteProvider = FutureProvider.family<TrackPalette, TrackMetadata?>((ref, track) async {
  if (track == null) return TrackPalette.fallback;
  return PaletteService.instance.getPalette(track);
});
