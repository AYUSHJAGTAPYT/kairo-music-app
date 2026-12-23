import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../main.dart';
import 'audio_player_service.dart';
import 'spotify_audio_handler.dart';
import '../widgets/subscription_paywall_modal.dart';

enum SubscriptionState {
  active,
  expired,
  revoked,
  none,
}

class RedemptionResult {
  final bool success;
  final String message;
  final int daysRemaining;
  final String planCode;

  const RedemptionResult({
    required this.success,
    required this.message,
    this.daysRemaining = 0,
    this.planCode = 'NONE',
  });
}

class UserSubscription {
  final String deviceId;
  final SubscriptionState state;
  final DateTime? expiryDate;
  final String planCode;
  final String licenseKey;
  final String userName;
  final String userPhone;
  final bool isClockTampered;

  const UserSubscription({
    required this.deviceId,
    required this.state,
    this.expiryDate,
    this.planCode = 'NONE',
    this.licenseKey = '',
    this.userName = 'Kairo User',
    this.userPhone = '',
    this.isClockTampered = false,
  });

  bool get isActive {
    if (state != SubscriptionState.active) return false;
    if (expiryDate == null) return false;
    if (isClockTampered || SubscriptionService.instance.isClockTampered) {
      return false;
    }
    final nowUtc = SubscriptionService.instance.trustedCurrentTimeUtc;
    return expiryDate!.toUtc().isAfter(nowUtc);
  }

  int get daysRemaining {
    if (expiryDate == null) return 0;
    final nowUtc = SubscriptionService.instance.trustedCurrentTimeUtc;
    final diff = expiryDate!.toUtc().difference(nowUtc);
    if (diff.isNegative) return 0;
    return (diff.inSeconds / 86400).ceil();
  }

  String get planDisplayTitle {
    if (!isActive) return 'Free';
    final days = daysRemaining;
    if (days > 365) {
      final years = (days / 365).toStringAsFixed(1);
      return 'Premium Multi-Year ($years Yrs)';
    }
    if (planCode == '1Y') return 'Kairo Premium (1 Year)';
    if (planCode == '6M') return 'Kairo Premium (6 Months)';
    if (planCode == '3M') return 'Kairo Premium (3 Months)';
    if (planCode == '2M') return 'Kairo Premium (2 Months)';
    if (planCode == '1M') return 'Kairo Premium (1 Month)';

    if (days > 300) return 'Kairo Premium (1 Year)';
    if (days > 150) return 'Kairo Premium (6 Months)';
    if (days > 75) return 'Kairo Premium (3 Months)';
    if (days > 45) return 'Kairo Premium (2 Months)';
    if (days > 0) return 'Kairo Premium (1 Month)';
    return 'Kairo Premium';
  }

  String get formattedRemainingTime {
    if (!isActive) return 'Expired';
    final days = daysRemaining;
    if (days > 365) {
      final years = days ~/ 365;
      final remainingMonths = (days % 365) ~/ 30;
      if (remainingMonths > 0) {
        return '$years yr $remainingMonths mo ($days days left)';
      }
      return '$years yr ($days days left)';
    }
    return '$days days left';
  }

  UserSubscription copyWith({
    String? deviceId,
    SubscriptionState? state,
    DateTime? expiryDate,
    String? planCode,
    String? licenseKey,
    String? userName,
    String? userPhone,
    bool? isClockTampered,
  }) {
    return UserSubscription(
      deviceId: deviceId ?? this.deviceId,
      state: state ?? this.state,
      expiryDate: expiryDate ?? this.expiryDate,
      planCode: planCode ?? this.planCode,
      licenseKey: licenseKey ?? this.licenseKey,
      userName: userName ?? this.userName,
      userPhone: userPhone ?? this.userPhone,
      isClockTampered: isClockTampered ?? this.isClockTampered,
    );
  }
}

class PlanPriceInfo {
  final int price1m;
  final int price2m;
  final int price3m;
  final int price6m;
  final int price1y;
  final String adminWhatsapp;
  final String adminUpiId;
  final String merchantName;
  final String announcement;

  const PlanPriceInfo({
    this.price1m = 49,
    this.price2m = 95,
    this.price3m = 129,
    this.price6m = 229,
    this.price1y = 399,
    this.adminWhatsapp = '918149143378',
    this.adminUpiId = '9960354636@ybl',
    this.merchantName = 'Kairo Music',
    this.announcement = 'Unlock Kairo Premium for full ad-free listening and high fidelity audio.',
  });
}

class SubscriptionService {
  static final SubscriptionService instance = SubscriptionService._internal();
  SubscriptionService._internal();

  static const String kMasterSecret = 'SPOTIFY_INDIA_MASTER_SECRET_2026_8149143378';
  static const String kSupabaseUrl = 'https://jqzrcymlpakwncrsnuxp.supabase.co';
  static const String kSupabaseAnonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImpxenJjeW1scGFrd25jcnNudXhwIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODQzMjI1OTIsImV4cCI6MjA5OTg5ODU5Mn0.v8hHYgbNtvJVHzuJcAJX3Xlebcpw9Vz3CvFBShxB-Ak';
  static const String kDefaultAdminWhatsApp = '918149143378';

  final http.Client _client = http.Client();
  final StreamController<UserSubscription> _subscriptionController =
      StreamController<UserSubscription>.broadcast();
  final StreamController<PlanPriceInfo> _pricingController =
      StreamController<PlanPriceInfo>.broadcast();

