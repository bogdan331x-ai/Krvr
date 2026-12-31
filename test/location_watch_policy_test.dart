import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_ski/services/location_watch_policy.dart';
import 'package:latlong2/latlong.dart';

void main() {
  test('idle publication changes to live and returns to idle on expiry', () {
    final policy = LocationWatchPolicy();
    final start = DateTime.utc(2026, 1, 1);
    expect(policy.isDueAt(start), isTrue);
    policy.lastPublishedAt = start;
    expect(policy.isDueAt(start.add(const Duration(minutes: 9))), isFalse);
    expect(policy.isDueAt(start.add(const Duration(minutes: 10))), isTrue);

    final bump = start.add(const Duration(minutes: 1));
    policy.updateWatches({
      'viewer': bump.add(LocationWatchPolicy.watchDuration),
    });
    expect(policy.isWatchedAt(bump), isTrue);
    expect(policy.isDueAt(bump), isTrue);
    policy.lastPublishedAt = bump;
    expect(policy.isDueAt(bump.add(const Duration(seconds: 14))), isFalse);
    expect(policy.isDueAt(bump.add(const Duration(seconds: 15))), isTrue);
    final expiry = bump.add(LocationWatchPolicy.watchDuration);
    policy.lastPublishedAt = expiry.subtract(const Duration(seconds: 15));
    expect(policy.isWatchedAt(expiry), isFalse);
    expect(policy.isDueAt(expiry), isFalse);
    expect(policy.isDueAt(expiry.add(const Duration(minutes: 10))), isTrue);
  });

  test('an unchanged position is only republished to keep it fresh', () {
    final policy = LocationWatchPolicy();
    final now = DateTime.utc(2026, 1, 1);
    const here = LatLng(46, 10);
    expect(policy.isWorthPublishing(here, now), isTrue);
    policy
      ..lastPublishedAt = now
      ..lastPublishedPoint = here;
    final soon = now.add(const Duration(seconds: 15));
    expect(policy.isWorthPublishing(here, soon), isFalse);
    expect(policy.isWorthPublishing(const LatLng(46.001, 10), soon), isTrue);
    expect(
      policy.isWorthPublishing(
        here,
        now.add(LocationWatchPolicy.keepAliveInterval),
      ),
      isFalse,
    );
    expect(
      policy.isWorthPublishing(here, now.add(LocationWatchPolicy.idleInterval)),
      isTrue,
    );
    policy.updateWatches({
      'viewer': now.add(LocationWatchPolicy.watchDuration),
    });
    expect(
      policy.isWorthPublishing(
        here,
        now.add(LocationWatchPolicy.keepAliveInterval),
      ),
      isTrue,
    );
  });

  test(
    'remaining viewers keep live mode until their own expiry or revocation',
    () {
      final policy = LocationWatchPolicy();
      final now = DateTime.utc(2026, 1, 1);
      policy.updateWatches({
        'first': now.add(const Duration(minutes: 1)),
        'second': now.add(const Duration(minutes: 2)),
      });
      expect(policy.isWatchedAt(now.add(const Duration(minutes: 1))), isTrue);
      policy.updateWatches({'first': now.add(const Duration(minutes: 1))});
      expect(policy.isWatchedAt(now.add(const Duration(minutes: 1))), isFalse);
    },
  );

  test(
    'requests debounce and respect cooldown without dropping a new friend',
    () {
      final throttle = WatchRequestThrottle();
      final now = DateTime.utc(2026, 1, 1);
      expect(throttle.delayAt(now), const Duration(seconds: 1));
      throttle.lastSentAt = now;
      expect(throttle.delayAt(now), const Duration(seconds: 2));
      expect(
        throttle.delayAt(now.add(const Duration(milliseconds: 1500))),
        const Duration(seconds: 1),
      );
    },
  );
}
