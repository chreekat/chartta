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
}
