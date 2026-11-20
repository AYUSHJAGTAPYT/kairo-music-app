import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum SpotifyVolumeLevel {
  quiet,
  normal,
  loud,
}

class PlaybackEffectsService {
  static final PlaybackEffectsService _instance = PlaybackEffectsService._internal();
  factory PlaybackEffectsService() => _instance;
  PlaybackEffectsService._internal();

  static const String _prefCrossfadeKey = "spotify_crossfade_seconds";
  static const String _prefNormalizeKey = "spotify_normalize_volume";
  static const String _prefVolumeLevelKey = "spotify_volume_level";

  int _crossfadeSeconds = 0; // 0 = Off, 1 to 12 seconds
  bool _normalizeVolume = true;
  SpotifyVolumeLevel _volumeLevel = SpotifyVolumeLevel.normal;

  int get crossfadeSeconds => _crossfadeSeconds;
  bool get normalizeVolume => _normalizeVolume;
  SpotifyVolumeLevel get volumeLevel => _volumeLevel;

  double get targetVolume {
    if (!_normalizeVolume) return 1.0;
    switch (_volumeLevel) {
      case SpotifyVolumeLevel.quiet:
        return 0.65;
      case SpotifyVolumeLevel.normal:
        return 0.85;
      case SpotifyVolumeLevel.loud:
        return 1.0;
    }
  }

  String get volumeLevelLabel {
    switch (_volumeLevel) {
      case SpotifyVolumeLevel.quiet:
        return "Quiet (65%)";
      case SpotifyVolumeLevel.normal:
        return "Normal (Recommended - 85%)";
      case SpotifyVolumeLevel.loud:
        return "Loud (100%)";
    }
  }

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _crossfadeSeconds = prefs.getInt(_prefCrossfadeKey) ?? 0;
    _normalizeVolume = prefs.getBool(_prefNormalizeKey) ?? true;
    final lvlStr = prefs.getString(_prefVolumeLevelKey) ?? 'normal';
    _volumeLevel = SpotifyVolumeLevel.values.firstWhere(
      (e) => e.name == lvlStr,
      orElse: () => SpotifyVolumeLevel.normal,
    );
  }

  Future<void> setCrossfadeSeconds(int seconds) async {
    _crossfadeSeconds = seconds.clamp(0, 12);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefCrossfadeKey, _crossfadeSeconds);
    debugPrint("[PlaybackEffects] Crossfade set to: ${_crossfadeSeconds}s");
  }

  Future<void> setNormalizeVolume(bool enabled, AudioPlayer? player) async {
    _normalizeVolume = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefNormalizeKey, enabled);
    if (player != null) {
      await applyVolume(player);
    }
    debugPrint("[PlaybackEffects] Normalize volume set to: $enabled (Volume: $targetVolume)");
  }

  Future<void> setVolumeLevel(SpotifyVolumeLevel level, AudioPlayer? player) async {
    _volumeLevel = level;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefVolumeLevelKey, level.name);
    if (player != null) {
      await applyVolume(player);
    }
    debugPrint("[PlaybackEffects] Volume level set to: ${level.name} ($targetVolume)");
  }

  Future<void> applyVolume(AudioPlayer player) async {
    try {
      await player.setVolume(targetVolume);
    } catch (_) {}
  }

  /// Smoothly fades out player volume over the given duration
  Future<void> fadeOut(AudioPlayer player, Duration duration) async {
    final steps = 15;
    final stepDuration = Duration(milliseconds: (duration.inMilliseconds / steps).round());
    final startVol = player.volume;

    for (int i = steps; i >= 0; i--) {
      final vol = (startVol * (i / steps)).clamp(0.0, 1.0);
      try {
        await player.setVolume(vol);
      } catch (_) {}
      await Future.delayed(stepDuration);
    }
  }

  /// Smoothly fades in player volume from 0.0 up to targetVolume
  Future<void> fadeIn(AudioPlayer player, Duration duration) async {
    final steps = 15;
    final stepDuration = Duration(milliseconds: (duration.inMilliseconds / steps).round());
    final target = targetVolume;

    try {
      await player.setVolume(0.0);
    } catch (_) {}

    for (int i = 1; i <= steps; i++) {
      final vol = (target * (i / steps)).clamp(0.0, 1.0);
      try {
        await player.setVolume(vol);
      } catch (_) {}
      await Future.delayed(stepDuration);
    }
  }
}