  UserSubscription? _cachedSubscription;
  PlanPriceInfo _pricing = const PlanPriceInfo();
  Timer? _realtimeSyncTimer;
  Timer? _wsReconnectTimer;
  Timer? _wsHeartbeatTimer;
  WebSocket? _realtimeWs;
  bool _isConnectingWs = false;
  bool _isSyncingProfile = false;
  bool _lastSyncOnline = true;
  int _wsReconnectAttempts = 0;
  Future<UserSubscription>? _inFlightRefresh;

  // Trusted Atomic Time & Anti-Clock Rollback State
  Duration _serverTimeOffset = Duration.zero;
  bool _hasServerTimeSynced = false;
  int _lastKnownEpoch = 0;
  bool _isClockTampered = false;

  Stream<UserSubscription> get subscriptionStream => _subscriptionController.stream;
  Stream<PlanPriceInfo> get pricingStream => _pricingController.stream;
  UserSubscription? get currentSubscription => _cachedSubscription;
  PlanPriceInfo get pricing => _pricing;
  bool get isClockTampered => _isClockTampered;
  bool get isOffline => !_lastSyncOnline;

  @visibleForTesting
  void setMockSubscription(UserSubscription? sub) => _cachedSubscription = sub;

  DateTime get trustedCurrentTime {
    final now = DateTime.now();
    if (_hasServerTimeSynced) {
      return now.add(_serverTimeOffset);
    }
    return now;
  }

  DateTime get trustedCurrentTimeUtc {
    final nowUtc = DateTime.now().toUtc();
    if (_hasServerTimeSynced) {
      return nowUtc.add(_serverTimeOffset);
    }
    return nowUtc;
  }

  Map<String, String> get _headers => {
        'apikey': kSupabaseAnonKey,
        'Authorization': 'Bearer $kSupabaseAnonKey',
        'Content-Type': 'application/json',
        'Prefer': 'return=representation,resolution=merge-duplicates',
      };

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    int diff = 0;
    for (int i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  /// Computes a tamper-evident HMAC-SHA256 signature seal for the local cache
  static String _computeStateSeal({
    required String deviceId,
    required String status,
    required String expiryIso,
    required String planCode,
    required int epochFloor,
  }) {
    final payload = '$deviceId|$status|$expiryIso|$planCode|$epochFloor|VAULT_GUARD_2026';
    final hmac = Hmac(sha256, utf8.encode('${kMasterSecret}_STATE_GUARD'));
    return hmac.convert(utf8.encode(payload)).toString().toUpperCase();
  }

  /// Extracts true server UTC time from standard HTTP date response header
  void _syncServerTimeFromHeaders(Map<String, String> headers) {
    final dateStr = headers['date'] ?? headers['Date'];
    if (dateStr != null && dateStr.isNotEmpty) {
      try {
        final serverTime = HttpDate.parse(dateStr).toUtc();
        _serverTimeOffset = serverTime.difference(DateTime.now().toUtc());
        _hasServerTimeSynced = true;
        _isClockTampered = false;
        _lastKnownEpoch = max(_lastKnownEpoch, serverTime.millisecondsSinceEpoch);
        if (_cachedSubscription != null && _cachedSubscription!.isClockTampered) {
          _cachedSubscription = _cachedSubscription!.copyWith(isClockTampered: false);
        }
      } catch (e) {
        debugPrint('Server date parse error: $e');
      }
    }
  }

  /// Retrieves the permanent device ID or generates a consistent unique hardware token
  Future<String> getDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    String? devId = prefs.getString('kairo_device_id') ?? prefs.getString('spotify_device_id');
    if (devId == null || devId.trim().isEmpty) {
      final rand = Random.secure();
      final part1 = rand.nextInt(0xFFFFFF).toRadixString(16).toUpperCase().padLeft(6, '0');
      final part2 = rand.nextInt(0xFFFFFF).toRadixString(16).toUpperCase().padLeft(6, '0');
      devId = 'SP-$part1-$part2';
      await prefs.setString('kairo_device_id', devId);
      await prefs.setString('spotify_device_id', devId);
    } else if (prefs.getString('kairo_device_id') == null) {
      await prefs.setString('kairo_device_id', devId);
    }
    return devId;
  }

