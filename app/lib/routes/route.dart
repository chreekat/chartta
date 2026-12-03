/// The route: waypoints in the order they are to be visited, as their
/// indexes. Pure Dart.
library;

/// The routes' names, in the order the route menu lists them.
const routeNames = [
  'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', //
];

/// Every route, as its [sequences] by its place in [routeNames], and the
/// one navigation follows, [current].
final class Routes {
  Routes({List<List<int>>? sequences, this.current = 0})
    : sequences = sequences ?? List.filled(routeNames.length, const []);

  final List<List<int>> sequences;
  final int current;

  /// The current route.
  List<int> get route => sequences[current];

  String get name => routeNames[current];

  /// These routes with the route at [index] set to [sequence].
  Routes withSequence(int index, List<int> sequence) => Routes(
    sequences: [
      for (final (i, s) in sequences.indexed) i == index ? sequence : s,
    ],
    current: current,
  );

  /// These routes with the current one set to [route].
  Routes withRoute(List<int> route) => withSequence(current, route);

  /// These routes with the one at [index] current.
  Routes withCurrent(int index) => Routes(sequences: sequences, current: index);

  /// These routes without any visit to the waypoint [index].
  Routes leaving(int index) => Routes(
    sequences: [for (final s in sequences) leaveRoute(s, index)],
    current: current,
  );

  @override
  bool operator ==(Object other) =>
      other is Routes &&
      other.current == current &&
      other.sequences.length == sequences.length &&
      [
        for (final (i, s) in sequences.indexed)
          _sameSequence(s, other.sequences[i]),
      ].every((same) => same);

  @override
  int get hashCode =>
      Object.hash(current, Object.hashAll(sequences.map(Object.hashAll)));

  @override
  String toString() => 'Routes($sequences, current: $current)';
}

bool _sameSequence(List<int> a, List<int> b) =>
    a.length == b.length &&
    [for (final (i, x) in a.indexed) x == b[i]].every((same) => same);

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
