import 'package:chartta/geo/geo.dart';
import 'package:chartta/tracking/tracking.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 3, 12);
  DateTime ago(int seconds) => now.subtract(Duration(seconds: seconds));
  const here = Place(lat: 68, lon: 24);
  final fix = Fix(here, accuracyM: 12, at: now);

  group('events', () {
    test('a fix is the position, now, and ends trouble and any check', () {
      const troubled = Tracking(
        trouble: LocationTrouble.off,
        check: FixCheck.failed,
      );
      expect(
        track(troubled, fix, now),
        Tracking(here: here, accuracyM: 12, lastFix: now),
      );
    });

    test('tracking starting again ends trouble and any check, and keeps '
        'the last fix', () {
      final last = Tracking(
        here: here,
        lastFix: ago(60),
        trouble: LocationTrouble.off,
      );
      expect(
        track(last, const TrackingStarted(), now),
        Tracking(here: here, lastFix: ago(60), since: now),
      );
    });

    test('trouble keeps the last fix and ends any check', () {
      final last = Tracking(
        here: here,
        lastFix: ago(5),
        check: FixCheck.checking,
      );
      expect(
        track(last, const Unavailable(LocationTrouble.refused), now),
        Tracking(here: here, lastFix: ago(5), trouble: LocationTrouble.refused),
      );
    });
  });

  group('checking for a fix', () {
    test('is due once none has come for 10 s since the last fix or since '
        'tracking started, whichever was later', () {
      expect(
        checkDue(Tracking(lastFix: ago(5), since: ago(100)), now),
        isFalse,
      );
      expect(
        checkDue(Tracking(lastFix: ago(15), since: ago(100)), now),
        isTrue,
      );
      expect(checkDue(Tracking(since: ago(15)), now), isTrue);
      expect(checkDue(Tracking(since: ago(5)), now), isFalse);
      expect(
        checkDue(Tracking(lastFix: ago(600), since: ago(5)), now),
        isFalse,
      );
    });

    test('is not due while one is under way or failed, nor in trouble', () {
      expect(
        checkDue(Tracking(lastFix: ago(45), check: FixCheck.checking), now),
        isFalse,
      );
      expect(
        checkDue(Tracking(lastFix: ago(45), check: FixCheck.failed), now),
        isFalse,
      );
      expect(
        checkDue(Tracking(lastFix: ago(45), trouble: LocationTrouble.off), now),
        isFalse,
      );
    });

    test('its fix is taken; without one the fix is lost; a result for a '
        'check no longer under way changes nothing', () {
      final asking = checking(Tracking(lastFix: ago(15)));
      expect(asking.check, FixCheck.checking);
      expect(
        checked(asking, fix, now),
        Tracking(here: here, accuracyM: 12, lastFix: now),
      );
      expect(checked(asking, null, now).check, FixCheck.failed);
      final moved = track(asking, fix, now);
      expect(checked(moved, null, now), moved);
    });
  });

  test('the position is stale once a check failed, or in trouble', () {
    expect(freshness(const Tracking()), Freshness.live);
    expect(freshness(const Tracking(check: FixCheck.checking)), Freshness.live);
    expect(freshness(const Tracking(check: FixCheck.failed)), Freshness.stale);
    expect(
      freshness(const Tracking(trouble: LocationTrouble.off)),
      Freshness.stale,
    );
  });
}
