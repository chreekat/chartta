import 'package:chartta/routes/route.dart';
import 'package:test/test.dart';

void main() {
  routesTests();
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

void routesTests() {
  group('the routes', () {
    test('are twelve, named A to L, all empty, the first current', () {
      final routes = Routes();
      expect(routeNames, [
        'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', //
      ]);
      expect(routes.sequences, List.filled(12, <int>[]));
      expect(routes.current, 0);
      expect(routes.route, isEmpty);
      expect(routes.name, 'A');
    });

    test('an edit of the current route leaves the others', () {
      final routes = Routes().withSequence(1, [3]).withRoute([1, 2]);
      expect(routes.route, [1, 2]);
      expect(routes.sequences[1], [3]);
    });

    test('a deleted waypoint leaves every route', () {
      final routes = Routes().withRoute([1, 2, 1]).withSequence(4, [2, 1]);
      expect(routes.leaving(1).sequences.take(5), [
        [2],
        <int>[],
        <int>[],
        <int>[],
        [2],
      ]);
    });
  });
}
