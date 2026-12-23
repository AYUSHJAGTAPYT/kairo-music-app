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
    final rawViolations = (map['violations'] is List) ? (map['violations'] as List) : const [];
    final violations = rawViolations.map((e) => e.toString()).toList();
    final isRooted = map['isRooted'] == true;
    final isEmulator = map['isEmulator'] == true;
    final isDebugger = map['isDebugger'] == true;
    final isTampered = map['isTampered'] == true;
    final isHooked = map['isHooked'] == true;
    final reportedSecure = map['isSecure'] == true;
    final isSecure = reportedSecure && violations.isEmpty && !isRooted && !isTampered && !isHooked && !isDebugger;

    return SecurityStatus(
      isSecure: isSecure,
      isRooted: isRooted,
      isEmulator: isEmulator,
      isDebugger: isDebugger,
      isTampered: isTampered,
      isHooked: isHooked,
      signatureSha256: (map['signatureSha256'] ?? "").toString(),
      violations: violations,
    );
  }
}

class AppSecurityService {
  static final AppSecurityService instance = AppSecurityService._internal();
  AppSecurityService._internal();

  static const MethodChannel _channel = MethodChannel("com.spotify.legit/audio_route");

  SecurityStatus _cachedStatus = SecurityStatus.clean();
  SecurityStatus get status => _cachedStatus;

  /// Runs the full production security scan (fail-closed in release builds on Android errors)
  Future<SecurityStatus> checkSecurity() async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return _cachedStatus;
    }
    try {
      final res = await _channel.invokeMethod<Map<dynamic, dynamic>>("checkSecurityStatus");
      if (res != null) {
        _cachedStatus = SecurityStatus.fromMap(res);
        if (!_cachedStatus.isSecure) {
          debugPrint("[AppSecurityService] Security Alert detected");
        }
        return _cachedStatus;
      }
    } catch (_) {
      debugPrint("[AppSecurityService] Security verification error");
    }
    if (!kDebugMode) {
      _cachedStatus = const SecurityStatus(
        isSecure: false,
        isRooted: false,
        isEmulator: false,
        isDebugger: false,
        isTampered: true,
        isHooked: false,
        signatureSha256: "",
        violations: ['SECURITY_VERIFICATION_UNAVAILABLE'],
      );
    }
    return _cachedStatus;
  }
}
