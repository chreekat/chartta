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
  const nearby = 0.0002; // About 22 m of latitude.

  test('navigation heads to the route\'s next point, or a direct route\'s, '
      'and nowhere past the route\'s end', () {
    expect(destination(const Navigation(), route), 1);
    expect(destination(const Navigation(leg: 2), route), 3);
    expect(destination(const Navigation(leg: 3), route), isNull);
    expect(destination(const Navigation(leg: 1, direct: 4), route), 4);
    expect(destination(const Navigation(), []), isNull);
  });

  test('the way to a route point runs along the route: ahead, through the '
      'points before it; passed, back through the points passed since; off '
      'the route or under a direct route, it is straight', () {
    expect(routeVia(const Navigation(), route, waypoints, 3), [at(1), at(2)]);
    expect(routeVia(const Navigation(leg: 1), route, waypoints, 2), isEmpty);
    expect(routeVia(const Navigation(leg: 2), route, waypoints, 1), [at(2)]);
    expect(routeVia(const Navigation(leg: 2), route, waypoints, 2), isEmpty);
    expect(routeVia(const Navigation(leg: 3), route, waypoints, 1), [
      at(3),
      at(2),
    ]);
    expect(routeVia(const Navigation(), route, waypoints, 4), isEmpty);
    expect(routeVia(const Navigation(direct: 4), route, waypoints, 3), isEmpty);
  });

  test('a point the route visits twice is reviewed at its visit ahead, '
      'else at its nearest visit passed', () {
    const loop = [1, 2, 3, 1, 4];
    expect(routeVia(const Navigation(leg: 2), loop, waypoints, 1), [at(3)]);
    expect(routeVia(const Navigation(leg: 1), loop, waypoints, 1), [
      at(2),
      at(3),
    ]);
    expect(routeVia(const Navigation(leg: 5), loop, waypoints, 1), [at(4)]);
  });

  test('the first fix with no way in, even beside the point, only marks '
      'where the way in starts', () {
    final near = Place(lat: at(1).lat + nearby, lon: 24);
    expect(
      arrive(const Navigation(), route, waypoints, null, near),
      Navigation(origin: near),
    );
  });

  test('arriving at a direct route\'s point on the route ends the direct '
      'route, the route going on after it; off the route, it stays the '
      'destination', () {
    // From the south, through the point.
    Place south(Place p, double degrees) =>
        Place(lat: p.lat - degrees, lon: p.lon);
    expect(
      arrive(
        Navigation(direct: 2, origin: south(at(2), 0.01)),
        route,
        waypoints,
        south(at(2), nearby),
        at(2),
      ),
      const Navigation(leg: 2),
    );
    final offRoute = Navigation(leg: 1, direct: 4, origin: south(at(4), 0.01));
    expect(
      arrive(offRoute, route, waypoints, south(at(4), nearby), at(4)),
      offRoute,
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

  group('passing a point', () {
    // Meters east and north of a base point, at the latitude the app is
    // used at.
    Place m(double east, double north) => Place(
      lat: 68 + north / 1000 / 111.32,
      lon: 24 + east / 1000 / (111.32 * 0.374606593),
    );
    // A route north, 1 km a leg, then east.
    final points = [
      Waypoint(index: 1, position: m(0, 0)),
      Waypoint(index: 2, position: m(0, 1000)),
      Waypoint(index: 3, position: m(0, 2000)),
      Waypoint(index: 4, position: m(1000, 2000)),
    ];
    const north = [1, 2, 3, 4];
    const onLeg1 = Navigation(leg: 1);

    test('abeam, within 150 m, moves on', () {
      expect(
        arrive(onLeg1, north, points, m(140, 990), m(140, 1010)),
        const Navigation(leg: 2),
      );
    });

    test('abeam, further than 150 m, does not', () {
      expect(arrive(onLeg1, north, points, m(170, 990), m(170, 1010)), onLeg1);
    });

    test('within 30 m on the way in does not, as on the TSD', () {
      expect(arrive(onLeg1, north, points, m(0, 970), m(0, 985)), onLeg1);
    });

    test('within 30 m past the threshold does, rejoining from beyond', () {
      expect(
        arrive(onLeg1, north, points, m(5, 1030), m(5, 1015)),
        const Navigation(leg: 2),
      );
      expect(arrive(onLeg1, north, points, m(5, 1050), m(5, 1035)), onLeg1);
    });

    test('the route\'s last point is never passed, staying the '
        'destination', () {
      const onLast = Navigation(leg: 3);
      // Coming east through the fourth point.
      expect(
        arrive(onLast, north, points, m(990, 2000), m(1000, 2000)),
        onLast,
      );
      expect(
        arrive(onLast, north, points, m(1000, 2000), m(1010, 2000)),
        onLast,
      );
    });

    test('back across the threshold does not', () {
      expect(arrive(onLeg1, north, points, m(80, 1010), m(80, 990)), onLeg1);
    });

    test('inside a turn, across the bisector, moves on early', () {
      const onLeg2 = Navigation(leg: 2);
      // The turn at the third point is to the right: the inside is
      // south-east of it.
      expect(
        arrive(onLeg2, north, points, m(30, 1930), m(60, 1960)),
        const Navigation(leg: 3),
      );
    });

    test('a direct route is passed abeam of the line from where navigation '
        'first had a fix for it', () {
      const direct = Navigation(direct: 2);
      final started = arrive(direct, north, points, null, m(1000, 1000));
      expect(started, Navigation(direct: 2, origin: m(1000, 1000)));
      // South of the second point, coming west.
      expect(
        arrive(started, north, points, m(10, 920), m(-10, 920)),
        const Navigation(leg: 2),
      );
    });
  });
}
