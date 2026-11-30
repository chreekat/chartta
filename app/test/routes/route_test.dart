import 'package:chartta/routes/route.dart';
import 'package:test/test.dart';

void main() {
  test('inserting puts the point at its position, later points after it', () {
    expect(insertIntoRoute([], 0, 5), [5]);
    expect(insertIntoRoute([1, 2], 2, 5), [1, 2, 5]);
    expect(insertIntoRoute([1, 2], 0, 5), [5, 1, 2]);
    expect(insertIntoRoute([1, 2], 1, 5), [1, 5, 2]);
  });

  test('a waypoint left out of the route goes from every place in it', () {
    expect(leaveRoute([1, 2, 1, 3], 1), [2, 3]);
  });
}
