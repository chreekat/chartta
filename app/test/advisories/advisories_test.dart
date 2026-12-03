import 'package:chartta/advisories/advisories.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 3, 12);
  DateTime ago(int seconds) => now.subtract(Duration(seconds: seconds));

  group('location advisories', () {
    test('location off or refused says so', () {
      expect(
        activeAdvisories(trouble: LocationTrouble.off, check: FixCheck.idle),
        {Advisory.locationOff},
      );
      expect(
        activeAdvisories(
          trouble: LocationTrouble.refused,
          check: FixCheck.failed,
        ),
        {Advisory.locationRefused},
      );
    });

    test('no fix only once a check for one has failed', () {
      expect(activeAdvisories(trouble: null, check: FixCheck.idle), isEmpty);
      expect(
        activeAdvisories(trouble: null, check: FixCheck.checking),
        isEmpty,
      );
      expect(activeAdvisories(trouble: null, check: FixCheck.failed), {
        Advisory.noFix,
      });
    });
  });

  test('a fix is checked for once none has come for 10 s while tracking', () {
    bool due({DateTime? lastFix, DateTime? since, FixCheck? check}) =>
        fixCheckDue(
          trouble: null,
          lastFix: lastFix,
          trackingSince: since,
          check: check ?? FixCheck.idle,
          now: now,
        );
    expect(due(lastFix: ago(5), since: ago(100)), isFalse);
    expect(due(lastFix: ago(15), since: ago(100)), isTrue);
    expect(due(since: ago(15)), isTrue);
    expect(due(since: ago(5)), isFalse);
    expect(due(lastFix: ago(45), check: FixCheck.checking), isFalse);
    expect(due(lastFix: ago(45), check: FixCheck.failed), isFalse);
    expect(
      fixCheckDue(
        trouble: LocationTrouble.off,
        lastFix: ago(45),
        trackingSince: null,
        check: FixCheck.idle,
        now: now,
      ),
      isFalse,
    );
  });

  test('the position is stale once a check for a fix has failed, or while '
      'location is off or refused', () {
    expect(freshness(trouble: null, check: FixCheck.idle), Freshness.live);
    expect(freshness(trouble: null, check: FixCheck.checking), Freshness.live);
    expect(freshness(trouble: null, check: FixCheck.failed), Freshness.stale);
    expect(
      freshness(trouble: LocationTrouble.off, check: FixCheck.idle),
      Freshness.stale,
    );
    expect(
      freshness(trouble: LocationTrouble.refused, check: FixCheck.idle),
      Freshness.stale,
    );
  });

  test('cleared advisories stay cleared while in force, and come back '
      'once they have cleared up and return', () {
    const both = {Advisory.locationOff, Advisory.noFix};
    expect(shownAdvisories(both, {Advisory.noFix}), [Advisory.locationOff]);
    expect(
      stillCleared({Advisory.noFix, Advisory.locationOff}, {Advisory.noFix}),
      {Advisory.noFix},
    );
  });

  test('advisories read as the EUFD writes them', () {
    expect(Advisory.values.map(advisoryText), [
      'LOCATION OFF',
      'LOCATION REFUSED',
      'NO GPS FIX',
    ]);
  });
}
