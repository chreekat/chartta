import 'package:chartta/advisories/advisories.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 3, 12);
  DateTime ago(int seconds) => now.subtract(Duration(seconds: seconds));

  group('location advisories', () {
    test('location off or refused says so', () {
      expect(
        activeAdvisories(
          trouble: LocationTrouble.off,
          lastFix: null,
          trackingSince: null,
          now: now,
        ),
        {Advisory.locationOff},
      );
      expect(
        activeAdvisories(
          trouble: LocationTrouble.refused,
          lastFix: ago(5),
          trackingSince: null,
          now: now,
        ),
        {Advisory.locationRefused},
      );
    });

    test('no fix for 30 s, while tracking, is no fix', () {
      Set<Advisory> tracking({DateTime? lastFix, required DateTime since}) =>
          activeAdvisories(
            trouble: null,
            lastFix: lastFix,
            trackingSince: since,
            now: now,
          );
      expect(tracking(lastFix: ago(10), since: ago(100)), isEmpty);
      expect(tracking(lastFix: ago(40), since: ago(100)), {Advisory.noFix});
      expect(tracking(since: ago(10)), isEmpty);
      expect(tracking(since: ago(40)), {Advisory.noFix});
    });
  });

  test('a fix is stale after 30 s', () {
    expect(freshness(ago(10), now), Freshness.live);
    expect(freshness(ago(40), now), Freshness.stale);
    expect(freshness(null, now), Freshness.stale);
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
