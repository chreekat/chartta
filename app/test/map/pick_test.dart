import 'dart:ui';

import 'package:chartta/map/pick.dart';
import 'package:test/test.dart';

void main() {
  group('the waypoint at a tap', () {
    test('is the one whose symbol or label it touches, nearest first', () {
      final marks = [(1, const Offset(100, 100)), (2, const Offset(130, 100))];
      expect(waypointAt(marks, const Offset(104, 96)), 1);
      expect(waypointAt(marks, const Offset(127, 100)), 2);
      expect(waypointAt(marks, const Offset(100 + 60, 100)), 2);
    });

    test('is none when the tap is clear of every mark', () {
      final marks = [(1, const Offset(100, 100))];
      expect(waypointAt(marks, const Offset(100, 160)), isNull);
      expect(waypointAt(marks, const Offset(40, 100)), isNull);
      expect(waypointAt(marks, const Offset(300, 100)), isNull);
    });
  });
}