  /// Initializes subscription state with cryptographic seal verification & clock tampering detection
  Future<UserSubscription> init() async {
    final prefs = await SharedPreferences.getInstance();
    final devId = await getDeviceId();
    final statusStr = prefs.getString('kairo_sub_status') ?? prefs.getString('spotify_sub_status') ?? 'NONE';
    final expiryIso = prefs.getString('kairo_sub_expiry') ?? prefs.getString('spotify_sub_expiry');
    final planCode = prefs.getString('kairo_sub_plan') ?? prefs.getString('spotify_sub_plan') ?? 'NONE';
    final licenseKey = prefs.getString('kairo_sub_key') ?? prefs.getString('spotify_sub_key') ?? '';
    var userName = prefs.getString('kairo_user_name') ?? prefs.getString('spotify_user_name') ?? 'Kairo User';
    if (userName.toLowerCase().contains('spotify')) {
      userName = userName.replaceAll(RegExp(r'Spotify', caseSensitive: false), 'Kairo');
      await prefs.setString('kairo_user_name', userName);
    }
    final userPhone = prefs.getString('kairo_user_phone') ?? prefs.getString('spotify_user_phone') ?? '';
    final storedSeal = prefs.getString('kairo_sub_seal') ?? prefs.getString('spotify_sub_seal') ?? '';
    final savedEpochFloor = prefs.getInt('kairo_last_known_epoch') ?? prefs.getInt('spotify_last_known_epoch') ?? 0;
    final sealEpoch = prefs.getInt('kairo_sub_seal_epoch') ?? savedEpochFloor;

    _lastKnownEpoch = savedEpochFloor;
    _isClockTampered = false;
    final currentEpoch = DateTime.now().toUtc().millisecondsSinceEpoch;

    // 1. Clock Rollback Detection: Compare against savedEpochFloor before advancing floor
    if (savedEpochFloor > 0 && currentEpoch < savedEpochFloor - 120000) {
      _isClockTampered = true;
      debugPrint('SECURITY SHIELD: Clock rollback detected! (System time rolled back in past)');
    } else {
      _lastKnownEpoch = max(savedEpochFloor, currentEpoch);
      await prefs.setInt('kairo_last_known_epoch', _lastKnownEpoch);
    }

    DateTime? expiryDate;
    if (expiryIso != null && expiryIso.isNotEmpty) {
      expiryDate = DateTime.tryParse(expiryIso)?.toUtc();
    }

    // 2. Cryptographic State Seal Verification against immutable sealEpoch signed at persist time
    bool isSealValid = false;
    if (statusStr == 'ACTIVE' && expiryIso != null && expiryIso.isNotEmpty && storedSeal.isNotEmpty) {
      final expectedSeal = _computeStateSeal(
        deviceId: devId,
        status: statusStr,
        expiryIso: expiryIso,
        planCode: planCode,
        epochFloor: sealEpoch,
      );
      isSealValid = _constantTimeEquals(storedSeal, expectedSeal);
    }

    SubscriptionState state = SubscriptionState.none;
    if (statusStr == 'ACTIVE') {
      if (isSealValid && !_isClockTampered && expiryDate != null && expiryDate.isAfter(trustedCurrentTimeUtc)) {
        state = SubscriptionState.active;
      } else {
        // Corrupted XML or tampered state -> force EXPIRED
        state = SubscriptionState.expired;
        if (!isSealValid) {
          debugPrint('SECURITY SHIELD: Local state seal invalid or forged! Resetting cache.');
        }
      }
    } else if (statusStr == 'REVOKED') {
      state = SubscriptionState.revoked;
    } else if (statusStr == 'EXPIRED') {
      state = SubscriptionState.expired;
    }

    _cachedSubscription = UserSubscription(
      deviceId: devId,
      state: state,
      expiryDate: expiryDate?.toLocal(),
      planCode: planCode,
      licenseKey: licenseKey,
      userName: userName,
      userPhone: userPhone,
      isClockTampered: _isClockTampered,
    );

    // 3. Fast synchronous live synchronization with Supabase on startup (offline keeps verified _cachedSubscription active)
    try {
      await refreshSubscriptionState().timeout(const Duration(seconds: 4));
    } catch (_) {}
    fetchPricingConfig();
    startRealtimeSync();

    return _cachedSubscription!;
  }

  /// Starts Supabase Realtime WebSocket listener & high-frequency polling watchdog
  void startRealtimeSync() {
    _realtimeSyncTimer?.cancel();
    _connectRealtimeWebSocket();

    // 12-second active watchdog (only syncs when needed and avoids overlapping requests)
    _realtimeSyncTimer = Timer.periodic(const Duration(seconds: 12), (_) async {
      await refreshSubscriptionState();
    });
  }

  void _scheduleWsReconnect() {
    _wsReconnectTimer?.cancel();
    _wsHeartbeatTimer?.cancel();
    _wsReconnectAttempts = min(_wsReconnectAttempts + 1, 5);
    final delaySecs = min(5 * (1 << (_wsReconnectAttempts - 1)), 60);
    _wsReconnectTimer = Timer(Duration(seconds: delaySecs), _connectRealtimeWebSocket);
  }

  void _connectRealtimeWebSocket() async {
    if (_isConnectingWs) return;
    _isConnectingWs = true;
    final devId = await getDeviceId();
    try {
      _wsHeartbeatTimer?.cancel();
      await _realtimeWs?.close();
      _realtimeWs = null;

      final wsUrl = Uri.parse(
        'wss://jqzrcymlpakwncrsnuxp.supabase.co/realtime/v1/websocket?apikey=$kSupabaseAnonKey&vsn=1.0.0',
      );
      _realtimeWs = await WebSocket.connect(wsUrl.toString()).timeout(const Duration(seconds: 5));
      _wsReconnectAttempts = 0;
      debugPrint("SubscriptionService: Connected to Supabase Realtime WebSocket");

      // Join subscribers topic for this device
      final joinMsg = jsonEncode({
        "topic": "realtime:public:subscribers:device_id=eq.$devId",
        "event": "phx_join",
        "payload": {
          "config": {
            "postgres_changes": [
              {
                "event": "*",
                "schema": "public",
                "table": "subscribers",
                "filter": "device_id=eq.$devId",
              }
            ]
          }
        },
        "ref": "sub_join",
      });
      _realtimeWs!.add(joinMsg);

      // Join app_config topic for live remote broadcasts
      final configJoinMsg = jsonEncode({
        "topic": "realtime:public:app_config",
        "event": "phx_join",
        "payload": {
          "config": {
            "postgres_changes": [
              {"event": "*", "schema": "public", "table": "app_config"}
            ]
          }
        },
        "ref": "config_join",
      });
      _realtimeWs!.add(configJoinMsg);

      // Keep Phoenix Realtime connection alive cleanly
      _wsHeartbeatTimer = Timer.periodic(const Duration(seconds: 25), (_) {
        try {
          _realtimeWs?.add(jsonEncode({
            "topic": "phoenix",
            "event": "heartbeat",
            "payload": {},
            "ref": "hb_${DateTime.now().millisecondsSinceEpoch}",
          }));
        } catch (_) {}
      });

      _realtimeWs!.listen((data) {
        try {
          final msg = jsonDecode(data as String) as Map<String, dynamic>;
          final payload = msg['payload'] as Map<String, dynamic>?;
          if (payload != null && payload['data'] != null) {
            final table = payload['data']['table'];
            if (table == 'subscribers') {
              refreshSubscriptionState();
            } else if (table == 'app_config') {
              fetchPricingConfig();
            }
          }
        } catch (_) {}
      }, onDone: () {
        _scheduleWsReconnect();
      }, onError: (_) {
        _scheduleWsReconnect();
      });
    } catch (_) {
      _scheduleWsReconnect();
    } finally {
      _isConnectingWs = false;
    }
  }

