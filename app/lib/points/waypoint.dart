import '../geo/geo.dart';

/// What kind of point a waypoint is: the TSD's identifier, but spelled
/// out, and a flat set.
/// In the order the TYPE prompt lists them, the default last.
enum PointType {
  start('START', 'ST'),

  /// A lunch, a break, a short stop.
  rest('BREAK', 'BR'),
  end('END', 'EN'),

  /// Where a night is spent.
  night('NIGHT STOP', 'NS'),

  /// Where the car is left.
  parking('PARKING', 'PK'),
  waypoint('WAYPOINT', 'WP');

  const PointType(this.text, this.code);

  /// The type's name as the display writes it.
  final String text;

  /// Its two-letter code, as the TSD's identification.
  final String code;
}

/// A point the user put on the map.
final class Waypoint {
  const Waypoint({
    required this.index,
    required this.position,
    this.label,
    this.type = PointType.waypoint,
  });

  /// Its number among the waypoints, from 1; no two share one.
  final int index;
  final Place position;

  /// What the user called it: uppercase, at most [labelLimit]
  /// characters, never blank. Null when unnamed.
  final String? label;
  final PointType type;

  /// Its index as the display writes it: `W` and [index], at least two
  /// digits, as the TSD's point index.
  String get indexText => indexTextOf(index);

  /// What the map labels it with: its label, or else its number, at least
  /// two digits, as the TSD labels a point.
  String get mapText => label ?? '$index'.padLeft(2, '0');

  @override
  bool operator ==(Object other) =>
      other is Waypoint &&
      other.index == index &&
      other.position == position &&
      other.label == label &&
      other.type == type;

  @override
  int get hashCode => Object.hash(index, position, label, type);

  @override
  String toString() => 'Waypoint($indexText, ${type.name}, $position, $label)';
}

/// The index of the waypoint numbered [index] as the display writes it.
String indexTextOf(int index) => 'W${'$index'.padLeft(2, '0')}';

/// The lowest index no waypoint in [waypoints] holds.
int nextIndex(Iterable<Waypoint> waypoints) {
  final taken = {for (final w in waypoints) w.index};
  var index = 1;
  while (taken.contains(index)) {
    index++;
  }
  return index;
}

/// The most characters an index typed in holds.
const indexLimit = 4;

/// The index of the waypoint in [waypoints] that [text] names: its index,
/// in any case, or just its number; null when it names none.
int? indexNamed(List<Waypoint> waypoints, String text) {
  final match = RegExp(r'^W?(\d+)$').firstMatch(text.trim().toUpperCase());
  final index = match == null ? null : int.parse(match[1]!);
  return waypointNumbered(waypoints, index)?.index;
}

/// The index the next waypoint added to [waypoints] gets.
String nextIndexText(Iterable<Waypoint> waypoints) =>
    indexTextOf(nextIndex(waypoints));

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

/// The most characters a waypoint's label holds.
const labelLimit = 8;

/// [waypoints] with the one numbered [index] called [text], made uppercase
/// and cut to [labelLimit]; blank text leaves it unnamed.
List<Waypoint> nameWaypoint(List<Waypoint> waypoints, int index, String text) {
  final trimmed = text.trim().toUpperCase();
  final label = trimmed.isEmpty
      ? null
      : trimmed.substring(0, trimmed.length.clamp(0, labelLimit));
  return [
    for (final w in waypoints)
      w.index == index
          ? Waypoint(
              index: w.index,
              position: w.position,
              label: label,
              type: w.type,
            )
          : w,
  ];
}

/// The waypoint in [waypoints] numbered [index], if any.
Waypoint? waypointNumbered(List<Waypoint> waypoints, int? index) =>
    waypoints.where((w) => w.index == index).firstOrNull;

/// [waypoints] with the one numbered [index] of [type].
List<Waypoint> retypeWaypoint(
  List<Waypoint> waypoints,
  int index,
  PointType type,
) => [
  for (final w in waypoints)
    w.index == index
        ? Waypoint(
            index: w.index,
            position: w.position,
            label: w.label,
            type: type,
          )
        : w,
];
