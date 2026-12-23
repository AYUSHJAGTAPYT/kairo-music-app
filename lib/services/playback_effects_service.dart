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
  int _fadeToken = 0;

  void cancelActiveFade() {
    _fadeToken++;
  }

  Future<void> applySavedEffects(AudioPlayer player, AndroidEqualizer? eq) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final speed = prefs.getDouble('kairo_playback_speed') ?? prefs.getDouble('spotify_playback_speed') ?? 1.0;
      if ((speed - 1.0).abs() > 0.01) {
        await player.setSpeed(speed.clamp(0.5, 2.0));
      }
      await applyVolume(player);
      if (eq != null) {
        final preset = prefs.getString('kairo_eq_preset') ?? prefs.getString('spotify_eq_preset') ?? 'flat';
        if (preset != 'flat') {
          await eq.setEnabled(true);
          final params = await eq.parameters;
          final bands = params.bands;
          if (bands.isNotEmpty) {
            final minGain = params.minDecibels;
            final maxGain = params.maxDecibels;
            final gains = switch (preset) {
              'bassBoost' => [maxGain * 0.75, maxGain * 0.5, 0.0, 0.0, 0.0],
              'vocalClarity' => [minGain * 0.2, 0.0, maxGain * 0.4, maxGain * 0.6, maxGain * 0.5],
              'electronic' => [maxGain * 0.8, maxGain * 0.4, 0.0, maxGain * 0.4, maxGain * 0.7],
              'rock' => [maxGain * 0.5, maxGain * 0.25, -maxGain * 0.1, maxGain * 0.35, maxGain * 0.6],
              _ => List<double>.filled(bands.length, 0.0),
            };
            for (int i = 0; i < bands.length && i < gains.length; i++) {
              await bands[i].setGain(gains[i].clamp(minGain, maxGain));
            }
          }
        }
      }
    } catch (_) {}
  }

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
    final token = ++_fadeToken;
    const steps = 15;
    final stepDuration = Duration(milliseconds: (duration.inMilliseconds / steps).round());
    final startVol = player.volume;

    for (int i = steps; i >= 0; i--) {
      if (token != _fadeToken) return;
      final vol = (startVol * (i / steps)).clamp(0.0, 1.0);
      try {
        await player.setVolume(vol);
      } catch (_) {}
      await Future.delayed(stepDuration);
    }
  }

  /// Smoothly fades in player volume from 0.0 up to targetVolume
  Future<void> fadeIn(AudioPlayer player, Duration duration) async {
    final token = ++_fadeToken;
    const steps = 15;
    final stepDuration = Duration(milliseconds: (duration.inMilliseconds / steps).round());
    final target = targetVolume;

    try {
      await player.setVolume(0.0);
    } catch (_) {}

    for (int i = 1; i <= steps; i++) {
      if (token != _fadeToken) return;
      final vol = (target * (i / steps)).clamp(0.0, 1.0);
      try {
        await player.setVolume(vol);
      } catch (_) {}
      await Future.delayed(stepDuration);
    }
  }
}