  void _enforceImmediateCutoff(UserSubscription sub) async {
    debugPrint("ENFORCING IMMEDIATE CUTOFF: User subscription revoked/expired!");
    try {
      await AudioPlayerService().stop();
    } catch (_) {}

    try {
      if (SpotifyAudioHandler.isInitialized) {
        await SpotifyAudioHandler.instance.stop();
      }
    } catch (_) {}

    _subscriptionController.add(sub);

    final ctx = MyApp.navigatorKey.currentContext;
    if (ctx != null && ctx.mounted) {
      SubscriptionPaywallModal.show(ctx);
    }
  }

  /// Fetches live subscriber status from Supabase and synchronizes server time
  Future<UserSubscription> refreshSubscriptionState() {
    if (_inFlightRefresh != null) return _inFlightRefresh!;
    final future = _doRefreshSubscriptionState();
    _inFlightRefresh = future;
    future.whenComplete(() {
      if (identical(_inFlightRefresh, future)) {
        _inFlightRefresh = null;
      }
    });
    return future;
  }

  Future<UserSubscription> _doRefreshSubscriptionState() async {
    final devId = await getDeviceId();
    try {
      final url = Uri.parse(
        '$kSupabaseUrl/rest/v1/subscribers?device_id=eq.${Uri.encodeQueryComponent(devId)}&limit=1',
      );
      final resp = await _client.get(url, headers: _headers).timeout(const Duration(seconds: 6));

      // Synchronize atomic server clock from response headers
      _syncServerTimeFromHeaders(resp.headers);
      _lastSyncOnline = true;

      if (resp.statusCode == 200) {
        final list = jsonDecode(resp.body) as List<dynamic>;
        final prefs = await SharedPreferences.getInstance();
        final pendingKey = prefs.getString('kairo_pending_offline_voucher') ?? '';

        // If user activated a valid voucher offline earlier, sync it with Supabase before letting
        // server EXPIRED or empty rows overwrite the offline entitlement.
        if (pendingKey.isNotEmpty) {
          final synced = await _syncPendingOfflineVoucher(prefs, pendingKey, devId);
          if (synced != null) {
            return synced;
          }
        }

        if (list.isNotEmpty) {
          final data = list.first as Map<String, dynamic>;
          final statusRaw = (data['status'] as String? ?? 'EXPIRED').toUpperCase();
          final expiryIso = data['expiry_date'] as String?;
          final planCode = data['plan_code'] as String? ?? '1M';
          final key = data['license_key'] as String? ?? '';
          final remoteName = (data['user_name'] as String? ?? '').trim();
          final remotePhone = (data['user_phone'] as String? ?? '').trim();

          final localName = (prefs.getString('kairo_user_name') ?? prefs.getString('spotify_user_name') ?? '').trim();
          final localPhone = (prefs.getString('kairo_user_phone') ?? prefs.getString('spotify_user_phone') ?? '').trim();

          final isGenericRemote = remoteName.isEmpty ||
              remoteName.toLowerCase() == 'kairo member' ||
              remoteName.toLowerCase() == 'kairo user' ||
              remoteName.toLowerCase().contains('spotify');

          final hasCustomLocal = localName.isNotEmpty &&
              localName.toLowerCase() != 'kairo member' &&
              localName.toLowerCase() != 'kairo user' &&
              !localName.toLowerCase().contains('spotify');

          final effectiveName = hasCustomLocal
              ? localName
              : (remoteName.isNotEmpty ? remoteName : (localName.isNotEmpty ? localName : 'Kairo User'));
          final effectivePhone = localPhone.isNotEmpty ? localPhone : remotePhone;

          // If local has genuine user registration details but Supabase was generic or empty, sync them once cleanly
          if (!_isSyncingProfile && hasCustomLocal && (isGenericRemote || (remotePhone.isEmpty && localPhone.isNotEmpty))) {
            unawaited(updateSubscriberProfile(name: localName, phone: effectivePhone));
          }

          DateTime? expiryDate;
          if (expiryIso != null && expiryIso.isNotEmpty) {
            expiryDate = DateTime.tryParse(expiryIso)?.toUtc();
          }

          SubscriptionState state = SubscriptionState.expired;
          if (statusRaw == 'ACTIVE') {
            if (expiryDate != null && expiryDate.isAfter(trustedCurrentTimeUtc)) {
              state = SubscriptionState.active;
            } else {
              state = SubscriptionState.expired;
            }
          } else if (statusRaw == 'REVOKED') {
            state = SubscriptionState.revoked;
          }

          final wasActive = _cachedSubscription?.isActive == true;
          final wasRevoked = _cachedSubscription?.state == SubscriptionState.revoked;

          final updated = UserSubscription(
            deviceId: devId,
            state: state,
            expiryDate: expiryDate?.toLocal(),
            planCode: planCode,
            licenseKey: key,
            userName: effectiveName,
            userPhone: effectivePhone,
            isClockTampered: _isClockTampered,
          );

          await _persistSubscription(updated);
          _cachedSubscription = updated;
          _subscriptionController.add(updated);

          // If previously active but now revoked or expired, cut playback immediately!
          if (wasActive && !updated.isActive) {
            _enforceImmediateCutoff(updated);
          } else if (wasRevoked && updated.isActive) {
            debugPrint('UNREVOKE RESTORATION: Admin unrevoked device -> Premium restored!');
            final ctx = MyApp.navigatorKey.currentContext;
            if (ctx != null && ctx.mounted) {
              ScaffoldMessenger.of(ctx).showSnackBar(
                const SnackBar(
                  content: Text('🎉 Your Kairo Premium access has been restored!'),
                  backgroundColor: Color(0xFF1DB954),
                  duration: Duration(seconds: 4),
                ),
              );
            }
          }

          return updated;
        } else {
          // Device not registered yet; register with EXPIRED status unless active offline key exists
          await _registerNewDevice(devId);
        }
      }
    } catch (e) {
      _lastSyncOnline = false;
      debugPrint('Subscription network sync error: $e');
    }

    return _cachedSubscription ??
        UserSubscription(
          deviceId: devId,
          state: SubscriptionState.expired,
        );
  }

