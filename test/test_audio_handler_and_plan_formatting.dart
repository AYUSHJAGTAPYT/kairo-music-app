import 'package:flutter_test/flutter_test.dart';
import 'package:legit_spotify_app/services/subscription_service.dart';
import 'package:legit_spotify_app/services/spotify_audio_handler.dart';
import 'package:audio_service/audio_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('UserSubscription Plan Display & Duration Tests', () {
    test('3M Plan with 90 days shows exact 3 Months title', () {
      final now = DateTime.now();
      final sub = UserSubscription(
        deviceId: 'TEST-DEV-1',
        state: SubscriptionState.active,
        expiryDate: now.add(const Duration(days: 90)),
        planCode: '3M',
      );

      expect(sub.isActive, isTrue);
      expect(sub.daysRemaining, 90);
      expect(sub.planDisplayTitle, 'Spotify Premium (3 Months)');
      expect(sub.formattedRemainingTime, '90 days remaining');
    });

    test('Stacked subscription > 365 days displays Multi-Year without contradiction', () {
      final now = DateTime.now();
      final sub = UserSubscription(
        deviceId: 'TEST-DEV-2',
        state: SubscriptionState.active,
        expiryDate: now.add(const Duration(days: 536)),
        planCode: '3M', // even if raw planCode was 3M from old stacking
      );

      expect(sub.isActive, isTrue);
      expect(sub.daysRemaining, 536);
      expect(sub.planDisplayTitle, contains('Premium Multi-Year'));
      expect(sub.formattedRemainingTime, contains('1 yr'));
      expect(sub.formattedRemainingTime, contains('536 days'));
    });

    test('1M, 2M, 6M, 1Y plans render clean titles', () {
      final now = DateTime.now();
      final sub1m = UserSubscription(
        deviceId: 'TEST-1M',
        state: SubscriptionState.active,
        expiryDate: now.add(const Duration(days: 28)),
        planCode: '1M',
      );
      expect(sub1m.planDisplayTitle, 'Spotify Premium (1 Month)');

      final sub6m = UserSubscription(
        deviceId: 'TEST-6M',
        state: SubscriptionState.active,
        expiryDate: now.add(const Duration(days: 175)),
        planCode: '6M',
      );
      expect(sub6m.planDisplayTitle, 'Spotify Premium (6 Months)');

      final sub1y = UserSubscription(
        deviceId: 'TEST-1Y',
        state: SubscriptionState.active,
        expiryDate: now.add(const Duration(days: 350)),
        planCode: '1Y',
      );
      expect(sub1y.planDisplayTitle, 'Spotify Premium (1 Year)');
    });
  });

  group('SpotifyAudioHandler Notification & Earbud Controls Tests', () {
    test('SpotifyAudioHandler initializes and provides 5 Spotify controls with compact action indices [1, 2, 3]', () async {
      final handler = SpotifyAudioHandler();
      expect(SpotifyAudioHandler.isInitialized, isTrue);

      final state = handler.playbackState.value;
      expect(state.androidCompactActionIndices, [1, 2, 3]);
      expect(state.controls.length, 5);
      expect(state.controls[0].customAction?.name, 'like');
      expect(state.controls[1], MediaControl.skipToPrevious);
      expect(state.controls[3], MediaControl.skipToNext);
      expect(state.controls[4].customAction?.name, 'devices');
    });

    test('SpotifyAudioHandler blocks skipToNext when subscription is expired', () async {
      final handler = SpotifyAudioHandler();
      bool nextCalled = false;
      handler.onSkipToNext = () => nextCalled = true;

      // Mock expired subscription
      SubscriptionService.instance.setMockSubscription(
        const UserSubscription(
          deviceId: 'TEST-EXP',
          state: SubscriptionState.expired,
        ),
      );

      await handler.skipToNext();
      expect(nextCalled, isFalse);
    });

    test('SpotifyAudioHandler dispatches skipToNext and skipToPrevious when subscription is active', () async {
      final handler = SpotifyAudioHandler();
      bool nextCalled = false;
      bool prevCalled = false;

      handler.onSkipToNext = () {
        nextCalled = true;
      };
      handler.onSkipToPrevious = () {
        prevCalled = true;
      };

      // Mock active subscription
      SubscriptionService.instance.setMockSubscription(
        UserSubscription(
          deviceId: 'TEST-ACT',
          state: SubscriptionState.active,
          expiryDate: DateTime.now().add(const Duration(days: 30)),
          planCode: '1M',
        ),
      );

      await handler.skipToNext();
      expect(nextCalled, isTrue);

      await handler.skipToPrevious();
      expect(prevCalled, isTrue);
    });
  });
}
