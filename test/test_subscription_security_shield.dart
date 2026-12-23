import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:legit_spotify_app/services/subscription_service.dart';
import 'package:crypto/crypto.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Subscription Security Shield & Anti-Tamper Tests', () {
    test('1. Direct SharedPreferences XML tampering without seal is rejected', () async {
      // Attacker manually edits XML to make subscription ACTIVE for 10 years without seal
      SharedPreferences.setMockInitialValues({
        'spotify_sub_status': 'ACTIVE',
        'spotify_sub_expiry': '2099-12-31T23:59:59.000Z',
        'spotify_sub_plan': '1Y',
        'spotify_sub_seal': 'FORGED_INVALID_SEAL',
      });

      final service = SubscriptionService.instance;
      final sub = await service.init();

      expect(sub.state, equals(SubscriptionState.expired),
          reason: 'Tampered XML with forged seal must be rejected as EXPIRED');
      expect(sub.isActive, isFalse, reason: 'Tampered subscription must NOT be active');
    });

    test('2. Modifying plan code breaks cryptographic seal', () async {
      SharedPreferences.setMockInitialValues({});
      final service = SubscriptionService.instance;
      await service.init();

      // Legitimately redeem a 1M voucher
      const secret = SubscriptionService.kMasterSecret;
      final hmac = Hmac(sha256, utf8.encode(secret));
      final masterPayload = 'MASTER|1M|20271231';
      final sig = hmac.convert(utf8.encode(masterPayload)).toString().toUpperCase().substring(0, 8);
      final key = 'SP-1M-20271231-$sig';

      final res = await service.redeemLicenseKey(key);
      expect(res, isTrue);
      expect(service.currentSubscription!.isActive, isTrue);

      // Attacker tries to alter plan code in local storage from 1M to 1Y
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('kairo_sub_plan', '1Y');

      // Next app boot
      final reloadedSub = await service.init();
      expect(reloadedSub.state, equals(SubscriptionState.expired),
          reason: 'Altering plan code invalidates HMAC seal and revokes active state');
    });

    test('3. System Clock Rollback detection blocks active subscription', () async {
      final futureEpoch = DateTime.now().add(const Duration(days: 30)).millisecondsSinceEpoch;
      // Pretend last known epoch was in the future, then user rolled system clock back
      SharedPreferences.setMockInitialValues({
        'kairo_last_known_epoch': futureEpoch,
        'kairo_sub_status': 'ACTIVE',
        'kairo_sub_expiry': DateTime.now().toUtc().add(const Duration(days: 10)).toIso8601String(),
        'kairo_sub_plan': '1M',
      });

      final service = SubscriptionService.instance;
      final sub = await service.init();

      expect(sub.isClockTampered, isTrue, reason: 'Clock rollback must be detected');
      expect(sub.isActive, isFalse, reason: 'Playback must be blocked when clock is rolled back');
    });

    test('4. Anti-Brute-Force Voucher Rate Limiting locks out after 5 failures', () async {
      SharedPreferences.setMockInitialValues({});
      final service = SubscriptionService.instance;
      await service.init();

      // Enter 5 invalid vouchers
      for (int i = 0; i < 5; i++) {
        final res = await service.redeemVoucherCode('SP-FAKE-VOUCHER-$i');
        expect(res.success, isFalse);
      }

      // 6th attempt must trigger security lockout
      final lockedRes = await service.redeemVoucherCode('SP-ANOTHER-TRY');
      expect(lockedRes.success, isFalse);
      expect(lockedRes.message, contains('Security lockout'));
    });

    test('5. Offline restart keeps active sealed membership active when monotonic clock advances', () async {
      SharedPreferences.setMockInitialValues({});
      final service = SubscriptionService.instance;
      await service.init();

      // Activate valid 3M key locally
      const secret = SubscriptionService.kMasterSecret;
      final hmac = Hmac(sha256, utf8.encode(secret));
      final payload = 'MASTER|3M|20271231';
      final sig = hmac.convert(utf8.encode(payload)).toString().toUpperCase().substring(0, 8);
      final key = 'SP-3M-20271231-$sig';

      final redeemed = await service.redeemVoucherCode(key);
      expect(redeemed.success, isTrue);
      expect(service.currentSubscription?.isActive, isTrue);

      // Simulate later cold restart offline where monotonic lastKnownEpoch advances cleanly
      final prefs = await SharedPreferences.getInstance();
      final originalSealEpoch = prefs.getInt('kairo_sub_seal_epoch');
      expect(originalSealEpoch, isNotNull);
      await prefs.setInt('kairo_last_known_epoch', DateTime.now().millisecondsSinceEpoch - 5000);

      final reloadedSub = await service.init();
      expect(reloadedSub.isClockTampered, isFalse);
      expect(reloadedSub.state, equals(SubscriptionState.active),
          reason: 'Offline cold start must preserve active sealed membership despite clock progress');
      expect(reloadedSub.isActive, isTrue);
    });
  });
}