  Future<UserSubscription?> _syncPendingOfflineVoucher(
    SharedPreferences prefs,
    String cleanKey,
    String devId,
  ) async {
    try {
      final rpcUrl = Uri.parse('$kSupabaseUrl/rest/v1/rpc/redeem_voucher');
      final resp = await _client
          .post(
            rpcUrl,
            headers: _headers,
            body: jsonEncode({
              'p_key': cleanKey,
              'p_device_id': devId,
              'p_user_name': _cachedSubscription?.userName ?? 'Kairo Member',
              'p_user_phone': _cachedSubscription?.userPhone ?? '',
              'p_device_model': 'Android Phone',
            }),
          )
          .timeout(const Duration(seconds: 6));

      if (resp.statusCode == 200) {
        await prefs.remove('kairo_pending_offline_voucher');
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        if (data['success'] == true) {
          final expiryIso = data['expiry_date'] as String?;
          final expiryDate = expiryIso != null ? DateTime.tryParse(expiryIso)?.toUtc() : null;
          if (expiryDate != null) {
            final updated = UserSubscription(
              deviceId: devId,
              state: SubscriptionState.active,
              expiryDate: expiryDate.toLocal(),
              planCode: data['plan_code'] as String? ?? (_cachedSubscription?.planCode ?? '1M'),
              licenseKey: cleanKey,
              userName: _cachedSubscription?.userName ?? 'Kairo Member',
              userPhone: _cachedSubscription?.userPhone ?? '',
              isClockTampered: false,
            );
            await _persistSubscription(updated);
            _cachedSubscription = updated;
            _subscriptionController.add(updated);
            return updated;
          }
        }
      }
    } catch (_) {}
    return null;
  }

  /// Registers a newly installed device on Supabase with EXPIRED status unless an active verified license exists locally
  Future<void> _registerNewDevice(String devId) async {
    try {
      final hasLocalActive = _cachedSubscription?.isActive == true && (_cachedSubscription?.licenseKey ?? '').isNotEmpty;
      if (hasLocalActive) {
        return;
      }
      final prefs = await SharedPreferences.getInstance();
      final localName = (prefs.getString('kairo_user_name') ?? prefs.getString('spotify_user_name') ?? '').trim();
      final localPhone = (prefs.getString('kairo_user_phone') ?? prefs.getString('spotify_user_phone') ?? '').trim();
      final userName = (localName.isNotEmpty &&
              localName.toLowerCase() != 'kairo member' &&
              localName.toLowerCase() != 'kairo user' &&
              !localName.toLowerCase().contains('spotify'))
          ? localName
          : 'Kairo Member';

      final url = Uri.parse('$kSupabaseUrl/rest/v1/subscribers');
      final payload = {
        'device_id': devId,
        'user_name': userName,
        'user_phone': localPhone,
        'device_model': 'Android Phone',
        'plan_code': 'NONE',
        'months': 0,
        'amount_inr': 0,
        'status': 'EXPIRED',
        'trial_used': false,
        'expiry_date': DateTime.now().toUtc().toIso8601String(),
        'license_key': '',
        'requested_plan': '1M',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
        'last_seen_at': DateTime.now().toUtc().toIso8601String(),
        'total_plays': 0,
      };

      await _client
          .post(url, headers: _headers, body: jsonEncode(payload))
          .timeout(const Duration(seconds: 5));
    } catch (e) {
      debugPrint('Error auto-registering device: $e');
    }
  }

