import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class SecurityStatus {
  final bool isSecure;
  final bool isRooted;
  final bool isEmulator;
  final bool isDebugger;
  final bool isTampered;
  final bool isHooked;
  final String signatureSha256;
  final List<String> violations;

  const SecurityStatus({
    required this.isSecure,
    required this.isRooted,
    required this.isEmulator,
    required this.isDebugger,
    required this.isTampered,
    required this.isHooked,
    required this.signatureSha256,
    required this.violations,
  });

  factory SecurityStatus.clean() {
    return const SecurityStatus(
      isSecure: true,
      isRooted: false,
      isEmulator: false,
      isDebugger: false,
      isTampered: false,
      isHooked: false,
      signatureSha256: "",
      violations: [],
    );
  }

  factory SecurityStatus.fromMap(Map<dynamic, dynamic> map) {
    final rawViolations = map['violations'] as List<dynamic>? ?? [];
    return SecurityStatus(
      isSecure: map['isSecure'] as bool? ?? true,
      isRooted: map['isRooted'] as bool? ?? false,
      isEmulator: map['isEmulator'] as bool? ?? false,
      isDebugger: map['isDebugger'] as bool? ?? false,
      isTampered: map['isTampered'] as bool? ?? false,
      isHooked: map['isHooked'] as bool? ?? false,
      signatureSha256: (map['signatureSha256'] ?? "").toString(),
      violations: rawViolations.map((e) => e.toString()).toList(),
    );
  }
}

class AppSecurityService {
  static final AppSecurityService instance = AppSecurityService._internal();
  AppSecurityService._internal();

  static const MethodChannel _channel = MethodChannel("com.spotify.legit/audio_route");

  SecurityStatus _cachedStatus = SecurityStatus.clean();
  SecurityStatus get status => _cachedStatus;

  /// Runs the full production security scan
  Future<SecurityStatus> checkSecurity() async {
    try {
      final res = await _channel.invokeMethod<Map<dynamic, dynamic>>("checkSecurityStatus");
      if (res != null) {
        _cachedStatus = SecurityStatus.fromMap(res);
        if (!_cachedStatus.isSecure) {
          debugPrint("[AppSecurityService] Security Alert: ${_cachedStatus.violations}");
        }
        return _cachedStatus;
      }
    } catch (e) {
      debugPrint("[AppSecurityService] Failed to query security status: $e");
    }
    return _cachedStatus;
  }
}
