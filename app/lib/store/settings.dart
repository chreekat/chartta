/// The settings and app state the app saves, as stored settings' values.
/// Pure Dart.
library;

import 'dart:convert';

/// A setting as read from the store.
sealed class Stored<T> {
  const Stored();
}

/// Nothing stored: the app's default holds, and the app may change it.
final class Absent<T> extends Stored<T> {
  const Absent();

  @override
  bool operator ==(Object other) => other is Absent<T>;

  @override
  int get hashCode => 0;

  @override
  String toString() => 'Absent()';
}

/// A value this build understands, which the app may change.
final class Known<T> extends Stored<T> {
  const Known(this.value);

  final T value;

  @override
  bool operator ==(Object other) => other is Known<T> && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => 'Known($value)';
}

/// A value this build does not understand, likely a newer build's: the
/// app leaves it alone, doing without what it sets.
final class NotUnderstood<T> extends Stored<T> {
  const NotUnderstood();

  @override
  bool operator ==(Object other) => other is NotUnderstood<T>;

  @override
  int get hashCode => 0;

  @override
  String toString() => 'NotUnderstood()';
}

/// What the app saves beyond its navigation data, as read.
typedef Settings = ({Stored<double> hue});

/// The settings among [stored]; keys this build does not know are
/// ignored.
Settings settingsFrom(Map<String, Object?> stored) => (
  hue: _read(stored, 'hue', (value) {
    if (value case final num hue when hue >= 0 && hue < 360) {
      return hue.toDouble();
    }
    return null;
  }),
);

/// The setting under [key] in [stored], [decode]d, or null where it does
/// not understand the value.
Stored<T> _read<T extends Object>(
  Map<String, Object?> stored,
  String key,
  T? Function(Object? value) decode,
) {
  if (!stored.containsKey(key)) return Absent<T>();
  return switch (decode(stored[key])) {
    final value? => Known(value),
    null => NotUnderstood<T>(),
  };
}

/// The app's settings as stored settings' values.
Map<String, Object?> settingsDoc({required double hue}) => {'hue': hue};

/// The values in [after] that differ from [before], but none [read] did
/// not understand: what a save writes.
Map<String, Object?> settingsChanged(
  Settings read, {
  required Map<String, Object?> before,
  required Map<String, Object?> after,
}) {
  final asRead = <String, Stored<Object>>{'hue': read.hue};
  return {
    for (final MapEntry(:key, :value) in after.entries)
      if (asRead[key] is! NotUnderstood &&
          jsonEncode(value) != jsonEncode(before[key]))
        key: value,
  };
}