  /// Fetches live pricing and Admin WhatsApp contact from Supabase `app_config`
  Future<PlanPriceInfo> fetchPricingConfig() async {
    try {
      final url = Uri.parse('$kSupabaseUrl/rest/v1/app_config?id=eq.1&limit=1');
      final resp = await _client.get(url, headers: _headers).timeout(const Duration(seconds: 5));

      _syncServerTimeFromHeaders(resp.headers);

      if (resp.statusCode == 200) {
        final list = jsonDecode(resp.body) as List<dynamic>;
        if (list.isNotEmpty) {
          final data = list.first as Map<String, dynamic>;
          _pricing = PlanPriceInfo(
            price1m: (data['price_1m'] as num?)?.toInt() ?? 49,
            price2m: (data['price_2m'] as num?)?.toInt() ?? 95,
            price3m: (data['price_3m'] as num?)?.toInt() ?? 129,
            price6m: (data['price_6m'] as num?)?.toInt() ?? 229,
            price1y: (data['price_1y'] as num?)?.toInt() ?? 399,
            adminWhatsapp: data['admin_whatsapp'] as String? ?? '918149143378',
            adminUpiId: data['admin_upi_id'] as String? ?? '9960354636@ybl',
            merchantName: data['merchant_name'] as String? ?? 'Kairo Music',
            announcement: data['announcement'] as String? ??
                'Unlock Kairo Premium for full ad-free listening and high fidelity audio.',
          );
          _pricingController.add(_pricing);
        }
      }
    } catch (e) {
      debugPrint('Error fetching app config: $e');
    }
    return _pricing;
  }

  /// Verifies and redeems a license key atomically via Supabase Postgres RPC with anti-abuse throttling
  Future<RedemptionResult> redeemVoucherCode(String rawKey) async {
    final cleanKey = rawKey.trim().toUpperCase();
    if (cleanKey.isEmpty) {
      return const RedemptionResult(
        success: false,
        message: 'Please enter a valid voucher key.',
      );
    }

    final devId = await getDeviceId();
    final prefs = await SharedPreferences.getInstance();

    // 0. Anti-Brute-Force & Abuse Throttling Gate (unified kairo_* keys)
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    final lockoutUntil = prefs.getInt('kairo_voucher_lockout_until') ??
        prefs.getInt('spotify_voucher_lockout_until') ??
        0;
    if (nowMs < lockoutUntil) {
      final remainingMins = ((lockoutUntil - nowMs) / 60000).ceil();
      return RedemptionResult(
        success: false,
        message: 'Security lockout: Too many failed voucher attempts. Try again in $remainingMins minutes.',
      );
    }

    // 1. Primary: Server-Side Truth via Atomic Supabase RPC
    bool serverReached = false;
    try {
      final rpcUrl = Uri.parse('$kSupabaseUrl/rest/v1/rpc/redeem_voucher');
      final resp = await _client
          .post(
            rpcUrl,
            headers: _headers,
            body: jsonEncode({
              'p_key': cleanKey,
              'p_device_id': devId,
              'p_user_name': _cachedSubscription?.userName ?? 'Kairo Member',
              'p_user_phone': _cachedSubscription?.userPhone ?? '',
              'p_device_model': 'Android Phone',
            }),
          )
          .timeout(const Duration(seconds: 6));

      _syncServerTimeFromHeaders(resp.headers);

      if (resp.statusCode == 200) {
        serverReached = true;
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        if (data['success'] == true) {
          final planCode = data['plan_code'] as String? ?? '1M';
          final expiryIso = data['expiry_date'] as String? ?? '';
          final parsedExpiry = DateTime.tryParse(expiryIso)?.toUtc();
          if (parsedExpiry == null) {
            return const RedemptionResult(
              success: false,
              message: 'Unexpected server response format. Please retry.',
            );
          }
          final daysRemaining = (data['days_remaining'] as num?)?.toInt() ?? 30;

          final updated = UserSubscription(
            deviceId: devId,
            state: SubscriptionState.active,
            expiryDate: parsedExpiry.toLocal(),
            planCode: planCode,
            licenseKey: cleanKey,
            userName: _cachedSubscription?.userName ?? 'Kairo Member',
            userPhone: _cachedSubscription?.userPhone ?? '',
            isClockTampered: false,
          );

          await _persistSubscription(updated);
          _cachedSubscription = updated;
          _subscriptionController.add(updated);

          // Reset failed attempts on success
          await prefs.remove('kairo_failed_voucher_attempts');
          await prefs.remove('spotify_failed_voucher_attempts');
          await prefs.remove('kairo_voucher_lockout_until');
          await prefs.remove('spotify_voucher_lockout_until');
          await prefs.remove('kairo_pending_offline_voucher');

          // Record key locally to prevent replay (merge legacy + current)
          final redeemedHistory = <String>{
            ...?prefs.getStringList('kairo_redeemed_keys'),
            ...?prefs.getStringList('spotify_redeemed_keys'),
            cleanKey,
          }.toList();
          await prefs.setStringList('kairo_redeemed_keys', redeemedHistory);

          return RedemptionResult(
            success: true,
            message: data['message'] as String? ?? 'Premium activated for $daysRemaining days.',
            daysRemaining: daysRemaining,
            planCode: planCode,
          );
        } else {
          await _recordFailedAttempt(prefs, nowMs);
          return RedemptionResult(
            success: false,
            message: data['error'] as String? ?? 'Voucher redemption rejected by server.',
          );
        }
      }
    } catch (e) {
      debugPrint('Supabase RPC redemption network error: $e');
    }

    if (serverReached) {
      return const RedemptionResult(
        success: false,
        message: 'Voucher rejected by server.',
      );
    }

    // 2. Offline Anti-Replay Gate (check unified union of legacy + current keys)
    final redeemedHistory = <String>{
      ...?prefs.getStringList('kairo_redeemed_keys'),
      ...?prefs.getStringList('spotify_redeemed_keys'),
    }.toList();
    if (redeemedHistory.contains(cleanKey)) {
      return const RedemptionResult(
        success: false,
        message: 'This voucher has already been redeemed on this device.',
      );
    }

    // 3. Offline HMAC Cryptographic Verification (with strict format, plan allowlist, expiry check)
    final isValidOffline = _verifyKeySignature(cleanKey, devId);
    if (!isValidOffline) {
      await _recordFailedAttempt(prefs, nowMs);
      return const RedemptionResult(
        success: false,
        message: 'Invalid or expired voucher key.',
      );
    }

    // Determine strict duration from plan code without downgrading existing longer plan
    int months = 1;
    String planCode = '1M';
    if (cleanKey.contains('-1Y-') || cleanKey.contains('-12M-')) {
      months = 12;
      planCode = '1Y';
    } else if (cleanKey.contains('-6M-')) {
      months = 6;
      planCode = '6M';
    } else if (cleanKey.contains('-3M-')) {
      months = 3;
      planCode = '3M';
    } else if (cleanKey.contains('-2M-')) {
      months = 2;
      planCode = '2M';
    }

    DateTime baseDate = trustedCurrentTimeUtc;
    if (_cachedSubscription != null &&
        _cachedSubscription!.isActive &&
        _cachedSubscription!.expiryDate != null) {
      baseDate = _cachedSubscription!.expiryDate!.toUtc();
    }
    final expiryDate = baseDate.add(Duration(days: months * 30));
    final daysRemaining = expiryDate.difference(trustedCurrentTimeUtc).inDays;

    final updated = UserSubscription(
      deviceId: devId,
      state: SubscriptionState.active,
      expiryDate: expiryDate.toLocal(),
      planCode: planCode,
      licenseKey: cleanKey,
      userName: _cachedSubscription?.userName ?? 'Kairo Member',
      userPhone: _cachedSubscription?.userPhone ?? '',
      isClockTampered: _isClockTampered,
    );

    await _persistSubscription(updated);
    await prefs.setString('kairo_pending_offline_voucher', cleanKey);
    _cachedSubscription = updated;
    _subscriptionController.add(updated);

    await prefs.remove('kairo_failed_voucher_attempts');
    await prefs.remove('spotify_failed_voucher_attempts');
    await prefs.remove('kairo_voucher_lockout_until');
    await prefs.remove('spotify_voucher_lockout_until');

    redeemedHistory.add(cleanKey);
    await prefs.setStringList('kairo_redeemed_keys', redeemedHistory);

    return RedemptionResult(
      success: true,
      message: 'Kairo Premium activated for $daysRemaining days (Offline verified).',
      daysRemaining: daysRemaining,
      planCode: planCode,
    );
  }

