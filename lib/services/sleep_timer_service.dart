import 'dart:async';
import 'package:flutter/foundation.dart';
import 'audio_player_service.dart';

enum SleepTimerOption {
  fiveMinutes,
  tenMinutes,
  fifteenMinutes,
  thirtyMinutes,
  fortyFiveMinutes,
  oneHour,
  endOfTrack,
}

class SleepTimerService {
  static final SleepTimerService _instance = SleepTimerService._internal();
  factory SleepTimerService() => _instance;

  Timer? _timer;
  Duration? _remaining;
  SleepTimerOption? _activeOption;
  bool _isEndOfTrack = false;
  StreamSubscription? _playerCompleteSub;

  final StreamController<Duration?> _remainingController = StreamController<Duration?>.broadcast();
  Stream<Duration?> get remainingStream => _remainingController.stream;

  SleepTimerOption? get activeOption => _activeOption;
  bool get isActive => _timer != null || _isEndOfTrack;
  Duration? get remaining => _remaining;

  SleepTimerService._internal();

  /// Start a sleep timer with the specified option
  void startTimer(SleepTimerOption option) {
    cancelTimer();
    _activeOption = option;

    if (option == SleepTimerOption.endOfTrack) {
      _isEndOfTrack = true;
      _remainingController.add(null);
      debugPrint("[SleepTimer] Sleep timer armed for End of Track");

      // Listen for track completion
      _playerCompleteSub = AudioPlayerService().player.playerStateStream.listen((state) {
        if (state.processingState.name == 'completed') {
          _triggerSleep();
        }
      });
      return;
    }

    final duration = _getDurationForOption(option);
    _remaining = duration;
    _remainingController.add(_remaining);
    debugPrint("[SleepTimer] Started timer for ${duration.inMinutes} minutes");

    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_remaining == null || _remaining! <= Duration.zero) {
        _triggerSleep();
      } else {
        _remaining = _remaining! - const Duration(seconds: 1);
        _remainingController.add(_remaining);
      }
    });
  }

  void cancelTimer() {
    _timer?.cancel();
    _timer = null;
    _remaining = null;
    _activeOption = null;
    _isEndOfTrack = false;
    _playerCompleteSub?.cancel();
    _playerCompleteSub = null;
    _remainingController.add(null);
    debugPrint("[SleepTimer] Timer cancelled");
  }

  Future<void> _triggerSleep() async {
    debugPrint("[SleepTimer] Sleep timer expired! Fading out audio...");
    final player = AudioPlayerService().player;
    try {
      // Gentle 3-step volume fade
      final initialVol = player.volume;
      await player.setVolume(initialVol * 0.6);
      await Future.delayed(const Duration(milliseconds: 400));
      await player.setVolume(initialVol * 0.2);
      await Future.delayed(const Duration(milliseconds: 400));
      await player.pause();
      await player.setVolume(initialVol); // Restore volume for next session
    } catch (_) {
      player.pause();
    }
    cancelTimer();
  }

  Duration _getDurationForOption(SleepTimerOption option) {
    switch (option) {
      case SleepTimerOption.fiveMinutes:
        return const Duration(minutes: 5);
      case SleepTimerOption.tenMinutes:
        return const Duration(minutes: 10);
      case SleepTimerOption.fifteenMinutes:
        return const Duration(minutes: 15);
      case SleepTimerOption.thirtyMinutes:
        return const Duration(minutes: 30);
      case SleepTimerOption.fortyFiveMinutes:
        return const Duration(minutes: 45);
      case SleepTimerOption.oneHour:
        return const Duration(hours: 1);
      case SleepTimerOption.endOfTrack:
        return Duration.zero;
    }
  }

  String getOptionLabel(SleepTimerOption option) {
    switch (option) {
      case SleepTimerOption.fiveMinutes:
        return "5 minutes";
      case SleepTimerOption.tenMinutes:
        return "10 minutes";
      case SleepTimerOption.fifteenMinutes:
        return "15 minutes";
      case SleepTimerOption.thirtyMinutes:
        return "30 minutes";
      case SleepTimerOption.fortyFiveMinutes:
        return "45 minutes";
      case SleepTimerOption.oneHour:
        return "1 hour";
      case SleepTimerOption.endOfTrack:
        return "End of track";
    }
  }
}
