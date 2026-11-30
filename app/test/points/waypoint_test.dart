import 'package:chartta/points/waypoint.dart';
import 'package:maplibre/maplibre.dart';
import 'package:test/test.dart';

const here = Geographic(lon: 24.1, lat: 68.0);

void main() {
  test('the first waypoint is W01, and later ones count up', () {
    final one = addWaypoint(const [], here);
    final two = addWaypoint(one, here);
    expect(one.map((w) => w.ident), ['W01']);
    expect(two.map((w) => w.ident), ['W01', 'W02']);
    expect(two.last.position, here);
  });

  test('deleting a waypoint frees its index', () {
    const kept = [
      Waypoint(index: 1, position: here),
      Waypoint(index: 2, position: here),
    ];
    final left = deleteWaypoint(kept, 1);
    expect(left.map((w) => w.ident), ['W02']);
    expect(nextIdent(left), 'W01');
  });

  test('a new waypoint takes the lowest free index', () {
    const kept = [
      Waypoint(index: 1, position: here),
      Waypoint(index: 3, position: here),
    ];
    expect(nextIdent(kept), 'W02');
  });

  test('indexes past 99 keep counting', () {
    final full = [
      for (var i = 1; i <= 99; i++) Waypoint(index: i, position: here),
    ];
    expect(nextIdent(full), 'W100');
  });

  group('free text', () {
    const one = [Waypoint(index: 1, position: here)];

    test('labels the waypoint; without it the ident does', () {
      expect(one.single.label, 'W01');
      expect(nameWaypoint(one, 1, 'lunch').single.label, 'LUNCH');
    });

    test('is uppercase and at most 8 characters', () {
      expect(nameWaypoint(one, 1, 'overnight').single.freeText, 'OVERNIGH');
    });

    test('left blank, the waypoint stays unnamed', () {
      expect(nameWaypoint(one, 1, '  ').single.freeText, isNull);
    });
  });
}