  /// Increments failed voucher count and activates 30-min lockout after 5 failures
  Future<void> _recordFailedAttempt(SharedPreferences prefs, int nowMs) async {
    final failed = (prefs.getInt('kairo_failed_voucher_attempts') ??
            prefs.getInt('spotify_failed_voucher_attempts') ??
            0) +
        1;
    if (failed >= 5) {
      await prefs.setInt('kairo_voucher_lockout_until', nowMs + 1800000); // 30 minutes
      await prefs.setInt('kairo_failed_voucher_attempts', 0);
    } else {
      await prefs.setInt('kairo_failed_voucher_attempts', failed);
    }
  }

  /// Backward-compatible adapter
  Future<bool> redeemLicenseKey(String rawKey) async {
    final res = await redeemVoucherCode(rawKey);
    return res.success;
  }

  /// Verifies HMAC-SHA256 signature offline for device-bound or master keys
  bool _verifyKeySignature(String key, String deviceId) {
    // Strict Format: SP-<planCode>-<yyyymmdd>-<sig8> (4 segments exact, prevents trailing replay)
    final parts = key.split('-');
    if (parts.length != 4) return false;
    if (parts[0] != 'SP') return false;

    final planCode = parts[1];
    const allowedPlans = {'1M', '2M', '3M', '6M', '1Y', '12M'};
    if (!allowedPlans.contains(planCode)) return false;

    final dateStr = parts[2];
    if (!RegExp(r'^\d{8}$').hasMatch(dateStr)) return false;
    final year = int.tryParse(dateStr.substring(0, 4));
    final month = int.tryParse(dateStr.substring(4, 6));
    final day = int.tryParse(dateStr.substring(6, 8));
    if (year == null || month == null || day == null || month < 1 || month > 12 || day < 1 || day > 31) {
      return false;
    }
    final keyValidUntil = DateTime.utc(year, month, day, 23, 59, 59);
    if (trustedCurrentTimeUtc.isAfter(keyValidUntil)) {
      return false;
    }

    final expectedSig = parts[3];
    if (expectedSig.length != 8) return false;

    final cleanDev = deviceId.replaceAll('-', '').toUpperCase();
    final devicePayload = '$cleanDev|$planCode|$dateStr';
    final hmac = Hmac(sha256, utf8.encode(kMasterSecret));
    final deviceDigest = hmac.convert(utf8.encode(devicePayload));
    final deviceSig8 = deviceDigest.toString().toUpperCase().substring(0, 8);

    if (_constantTimeEquals(deviceSig8, expectedSig)) return true;

    final masterPayload = 'MASTER|$planCode|$dateStr';
    final masterDigest = hmac.convert(utf8.encode(masterPayload));
    final masterSig8 = masterDigest.toString().toUpperCase().substring(0, 8);

    return _constantTimeEquals(masterSig8, expectedSig);
  }

