import '../geo/geo.dart';

/// A point the user put on the map.
final class Waypoint {
  const Waypoint({required this.index, required this.position, this.freeText});

  /// Its number among the waypoints, from 1; no two share one.
  final int index;
  final Place position;

  /// What the user called it: uppercase, at most [freeTextLimit]
  /// characters, never blank. Null when unnamed.
  final String? freeText;

  /// The short name the map labels it with: `W` and the index, at least two
  /// digits.
  String get ident => identOf(index);

  /// What the map labels it with.
  String get label => freeText ?? ident;

  @override
  bool operator ==(Object other) =>
      other is Waypoint &&
      other.index == index &&
      other.position == position &&
      other.freeText == freeText;

  @override
  int get hashCode => Object.hash(index, position, freeText);

  @override
  String toString() => 'Waypoint($ident, $position, $freeText)';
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
List<Waypoint> addWaypoint(List<Waypoint> waypoints, Place position) => [
  ...waypoints,
  Waypoint(index: nextIndex(waypoints), position: position),
];

/// [waypoints] without the one numbered [index].
List<Waypoint> deleteWaypoint(List<Waypoint> waypoints, int index) => [
  for (final w in waypoints)
    if (w.index != index) w,
];

/// The most characters a waypoint's free text holds.
const freeTextLimit = 8;

/// [waypoints] with the one numbered [index] called [text], made uppercase
/// and cut to [freeTextLimit]; blank text leaves it unnamed.
List<Waypoint> nameWaypoint(List<Waypoint> waypoints, int index, String text) {
  final trimmed = text.trim().toUpperCase();
  final freeText = trimmed.isEmpty
      ? null
      : trimmed.substring(0, trimmed.length.clamp(0, freeTextLimit));
  return [
    for (final w in waypoints)
      w.index == index
          ? Waypoint(index: w.index, position: w.position, freeText: freeText)
          : w,
  ];
}

/// The waypoint in [waypoints] numbered [index], if any.
Waypoint? waypointNumbered(List<Waypoint> waypoints, int? index) =>
    waypoints.where((w) => w.index == index).firstOrNull;
