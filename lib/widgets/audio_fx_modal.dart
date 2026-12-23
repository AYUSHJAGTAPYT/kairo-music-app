import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers.dart';
import '../services/playback_effects_service.dart';
import '../theme.dart';

enum EqualizerPreset {
  flat("Studio Flat", "Balanced reference sound", Icons.graphic_eq),
  bassBoost("Bass Boost", "Deep, punchy low-end", Icons.speaker),
  vocalClarity("Vocal Clarity", "Crisp highs and warm vocals", Icons.mic),
  electronic("Club / EDM", "Enhanced sub-bass and crisp highs", Icons.nightlife),
  rock("Rock & Stage", "Wide dynamics and driving guitars", Icons.album);

  final String title;
  final String subtitle;
  final IconData icon;
  const EqualizerPreset(this.title, this.subtitle, this.icon);
}

class AudioFxModal extends ConsumerStatefulWidget {
  const AudioFxModal({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const AudioFxModal(),
    );
  }

  @override
  ConsumerState<AudioFxModal> createState() => _AudioFxModalState();
}

class _AudioFxModalState extends ConsumerState<AudioFxModal> {
  static const String _prefPresetKey = "kairo_eq_preset";
  static const String _prefSpeedKey = "kairo_playback_speed";
  static const String _legacyPrefPresetKey = "spotify_eq_preset";
  static const String _legacyPrefSpeedKey = "spotify_playback_speed";

  EqualizerPreset _selectedPreset = EqualizerPreset.flat;
  double _playbackSpeed = 1.0;
  int _crossfadeSeconds = 0;
  bool _normalizeVolume = true;

  AndroidEqualizer? _androidEqualizer;

  final List<double> _speeds = [0.5, 0.75, 0.9, 1.0, 1.1, 1.25, 1.5, 2.0];

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final savedPreset = prefs.getString(_prefPresetKey) ?? prefs.getString(_legacyPrefPresetKey);
    final savedSpeed = prefs.getDouble(_prefSpeedKey) ?? prefs.getDouble(_legacyPrefSpeedKey) ?? 1.0;

    final effects = PlaybackEffectsService();
    _crossfadeSeconds = effects.crossfadeSeconds;
    _normalizeVolume = effects.normalizeVolume;

    if (savedPreset != null) {
      _selectedPreset = EqualizerPreset.values.firstWhere(
        (e) => e.name == savedPreset,
        orElse: () => EqualizerPreset.flat,
      );
    }
    _playbackSpeed = savedSpeed;

    if (Platform.isAndroid) {
      try {
        _androidEqualizer = ref.read(audioPlayerServiceProvider).androidEqualizer;
        await _androidEqualizer?.setEnabled(_selectedPreset != EqualizerPreset.flat);
        if (_selectedPreset != EqualizerPreset.flat) {
          await _applyPresetToEqualizer(_selectedPreset);
        }
      } catch (_) {}
    }

