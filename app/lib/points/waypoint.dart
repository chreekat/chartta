import 'package:maplibre/maplibre.dart';

/// A point the user put on the map.
final class Waypoint {
  const Waypoint({required this.index, required this.position});

  /// Its number among the waypoints, from 1; no two share one.
  final int index;
  final Geographic position;

  /// The short name the map labels it with: `W` and the index, at least two
  /// digits.
  String get ident => identOf(index);

  @override
  bool operator ==(Object other) =>
      other is Waypoint && other.index == index && other.position == position;

  @override
  int get hashCode => Object.hash(index, position);

  @override
  String toString() => 'Waypoint($ident, $position)';
}

/// The ident of the waypoint numbered [index].
String identOf(int index) => 'W${'$index'.padLeft(2, '0')}';

/// The lowest index no waypoint in [waypoints] holds.
int nextIndex(Iterable<Waypoint> waypoints) {
  final taken = {for (final w in waypoints) w.index};
  var index = 1;
  while (taken.contains(index)) {
    index++;
  }
  return index;
}

/// The ident the next waypoint added to [waypoints] gets.
String nextIdent(Iterable<Waypoint> waypoints) => identOf(nextIndex(waypoints));

/// [waypoints] with a new waypoint at [position].
List<Waypoint> addWaypoint(List<Waypoint> waypoints, Geographic position) => [
  ...waypoints,
  Waypoint(index: nextIndex(waypoints), position: position),
];
