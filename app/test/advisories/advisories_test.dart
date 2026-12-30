import 'package:chartta/advisories/advisories.dart';
import 'package:chartta/tracking/tracking.dart';
import 'package:test/test.dart';

void main() {
  test('location off or refused says so', () {
    expect(activeAdvisories(const Tracking(trouble: LocationTrouble.off)), {
      Advisory.locationOff,
    });
    expect(
      activeAdvisories(
        const Tracking(
          trouble: LocationTrouble.refused,
          check: FixCheck.failed,
        ),
      ),
      {Advisory.locationRefused},
    );
  });

  test('no fix only once a check for one has failed', () {
    expect(activeAdvisories(const Tracking()), isEmpty);
    expect(activeAdvisories(const Tracking(check: FixCheck.checking)), isEmpty);
    expect(activeAdvisories(const Tracking(check: FixCheck.failed)), {
      Advisory.noFix,
    });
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

  test('the map\'s credit shows below any location trouble while due', () {
    const credit = Advisory.openStreetMapCredit;
    expect(activeAdvisories(const Tracking(), credit: credit), {credit});
    expect(
      shownAdvisories(
        activeAdvisories(
          const Tracking(check: FixCheck.failed),
          credit: credit,
        ),
        const {},
      ),
      [Advisory.noFix, credit],
    );
  });

  test('advisories read as the EUFD writes them', () {
    expect(Advisory.values.map(advisoryText), [
      'LOCATION OFF',
      'LOCATION REFUSED',
      'NO GPS FIX',
      'MAP © OPENSTREETMAP',
      'MAP © MAANMITTAUSLAITOS',
    ]);
  });
}