    if (mounted) setState(() {});
  }

  Future<void> _applyPreset(EqualizerPreset preset) async {
    HapticFeedback.selectionClick();
    setState(() => _selectedPreset = preset);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefPresetKey, preset.name);

    if (_androidEqualizer != null) {
      await _androidEqualizer!.setEnabled(preset != EqualizerPreset.flat);
      await _applyPresetToEqualizer(preset);
    }
  }

  Future<void> _applyPresetToEqualizer(EqualizerPreset preset) async {
    if (_androidEqualizer == null) return;
    try {
      final params = await _androidEqualizer!.parameters;
      final bands = params.bands;
      if (bands.isEmpty) return;

      final minGain = params.minDecibels;
      final maxGain = params.maxDecibels;

      List<double> gains;
      switch (preset) {
        case EqualizerPreset.bassBoost:
          gains = [maxGain * 0.75, maxGain * 0.5, 0.0, 0.0, 0.0];
          break;
        case EqualizerPreset.vocalClarity:
          gains = [minGain * 0.2, 0.0, maxGain * 0.4, maxGain * 0.6, maxGain * 0.5];
          break;
        case EqualizerPreset.electronic:
          gains = [maxGain * 0.8, maxGain * 0.4, 0.0, maxGain * 0.4, maxGain * 0.7];
          break;
        case EqualizerPreset.rock:
          gains = [maxGain * 0.5, maxGain * 0.25, -maxGain * 0.1, maxGain * 0.35, maxGain * 0.6];
          break;
        case EqualizerPreset.flat:
          gains = List.filled(bands.length, 0.0);
          break;
      }

      for (int i = 0; i < bands.length && i < gains.length; i++) {
        await bands[i].setGain(gains[i].clamp(minGain, maxGain));
      }
    } catch (_) {}
  }

  Future<void> _setSpeed(double speed) async {
    HapticFeedback.lightImpact();
    setState(() => _playbackSpeed = speed);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_prefSpeedKey, speed);

    final player = ref.read(audioPlayerServiceProvider).player;
    try {
      await player.setSpeed(speed);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFF1E1E1E),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            // Top Grab handle
            const SizedBox(height: 12),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),

            // Header Row
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20.0),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1ED760).withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.tune, color: Color(0xFF1ED760), size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Sound Studio",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Montserrat',
                          ),
                        ),
                        Text(
                          "Audio Equalizer & Enhancement",
                          style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white70),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            const Divider(color: Colors.white10, height: 24),

            Expanded(
              child: ListView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 20.0),
                children: [
                  // Playback Speed Selector
                  const Text(
                    "PLAYBACK SPEED",
                    style: TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: Row(
                      children: _speeds.map((s) {
                        final isSelected = (_playbackSpeed - s).abs() < 0.05;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8.0),
                          child: ChoiceChip(
                            label: Text(
                              s == 1.0 ? "1.0x (Normal)" : "${s}x",
                              style: TextStyle(
                                color: isSelected ? Colors.black : Colors.white,
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                fontSize: 13,
                              ),
                            ),
                            selected: isSelected,
                            selectedColor: const Color(0xFF1ED760),
                            backgroundColor: const Color(0xFF282828),
                            onSelected: (_) => _setSpeed(s),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                              side: BorderSide(
                                color: isSelected ? const Color(0xFF1ED760) : Colors.transparent,
                              ),
                            ),
                            showCheckmark: false,
                          ),
                        );
                      }).toList(),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Equalizer Presets
                  const Text(
                    "EQUALIZER PRESETS",
                    style: TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ...EqualizerPreset.values.map((preset) {
                    final isSelected = _selectedPreset == preset;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? const Color(0xFF1ED760).withValues(alpha: 0.12)
                            : const Color(0xFF282828),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSelected
                              ? const Color(0xFF1ED760)
                              : Colors.white.withValues(alpha: 0.05),
                          width: 1.2,
                        ),
                      ),
                      child: ListTile(
                        leading: Icon(
                          preset.icon,
                          color: isSelected ? const Color(0xFF1ED760) : Colors.white70,
                          size: 22,
                        ),
                        title: Text(
                          preset.title,
                          style: TextStyle(
                            color: isSelected ? const Color(0xFF1ED760) : Colors.white,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                        subtitle: Text(
                          preset.subtitle,
                          style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                        ),
                        trailing: isSelected
                            ? const Icon(Icons.check_circle, color: Color(0xFF1ED760), size: 20)
                            : null,
                        onTap: () => _applyPreset(preset),
                      ),
                    );
                  }),

                  const SizedBox(height: 20),

                  // Crossfade Slider
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        "CROSSFADE",
                        style: TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.2,
                        ),
                      ),
                      Text(
                        _crossfadeSeconds == 0 ? "Off" : "${_crossfadeSeconds}s",
                        style: const TextStyle(
                          color: Color(0xFF1ED760),
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 4,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                      activeTrackColor: const Color(0xFF1ED760),
                      inactiveTrackColor: Colors.white24,
                      thumbColor: Colors.white,
                    ),
                    child: Slider(
                      value: _crossfadeSeconds.toDouble(),
                      min: 0,
                      max: 12,
                      divisions: 12,
                      onChanged: (val) {
                        setState(() => _crossfadeSeconds = val.round());
                        PlaybackEffectsService().setCrossfadeSeconds(val.round());
                      },
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Volume Normalization Switch
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF282828),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "Normalize Volume",
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              "Set the same volume level for all tracks",
                              style: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                            ),
                          ],
                        ),
                        Switch(
                          value: _normalizeVolume,
                          activeThumbColor: const Color(0xFF1ED760),
                          onChanged: (val) {
                            setState(() => _normalizeVolume = val);
                            final player = ref.read(audioPlayerServiceProvider).player;
                            PlaybackEffectsService().setNormalizeVolume(val, player);
                          },
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
