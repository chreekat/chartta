import 'package:chartta/points/waypoint.dart';
import 'package:chartta/geo/geo.dart';
import 'package:test/test.dart';

const here = Place(lon: 24.1, lat: 68.0);

void main() {
  test('the first waypoint is W01, and later ones count up', () {
    final one = addWaypoint(const [], here);
    final two = addWaypoint(one, here);
    expect(one.map((w) => w.indexText), ['W01']);
    expect(two.map((w) => w.indexText), ['W01', 'W02']);
    expect(two.last.position, here);
  });

  test('deleting a waypoint frees its index', () {
    const kept = [
      Waypoint(index: 1, position: here),
      Waypoint(index: 2, position: here),
    ];
    final left = deleteWaypoint(kept, 1);
    expect(left.map((w) => w.indexText), ['W02']);
    expect(nextIndexText(left), 'W01');
  });

  test('a new waypoint takes the lowest free index', () {
    const kept = [
      Waypoint(index: 1, position: here),
      Waypoint(index: 3, position: here),
    ];
    expect(nextIndexText(kept), 'W02');
  });

  test('indexes past 99 keep counting', () {
    final full = [
      for (var i = 1; i <= 99; i++) Waypoint(index: i, position: here),
    ];
    expect(nextIndexText(full), 'W100');
  });

  group('label', () {
    const one = [Waypoint(index: 1, position: here)];

    test('labels the waypoint; without it its number does, two digits, as '
        'on the TSD', () {
      expect(one.single.mapText, '01');
      expect(nameWaypoint(one, 1, 'lunch').single.mapText, 'LUNCH');
    });

    test('is uppercase and at most 8 characters', () {
      expect(nameWaypoint(one, 1, 'overnight').single.label, 'OVERNIGH');
    });

    test('left blank, the waypoint stays unnamed', () {
      expect(nameWaypoint(one, 1, '  ').single.label, isNull);
    });
  });

  test('a new waypoint is a plain waypoint; retyping changes only the '
      'one numbered', () {
    final two = addWaypoint(addWaypoint(const [], here), here);
    expect(two.map((w) => w.type), [PointType.waypoint, PointType.waypoint]);
    final typed = retypeWaypoint(two, 2, PointType.start);
    expect(typed.map((w) => w.type), [PointType.waypoint, PointType.start]);
    expect(PointType.values.map((t) => (t.text, t.code)), [
      ('WAYPOINT', 'WP'),
      ('PARKING', 'PK'),
      ('START', 'ST'),
      ('BREAK', 'BR'),
      ('NIGHT STOP', 'NS'),
      ('END', 'EN'),
    ]);
  });
}
