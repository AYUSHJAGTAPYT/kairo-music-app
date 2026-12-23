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
  bool _isTriggering = false;
  int _sleepToken = 0;
  StreamSubscription? _playerCompleteSub;

  final StreamController<Duration?> _remainingController = StreamController<Duration?>.broadcast();
  Stream<Duration?> get remainingStream => _remainingController.stream;

  SleepTimerOption? get activeOption => _activeOption;
  bool get isActive => _timer != null || _isEndOfTrack;
  bool get isEndOfTrack => _isEndOfTrack;
  Duration? get remaining => _remaining;

  SleepTimerService._internal();

  /// Called by PlaybackQueueNotifier when end-of-track is armed
  void consumeEndOfTrackPause() {
    if (_isEndOfTrack && !_isTriggering) {
      _triggerSleep();
    }
  }

  /// Start a sleep timer with the specified option
  void startTimer(SleepTimerOption option) {
    cancelTimer();
    _sleepToken++;
    _activeOption = option;

    if (option == SleepTimerOption.endOfTrack) {
      _isEndOfTrack = true;
      _remainingController.add(null);
      debugPrint("[SleepTimer] Sleep timer armed for End of Track");

      _playerCompleteSub = AudioPlayerService().player.playerStateStream.listen((state) {
        if (state.processingState.name == 'completed' && _isEndOfTrack && !_isTriggering) {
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
      if (_isTriggering) return;
      if (_remaining == null || _remaining! <= Duration.zero) {
        timer.cancel();
        _triggerSleep();
      } else {
        _remaining = _remaining! - const Duration(seconds: 1);
        _remainingController.add(_remaining);
      }
    });
  }

  void cancelTimer() {
    _sleepToken++;
    _isTriggering = false;
    _timer?.cancel();
    _timer = null;
    _remaining = null;
    _activeOption = null;
    _isEndOfTrack = false;
    _playerCompleteSub?.cancel();
    _playerCompleteSub = null;
    if (!_remainingController.isClosed) {
      _remainingController.add(null);
    }
    debugPrint("[SleepTimer] Timer cancelled");
  }

  Future<void> _triggerSleep() async {
    if (_isTriggering) return;
    _isTriggering = true;
    final token = _sleepToken;
    _timer?.cancel();
    _timer = null;
    _playerCompleteSub?.cancel();
    _playerCompleteSub = null;

    final player = AudioPlayerService().player;
    final initialVol = player.volume;
    try {
      await player.setVolume(initialVol * 0.6);
      await Future.delayed(const Duration(milliseconds: 350));
      if (token != _sleepToken) {
        await player.setVolume(initialVol);
        return;
      }
      await player.setVolume(initialVol * 0.2);
      await Future.delayed(const Duration(milliseconds: 350));
      if (token != _sleepToken) {
        await player.setVolume(initialVol);
        return;
      }
      await player.pause();
    } catch (_) {
      try {
        await player.pause();
      } catch (_) {}
    } finally {
      try {
        await player.setVolume(initialVol);
      } catch (_) {}
    }
    if (token == _sleepToken) {
      cancelTimer();
    }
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
