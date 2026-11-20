import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class AudioDeviceInfo {
  final String deviceName;
  final String deviceType; // 'speaker', 'bluetooth', 'wired'
  final bool isBluetooth;
  final String bluetoothName;
  final bool isWifiConnected;

  const AudioDeviceInfo({
    required this.deviceName,
    required this.deviceType,
    required this.isBluetooth,
    required this.bluetoothName,
    required this.isWifiConnected,
  });

  factory AudioDeviceInfo.defaultSpeaker() => const AudioDeviceInfo(
        deviceName: 'This Phone',
        deviceType: 'speaker',
        isBluetooth: false,
        bluetoothName: '',
        isWifiConnected: false,
      );

  factory AudioDeviceInfo.fromMap(Map<dynamic, dynamic> map) {
    return AudioDeviceInfo(
      deviceName: map['deviceName'] as String? ?? 'This Phone',
      deviceType: map['deviceType'] as String? ?? 'speaker',
      isBluetooth: map['isBluetooth'] as bool? ?? false,
      bluetoothName: map['bluetoothName'] as String? ?? '',
      isWifiConnected: map['isWifiConnected'] as bool? ?? false,
    );
  }
}

class AudioDeviceService {
  static const MethodChannel _channel = MethodChannel('com.spotify.legit/audio_route');
  static final AudioDeviceService instance = AudioDeviceService._internal();

  AudioDeviceService._internal() {
    _startPolling();
  }

  final _controller = StreamController<AudioDeviceInfo>.broadcast();
  Stream<AudioDeviceInfo> get deviceStream => _controller.stream;

  AudioDeviceInfo _currentDevice = AudioDeviceInfo.defaultSpeaker();
  AudioDeviceInfo get currentDevice => _currentDevice;

  Timer? _timer;

  void _startPolling() {
    refreshDeviceInfo();
    // Poll hardware state periodically so connected Bluetooth or Wi-Fi status changes are picked up live
    _timer = Timer.periodic(const Duration(seconds: 4), (_) => refreshDeviceInfo());
  }

  Future<AudioDeviceInfo> refreshDeviceInfo() async {
    try {
      final res = await _channel.invokeMethod<Map<dynamic, dynamic>>('getAudioDeviceInfo');
      if (res != null) {
        final info = AudioDeviceInfo.fromMap(res);
        _currentDevice = info;
        _controller.add(info);
        return info;
      }
    } catch (e) {
      debugPrint('Error getting audio device info: $e');
    }
    return _currentDevice;
  }

  Future<void> openBluetoothSettings() async {
    try {
      await _channel.invokeMethod('openBluetoothSettings');
    } catch (e) {
      debugPrint('Error opening Bluetooth settings: $e');
    }
  }

  Future<void> openCastSettings() async {
    try {
      await _channel.invokeMethod('openCastSettings');
    } catch (e) {
      debugPrint('Error opening Cast settings: $e');
    }
  }

  void dispose() {
    _timer?.cancel();
    _controller.close();
  }
}
