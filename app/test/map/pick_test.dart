import 'dart:ui';

import 'package:chartta/map/pick.dart';
import 'package:test/test.dart';

void main() {
  group('the waypoint at a tap', () {
    ({int index, Offset at, double symbolSize, double labelWidth}) mark(
      int index,
      double x, {
      double symbolSize = 10,
    }) => (
      index: index,
      at: Offset(x, 100),
      symbolSize: symbolSize,
      labelWidth: 40,
    );

    test('is the one whose ring or label, left of it, it touches, nearest '
        'first', () {
      final marks = [mark(1, 100), mark(2, 160)];
      expect(waypointAt(marks, const Offset(104, 96)), 1);
      expect(waypointAt(marks, const Offset(133, 100)), 2);
      expect(waypointAt(marks, const Offset(100 - 45, 100)), 1);
    });

    test('is none when the tap is a finger clear of every ring and label', () {
      final marks = [mark(1, 100)];
      expect(waypointAt(marks, const Offset(100, 125)), isNull);
      expect(waypointAt(marks, const Offset(120, 100)), isNull);
      expect(waypointAt(marks, const Offset(100 - 55, 100)), isNull);
    });

    test('reaches as far past a bigger symbol', () {
      expect(waypointAt([mark(1, 100)], const Offset(120, 100)), isNull);
      expect(
        waypointAt([mark(1, 100, symbolSize: 20)], const Offset(120, 100)),
        1,
      );
    });
  });
}
