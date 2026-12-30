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

  test('what the map lacks shows below any location trouble, and its credit '
      'below both', () {
    const credit = Advisory.openStreetMapCredit;
    expect(activeAdvisories(const Tracking(), credits: {credit}), {credit});
    expect(
      shownAdvisories(
        activeAdvisories(
          const Tracking(check: FixCheck.failed),
          detail: Advisory.noDetail,
          credits: {credit},
        ),
        const {},
      ),
      [Advisory.noFix, Advisory.noDetail, credit],
    );
  });

  test('a credit is done two minutes after it came into force, each by its '
      'own clock, and starts over when it returns', () {
    const osm = Advisory.openStreetMapCredit;
    const mml = Advisory.landSurveyCredit;
    final start = DateTime(2026);
    DateTime at(int seconds) => start.add(Duration(seconds: seconds));
    var since = creditsSince(const {}, {osm}, start);
    since = creditsSince(since, {osm, mml}, at(60));
    expect(creditsDone(since, at(119)), isEmpty);
    expect(creditsDone(since, at(120)), {osm});
    expect(creditsDone(since, at(180)), {osm, mml});
    since = creditsSince(since, {osm}, at(200));
    since = creditsSince(since, {osm, mml}, at(300));
    expect(creditsDone(since, at(301)), {osm});
  });

  test('advisories read as the EUFD writes them', () {
    expect(Advisory.values.map(advisoryText), [
      'LOCATION OFF',
      'LOCATION REFUSED',
      'NO GPS FIX',
      'NO MAP DETAIL HERE',
      'MAP DETAIL NOT REACHED',
      'MAP © OPENSTREETMAP',
      'MAP © MAANMITTAUSLAITOS',
    ]);
  });
}
