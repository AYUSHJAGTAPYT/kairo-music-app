import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:legit_spotify_app/services/subscription_service.dart';
import 'dart:convert';
import 'package:crypto/crypto.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Voucher redemption validation and activation test', () async {
    SharedPreferences.setMockInitialValues({});

    final service = SubscriptionService.instance;
    await service.init();
    final prefs = await SharedPreferences.getInstance();
    final deviceId = await service.getDeviceId();
    expect(prefs.containsKey('kairo_device_id'), isTrue);

    // 1. Generate valid master key for 1 Year expiring 2027-12-31
    const secret = SubscriptionService.kMasterSecret;
    final hmac = Hmac(sha256, utf8.encode(secret));
    final masterPayload = 'MASTER|1Y|20271231';
    final sig = hmac.convert(utf8.encode(masterPayload)).toString().toUpperCase().substring(0, 8);
    final validMasterKey = 'SP-1Y-20271231-$sig';

    // 2. Test invalid key first
    final invalidResult = await service.redeemLicenseKey('SP-INVALID-KEY-1234');
    expect(invalidResult, isFalse, reason: 'Invalid key should fail redemption');

    // 3. Test valid master key redemption
    final redeemResult = await service.redeemLicenseKey(validMasterKey);
    expect(redeemResult, isTrue, reason: 'Valid master key must succeed');

    final currentSub = service.currentSubscription;
    expect(currentSub, isNotNull);
    expect(currentSub!.isActive, isTrue);
    expect(currentSub.planCode, equals('1Y'));
    expect(currentSub.daysRemaining, greaterThan(300));

    // 4. Test device-bound key
    final cleanDev = deviceId.replaceAll('-', '').toUpperCase();
    final devicePayload = '$cleanDev|6M|20270630';
    final devSig = hmac.convert(utf8.encode(devicePayload)).toString().toUpperCase().substring(0, 8);
    final validDevKey = 'SP-6M-20270630-$devSig';

    final devRedeemResult = await service.redeemLicenseKey(validDevKey);
    expect(devRedeemResult, isTrue, reason: 'Valid device key must succeed');
    expect(service.currentSubscription!.planCode, equals('6M'));
  });
}
