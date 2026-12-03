import 'package:chartta/geo/geo.dart';
import 'package:chartta/points/waypoint.dart';
import 'package:chartta/routes/navigation.dart';
import 'package:test/test.dart';

void main() {
  const route = [1, 2, 3];
  final waypoints = [
    for (final (i, lat) in [68.0, 68.1, 68.2, 68.3].indexed)
      Waypoint(
        index: i + 1,
        position: Place(lat: lat, lon: 24),
      ),
  ];
  Place at(int index) => waypoints[index - 1].position;
  const nearby = 0.0003; // About 33 m of latitude.

  test('navigation heads to the route\'s next point, or a direct route\'s, '
      'and nowhere past the route\'s end', () {
    expect(destination(const Navigation(), route), 1);
    expect(destination(const Navigation(leg: 2), route), 3);
    expect(destination(const Navigation(leg: 3), route), isNull);
    expect(destination(const Navigation(leg: 1, direct: 4), route), 4);
    expect(destination(const Navigation(), []), isNull);
  });

  test('arriving near the next route point moves on to the one after it', () {
    final near = Place(lat: at(1).lat + nearby, lon: 24);
    expect(
      arrive(const Navigation(), route, waypoints, near),
      const Navigation(leg: 1),
    );
    expect(
      arrive(const Navigation(), route, waypoints, at(2)),
      const Navigation(),
    );
  });

  test('arriving at a direct route\'s point ends the direct route; at a '
      'route point, the route goes on after it', () {
    expect(
      arrive(const Navigation(direct: 2), route, waypoints, at(2)),
      const Navigation(leg: 2),
    );
    expect(
      arrive(const Navigation(leg: 1, direct: 4), route, waypoints, at(4)),
      const Navigation(leg: 1),
    );
  });

  test('the command heading is the magnetic bearing to the destination, '
      'unknown without a position or a destination', () {
    final date = DateTime.utc(2026);
    expect(
      commandHeading(const Navigation(), route, waypoints, at(4), date),
      closeTo(166.76, 0.01),
    );
    expect(
      commandHeading(const Navigation(), route, waypoints, null, date),
      isNull,
    );
    expect(
      commandHeading(const Navigation(leg: 3), route, waypoints, at(4), date),
      isNull,
    );
  });

  test('a point inserted before the next route point keeps navigation on '
      'it; one inserted in its place comes next', () {
    const next = Navigation(leg: 2, direct: 4);
    expect(afterInsert(next, 0), const Navigation(leg: 3, direct: 4));
    expect(afterInsert(next, 1), const Navigation(leg: 3, direct: 4));
    expect(afterInsert(next, 2), next);
    expect(afterInsert(next, 3), next);
  });

  test('points removed before the next route point keep navigation on it; '
      'removing it makes the one after it next', () {
    const next = Navigation(leg: 2, direct: 4);
    expect(afterRemoval(next, [0]), const Navigation(leg: 1, direct: 4));
    expect(afterRemoval(next, [0, 1]), const Navigation(direct: 4));
    expect(afterRemoval(next, [2]), next);
    expect(afterRemoval(next, [0, 3]), const Navigation(leg: 1, direct: 4));
  });
}
