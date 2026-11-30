/// The route: waypoints in the order they are to be visited, as their
/// indexes. Pure Dart.
library;

/// The route's name, shown down the route window's border.
const routeName = 'ALPHA';

/// [route] with the waypoint [index] at [position], the points from there
/// on moving one later; [position] may be the route's length, its end.
List<int> insertIntoRoute(List<int> route, int position, int index) => [
  ...route.take(position),
  index,
  ...route.skip(position),
];

/// [route] without any visit to the waypoint [index].
List<int> leaveRoute(List<int> route, int index) => [
  for (final i in route)
    if (i != index) i,
];