  /// Sends fire-and-forget playback telemetry to Supabase so Admin app radar sees real-time listening
  Future<void> sendPlaybackTelemetry({
    required String trackTitle,
    required String artist,
  }) async {
    try {
      final devId = await getDeviceId();
      final url = Uri.parse(
        '$kSupabaseUrl/rest/v1/subscribers?device_id=eq.${Uri.encodeQueryComponent(devId)}',
      );
      final payload = {
        'last_played_track': trackTitle,
        'last_played_artist': artist,
        'last_seen_at': DateTime.now().toUtc().toIso8601String(),
      };

      await _client
          .patch(url, headers: _headers, body: jsonEncode(payload))
          .timeout(const Duration(seconds: 4));
    } catch (_) {
      // Telemetry errors are non-blocking
    }
  }

  /// Updates the user's registered name and phone in Supabase `subscribers` table and local state
  Future<void> updateSubscriberProfile({
    required String name,
    required String phone,
  }) async {
    if (_isSyncingProfile) return;
    _isSyncingProfile = true;
    try {
      final cleanName = name.replaceAll(RegExp(r'Spotify', caseSensitive: false), 'Kairo').trim();
      final cleanPhone = phone.trim();
      if (cleanName.isEmpty && cleanPhone.isEmpty) return;

      final devId = await getDeviceId();
      final prefs = await SharedPreferences.getInstance();

      if (cleanName.isNotEmpty) {
        await prefs.setString('kairo_user_name', cleanName);
        await prefs.setString('spotify_user_name', cleanName);
      }
      if (cleanPhone.isNotEmpty) {
        await prefs.setString('kairo_user_phone', cleanPhone);
        await prefs.setString('spotify_user_phone', cleanPhone);
      }

      if (_cachedSubscription != null) {
        _cachedSubscription = _cachedSubscription!.copyWith(
          userName: cleanName.isNotEmpty ? cleanName : _cachedSubscription!.userName,
          userPhone: cleanPhone.isNotEmpty ? cleanPhone : _cachedSubscription!.userPhone,
        );
        _subscriptionController.add(_cachedSubscription!);
      }

      try {
        final url = Uri.parse(
          '$kSupabaseUrl/rest/v1/subscribers?device_id=eq.${Uri.encodeQueryComponent(devId)}',
        );
        final payload = <String, dynamic>{
          'updated_at': DateTime.now().toUtc().toIso8601String(),
          'last_seen_at': DateTime.now().toUtc().toIso8601String(),
        };
        if (cleanName.isNotEmpty &&
            cleanName.toLowerCase() != 'kairo member' &&
            cleanName.toLowerCase() != 'kairo user') {
          payload['user_name'] = cleanName;
        }
        if (cleanPhone.isNotEmpty) {
          payload['user_phone'] = cleanPhone;
        }

        await _client
            .patch(url, headers: _headers, body: jsonEncode(payload))
            .timeout(const Duration(seconds: 5));
      } catch (e) {
        debugPrint('SubscriptionService: Profile sync error: $e');
      }
    } finally {
      _isSyncingProfile = false;
    }
  }

  /// Persists subscription state with tamper-evident HMAC seal, UTC timestamps & immutable seal epoch
  Future<void> _persistSubscription(UserSubscription sub) async {
    final prefs = await SharedPreferences.getInstance();
    final statusStr = sub.state == SubscriptionState.active
        ? 'ACTIVE'
        : sub.state == SubscriptionState.revoked
            ? 'REVOKED'
            : 'EXPIRED';
    final expiryIso = sub.expiryDate?.toUtc().toIso8601String() ?? '';
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    _lastKnownEpoch = max(_lastKnownEpoch, nowMs);
    final sealEpoch = _lastKnownEpoch;

    final seal = _computeStateSeal(
      deviceId: sub.deviceId,
      status: statusStr,
      expiryIso: expiryIso,
      planCode: sub.planCode,
      epochFloor: sealEpoch,
    );

    await prefs.setString('kairo_sub_status', statusStr);
    if (sub.expiryDate != null) {
      await prefs.setString('kairo_sub_expiry', expiryIso);
    } else {
      await prefs.remove('kairo_sub_expiry');
    }
    await prefs.setString('kairo_sub_plan', sub.planCode);
    await prefs.setString('kairo_sub_key', sub.licenseKey);
    await prefs.setInt('kairo_last_known_epoch', _lastKnownEpoch);
    await prefs.setInt('kairo_sub_seal_epoch', sealEpoch);
    await prefs.setString('kairo_sub_seal', seal);

    // Clear stale legacy keys so XML tampering of old keys cannot shadow kairo_*
    await prefs.remove('spotify_sub_status');
    await prefs.remove('spotify_sub_expiry');
    await prefs.remove('spotify_sub_plan');
    await prefs.remove('spotify_sub_key');
    await prefs.remove('spotify_sub_seal');
  }
}
