import 'package:chartta/tracking/tracking.dart';
import 'package:chartta/geo/geo.dart';
import 'package:chartta/modes/mode.dart';
import 'package:chartta/points/review.dart';
import 'package:chartta/points/waypoint.dart';
import 'package:chartta/routes/navigation.dart';
import 'package:chartta/routes/route.dart';
import 'package:test/test.dart';

void main() {
  presentPositionTests();
  waypointStatusTests();
  showTests();
  utilTests();
  routeMenuTests();
  pointMenuTests();
  multipleDeleteTests();
  final date = DateTime.utc(2026);

  group('MAP mode soft keys', () {
    test('a key whose action is off limits shows disabled, the rest as '
        'they were', () {
      const show = MapMode(subPage: ShowSubPage());
      final keys = softKeys(show, offLimits: {Action.openHueMenu});
      final hue = keys.left.firstWhere((k) => k?.label == 'HUE');
      expect(hue?.display, KeyDisplay.disabled);
      expect(hue?.action, Action.openHueMenu);
      final open = softKeys(show);
      expect(keys.right, open.right);
      expect(keys.bottom, open.bottom);
    });

    test('N-UP is boxed while north is up and plain while free', () {
      final up = softKeys(const MapMode(orientation: MapOrientation.northUp))
          .right;
      final free = softKeys(const MapMode(orientation: MapOrientation.free))
          .right;
      expect(up[0], (
        label: 'N-UP',
        opens: Opens.nothing,
        display: KeyDisplay.boxed,
        action: Action.toggleNorthUp,
      ));
      expect(free[0], (
        label: 'N-UP',
        opens: Opens.nothing,
        display: KeyDisplay.plain,
        action: Action.toggleNorthUp,
      ));
    });

    test('the crosshairs sit below N-UP, boxed while the map follows the '
        'position', () {
      expect(softKeys(const MapMode()).right[1], (
        label: centerMark,
        opens: Opens.nothing,
        display: KeyDisplay.plain,
        action: Action.toggleCenter,
      ));
      expect(
        softKeys(const MapMode(centering: Centering.following))
            .right[1]
            ?.display,
        KeyDisplay.boxed,
      );
    });
  });

  group('pressing N-UP', () {
    test('while free turns north up and faces the map north', () {
      final (mode, effect) = step(
        const MapMode(orientation: MapOrientation.free),
        Action.toggleNorthUp,
      );
      expect(mode, const MapMode(orientation: MapOrientation.northUp));
      expect(effect, Effect.faceNorth);
    });

    test('while north is up frees the orientation and leaves the map', () {
      final (mode, effect) = step(
        const MapMode(orientation: MapOrientation.northUp),
        Action.toggleNorthUp,
      );
      expect(mode, const MapMode(orientation: MapOrientation.free));
      expect(effect, isNull);
    });

    test('leaves the map following the position', () {
      final (mode, _) = step(
        const MapMode(centering: Centering.following),
        Action.toggleNorthUp,
      );
      expect((mode as MapMode).centering, Centering.following);
    });
  });

  group('the crosshairs', () {
    test('starts the map following the position, centered on it now', () {
      expect(
        step(
          const MapMode(orientation: MapOrientation.free),
          Action.toggleCenter,
        ),
        (
          const MapMode(
            orientation: MapOrientation.free,
            centering: Centering.following,
          ),
          Effect.centerOnPosition,
        ),
      );
    });

    test('again stops it following', () {
      expect(
        step(
          const MapMode(centering: Centering.following),
          Action.toggleCenter,
        ),
        (const MapMode(), null),
      );
    });
  });

  group('the POINT sub-page', () {
    const point = MapMode(subPage: PointSubPage());
    const asking = MapMode(subPage: PointSubPage(prompt: PointPrompt.point));
    final waypoints = [
      for (final i in [1, 3])
        Waypoint(index: i, position: const Place(lon: 24, lat: 68)),
    ];

    test('POINT> at L1, the reviewed point under it, opens a prompt for a '
        'point, its value boxed while it is open, as on the TSD; SHOW is not on '
        'the sub-page', () {
      expect(softKeys(point).left[0], (
        label: 'POINT>',
        opens: Opens.nothing,
        display: KeyDisplay.plain,
        action: Action.togglePointPrompt,
      ));
      expect(
        softKeys(point).left.map((k) => k?.label),
        isNot(contains('SHOW')),
      );
      expect(
        softKeys(const MapMode(subPage: PointSubPage(reviewing: 3)))
            .left[0]
            ?.label,
        'POINT>\nW03',
      );
      expect(step(point, Action.togglePointPrompt).$1, asking);
      expect(softKeys(asking).left[0]?.display, KeyDisplay.entering);
      expect(step(asking, Action.togglePointPrompt).$1, point);
      expect(
        status(
          const MapMode(
            subPage: PointSubPage(reviewing: 1, prompt: PointPrompt.point),
          ),
          waypoints,
          date: DateTime(2026),
        ),
        const TextPrompt(
          prompt: 'POINT:',
          limit: indexLimit,
          initial: 'W',
          keys: PromptKeys.digits,
        ),
      );
    });

    test('entering a point\'s index, or its number, reviews it; anything '
        'else just closes the prompt', () {
      for (final text in ['W03', 'w3', ' 3 ', '03']) {
        expect(enterText(asking, waypoints, text), (
          const MapMode(subPage: PointSubPage(reviewing: 3)),
          waypoints,
        ));
      }
      for (final text in ['W02', 'X1', '', 'lunch']) {
        expect(enterText(asking, waypoints, text), (point, waypoints));
      }
    });

    test('POINT sits in the bottom row, boxed while the sub-page is open', () {
      const point = (
        label: 'POINT',
        opens: Opens.subPage,
        display: KeyDisplay.boxed,
        action: Action.togglePoint,
      );
      expect(softKeys(const MapMode()).bottom[1], (
        label: 'POINT',
        opens: Opens.subPage,
        display: KeyDisplay.plain,
        action: Action.togglePoint,
      ));
      expect(softKeys(const MapMode(subPage: PointSubPage())).bottom[1], point);
    });

    test('keeps N-UP and the crosshairs where they are', () {
      expect(
        softKeys(const MapMode(subPage: PointSubPage())).right,
        softKeys(const MapMode()).right,
      );
    });

    test('pressing POINT opens it, and pressing it again closes it', () {
      const free = MapMode(orientation: MapOrientation.free);
      const open = MapMode(
        orientation: MapOrientation.free,
        subPage: PointSubPage(),
      );
      expect(step(free, Action.togglePoint), (open, null));
      expect(step(open, Action.togglePoint), (free, null));
    });

    test('POINT opens with the active waypoint under review', () {
      expect(
        step(const MapMode(), Action.togglePoint, toReview: 3).$1,
        const MapMode(subPage: PointSubPage(reviewing: 3)),
      );
      expect(
        step(
          const MapMode(subPage: RouteSubPage()),
          Action.togglePoint,
          toReview: 3,
        ).$1,
        const MapMode(subPage: PointSubPage(reviewing: 3)),
      );
    });

    test('POINT reviews the waypoint navigation heads to, or else the '
        'lowest-numbered one, or else none', () {
      List<Waypoint> numbered(List<int> indices) => [
        for (final index in indices)
          Waypoint(index: index, position: const Place(lon: 24, lat: 68)),
      ];
      expect(
        pointToReview(const Navigation(leg: 1), [3, 2], numbered([3, 2])),
        2,
      );
      expect(
        pointToReview(const Navigation(direct: 3), [], numbered([2, 3])),
        3,
      );
      expect(pointToReview(const Navigation(), [], numbered([4, 2, 3])), 2);
      expect(pointToReview(const Navigation(direct: 5), [], numbered([4])), 4);
      expect(pointToReview(const Navigation(), [], []), isNull);
    });
  });

  group('the ADD format', () {
    test('ADD shows at L2 on the POINT sub-page, boxed in ADD format', () {
      const add = (label: 'ADD', action: Action.toggleAdd);
      expect(softKeys(const MapMode()).left[1]?.label, isNot('ADD'));
      expect(softKeys(const MapMode(subPage: PointSubPage())).left[1], (
        label: add.label,
        opens: Opens.nothing,
        display: KeyDisplay.plain,
        action: add.action,
      ));
      expect(softKeys(const MapMode(subPage: PointAdd())).left[1], (
        label: add.label,
        opens: Opens.nothing,
        display: KeyDisplay.boxed,
        action: add.action,
      ));
      expect(
        softKeys(const MapMode(subPage: PointAdd())).bottom[1]!.display,
        KeyDisplay.boxed,
      );
    });

    test('pressing ADD enters it, and pressing it again leaves it', () {
      const point = MapMode(subPage: PointSubPage());
      const add = MapMode(subPage: PointAdd());
      expect(step(point, Action.toggleAdd), (add, null));
      expect(step(add, Action.toggleAdd), (point, null));
    });

    test('pressing POINT in ADD format closes the sub-page', () {
      expect(step(const MapMode(subPage: PointAdd()), Action.togglePoint), (
        const MapMode(),
        null,
      ));
    });

    test('shows the next waypoint\'s review window, empty but for its '
        'index, as on the TSD', () {
      const here = Place(lon: 24.1, lat: 68.0);
      const one = [Waypoint(index: 1, position: here)];
      expect(
        status(const MapMode(subPage: PointAdd()), one, date: date),
        PointReview(nextPointLines('W02').join('\n')),
      );
      expect(
        status(const MapMode(subPage: PointSubPage()), one, date: date),
        isNull,
      );
    });
  });

  test('a tap on the map drops a waypoint in ADD format, reviews one on '
      'the POINT sub-page, and does nothing without a sub-page', () {
    expect(mapTap(const MapMode(subPage: PointAdd())), MapTap.dropWaypoint);
    expect(
      mapTap(const MapMode(subPage: PointSubPage())),
      MapTap.reviewWaypoint,
    );
    expect(mapTap(const MapMode()), isNull);
  });

  group('the DEL format', () {
    final lunch = Waypoint(
      index: 1,
      position: const Place(lon: 24.0921, lat: 68.17315),
      label: 'LUNCH',
    );
    final kyla = Waypoint(
      index: 2,
      position: const Place(lon: 24.0, lat: 68.0),
    );

    test('DEL sits at L4 on the POINT sub-page, reviewing or not', () {
      const del = (
        label: 'DEL',
        opens: Opens.nothing,
        display: KeyDisplay.plain,
        action: Action.openDelete,
      );
      for (final reviewing in [null, 1]) {
        final left = softKeys(
          MapMode(subPage: PointSubPage(reviewing: reviewing)),
        ).left;
        expect(left[3], del);
        expect(left[4], isNull);
      }
    });

    test('pressing DEL enters it, keeping the reviewed waypoint, if any', () {
      for (final reviewing in [null, 1]) {
        expect(
          step(
            MapMode(subPage: PointSubPage(reviewing: reviewing)),
            Action.openDelete,
          ),
          (MapMode(subPage: PointDelete(reviewing: reviewing)), null),
        );
      }
    });

    test('its YES and NO menu takes L3 and L4; no other left key shows but '
        'POINT> and MULTIPLE', () {
      expect(
        softKeys(const MapMode(subPage: PointDelete())).left.nonNulls
            .map((key) => key.label),
        ['POINT>', 'MULTIPLE'],
      );
    });

    test('POINT> at L1, the reviewed point under it, opens a prompt for '
        'the point to delete, its value boxed while open, as on the TSD; '
        'not with MULTIPLE on', () {
      const deleting = MapMode(subPage: PointDelete(reviewing: 3));
      final three = [
        for (final i in [1, 2, 3])
          Waypoint(
            index: i,
            position: Place(lon: 24, lat: 68 + i / 100),
          ),
      ];
      expect(softKeys(deleting).left[0]?.label, 'POINT>\nW03');
      final asking = step(deleting, Action.togglePointPrompt).$1;
      expect(
        asking,
        const MapMode(
          subPage: PointDelete(reviewing: 3, prompt: PointPrompt.point),
        ),
      );
      expect(softKeys(asking).left[0]?.display, KeyDisplay.entering);
      expect(status(asking, three, date: date), isA<TextPrompt>());
      expect(
        enterText(asking, three, 'W01').$1,
        const MapMode(subPage: PointDelete(reviewing: 1)),
      );
      expect(step(asking, Action.togglePointPrompt).$1, deleting);
      expect(
        softKeys(const MapMode(subPage: PointDelete(many: {}))).left[0],
        isNull,
      );
    });

    test('NO leaves it, keeping the reviewed waypoint', () {
      expect(
        step(
          const MapMode(subPage: PointDelete(reviewing: 1)),
          Action.abortDelete,
        ),
        (const MapMode(subPage: PointSubPage(reviewing: 1)), null),
      );
    });

    test('YES deletes the reviewed waypoint, from every route too, and leaves '
        'it', () {
      final (mode, waypoints, routes, navigation) = confirmDelete(
        const MapMode(subPage: PointDelete(reviewing: 1)),
        [lunch, kyla],
        Routes().withRoute([2, 1, 2]).withSequence(3, [1, 2]),
        const Navigation(leg: 2, direct: 1),
      );
      expect(mode, const MapMode(subPage: PointSubPage()));
      expect(waypoints, [kyla]);
      expect(routes.route, [2, 2]);
      expect(routes.sequences[3], [2]);
      expect(navigation, const Navigation(leg: 1));
    });

    test('YES does nothing while no waypoint is reviewed', () {
      final (mode, waypoints, routes, _) = confirmDelete(
        const MapMode(subPage: PointDelete()),
        [lunch],
        Routes().withRoute([1]),
        const Navigation(),
      );
      expect(mode, const MapMode(subPage: PointDelete()));
      expect(waypoints, [lunch]);
      expect(routes.route, [1]);
    });

    test('a tap on a waypoint reviews it, shown in the status window', () {
      const deleting = MapMode(subPage: PointDelete());
      expect(mapTap(deleting), MapTap.reviewWaypoint);
      final reviewing = review(deleting, 1);
      expect(reviewing, const MapMode(subPage: PointDelete(reviewing: 1)));
      expect(reviewed(reviewing), 1);
      expect(
        status(reviewing, [lunch], date: date),
        PointReview(reviewLines(lunch, here: null, date: date).join('\n')),
      );
      expect(review(reviewing, 1), reviewing);
      expect(review(reviewing, null), reviewing);
    });

    test('a review shows the elevation known of the waypoint\'s place', () {
      final reviewing = review(const MapMode(subPage: PointDelete()), 1);
      expect(
        status(
          reviewing,
          [lunch],
          date: date,
          elevations: {lunch.position: 512},
        ),
        PointReview(
          reviewLines(lunch, here: null, date: date, elevation: 512).join('\n'),
        ),
      );
    });

    test('pressing POINT closes the sub-page', () {
      expect(
        step(
          const MapMode(subPage: PointDelete(reviewing: 1)),
          Action.togglePoint,
        ),
        (const MapMode(), null),
      );
    });
  });

  group('the ROUTE sub-page', () {
    const rte = MapMode(subPage: RouteSubPage());
    const add = MapMode(subPage: RouteSubPage(format: RouteFormat.add));
    const del = MapMode(subPage: RouteSubPage(format: RouteFormat.delete));
    const dir = MapMode(subPage: RouteSubPage(format: RouteFormat.direct));
    const draw = MapMode(subPage: RouteSubPage(format: RouteFormat.draw));

    (Mode, List<int>) edit((Mode, List<int>, Navigation) result) =>
        (result.$1, result.$2);

    test('with a peek, the route window holds that many more entries past '
        'each end, none beyond the route; its scroll stops with END at the '
        'top', () {
      final rows = routeWindow(
        rte,
        [1, 2, 3, 4, 5],
        const Navigation(),
        name: 'A',
        peek: 1,
      )!.rows;
      expect(rows.map((row) => row?.label), [
        'W05',
        'W04',
        'W03',
        'W02',
        'W01',
        null,
      ]);
      expect(listScroll(rte, [1, 2, 3, 4, 5], 0), (at: 0, last: 2));
    });

    void expectEdit((Mode, List<int>) result, Mode mode, List<int> route) {
      expect(result.$1, mode);
      expect(result.$2, route);
    }

    final waypoints = [
      for (var i = 1; i <= 6; i++)
        Waypoint(index: i, position: const Place(lon: 24, lat: 68)),
    ];

    test('POINT at B2 and ROUTE at B3 in the bottom row, ROUTE boxed while '
        'open, and pressing it switches between them', () {
      expect(softKeys(const MapMode()).bottom.map((k) => k?.label), [
        null,
        'POINT',
        'ROUTE',
        'UTIL',
      ]);
      expect(softKeys(rte).bottom[2], (
        label: 'ROUTE',
        opens: Opens.subPage,
        display: KeyDisplay.boxed,
        action: Action.toggleRoute,
      ));
      expect(softKeys(rte).bottom[1]!.display, KeyDisplay.plain);
      expect(step(const MapMode(), Action.toggleRoute), (rte, null));
      expect(step(rte, Action.toggleRoute), (const MapMode(), null));
      expect(step(const MapMode(subPage: PointSubPage()), Action.toggleRoute), (
        rte,
        null,
      ));
      expect(step(add, Action.togglePoint), (
        const MapMode(subPage: PointSubPage()),
        null,
      ));
    });

    test('ADD at L2, DRAW at L3, DEL at L4 and DIR at L5, each boxed in its '
        'format', () {
      SoftKeySpec key(String label, KeyDisplay display, Action action) => (
        label: label,
        opens: Opens.nothing,
        display: display,
        action: action,
      );
      expect(softKeys(rte).left.sublist(1, 5), [
        key('ADD', KeyDisplay.plain, Action.toggleAdd),
        key('DRAW', KeyDisplay.plain, Action.toggleRouteDraw),
        key('DEL', KeyDisplay.plain, Action.toggleRouteDelete),
        key('DIR', KeyDisplay.plain, Action.toggleRouteDirect),
      ]);
      expect(softKeys(add).left[1]!.display, KeyDisplay.boxed);
      expect(softKeys(del).left[3]!.display, KeyDisplay.boxed);
      expect(softKeys(draw).left[2]!.display, KeyDisplay.boxed);
      expect(softKeys(dir).left[4]!.display, KeyDisplay.boxed);
    });

    test('DRAW enters its format and leaves it, one format at a time, ending '
        'the review', () {
      expect(step(rte, Action.toggleRouteDraw).$1, draw);
      expect(step(draw, Action.toggleRouteDraw).$1, rte);
      expect(step(add, Action.toggleRouteDraw).$1, draw);
      expect(step(draw, Action.toggleAdd).$1, add);
      expect(step(review(rte, 2), Action.toggleRouteDraw).$1, draw);
    });

    test('in DRAW format, the next waypoint\'s empty review window shows', () {
      expect(
        status(draw, waypoints, date: date),
        PointReview(nextPointLines('W07').join('\n')),
      );
    });

    test('in DRAW format, a tap clear of every waypoint drops one there at '
        'the route\'s end, staying in DRAW format', () {
      const here = Place(lon: 24.5, lat: 68.5);
      expect(mapTap(draw), MapTap.drawPoint);
      final (mode, points, route) = drawPoint(
        draw,
        waypoints,
        [1, 2],
        here,
        null,
      );
      expect(points, addWaypoint(waypoints, here));
      expect(route, [1, 2, 7]);
      expect(mode, draw);
    });

    test('in DRAW format, a tap on a waypoint puts it at the route\'s end, '
        'adding no waypoint', () {
      final (mode, points, route) = drawPoint(
        draw,
        waypoints,
        [1, 2],
        const Place(lon: 24, lat: 68),
        1,
      );
      expect(points, waypoints);
      expect(route, [1, 2, 1]);
      expect(mode, draw);
    });

    test('in DRAW format, a tap on the route\'s last point does nothing', () {
      final route = [1, 2];
      expect(
        drawPoint(draw, waypoints, route, const Place(lon: 24, lat: 68), 2),
        (draw, waypoints, route),
      );
    });

    test('in DRAW format, the route window keeps the route\'s end in view', () {
      final (mode, _, route) = drawPoint(
        draw,
        waypoints,
        [1, 2, 3, 4],
        const Place(lon: 24, lat: 68),
        5,
      );
      expect(
        routeWindow(
          mode,
          route,
          const Navigation(),
          name: 'A',
        )!.rows.take(2).map((row) => row?.label),
        ['END', 'W05'],
      );
    });

    test('ADD and DEL each enter their format and leave it, one at a time', () {
      expect(step(rte, Action.toggleAdd).$1, add);
      expect(step(add, Action.toggleAdd).$1, rte);
      expect(step(rte, Action.toggleRouteDelete).$1, del);
      expect(step(del, Action.toggleRouteDelete).$1, rte);
      expect(step(add, Action.toggleRouteDelete).$1, del);
      expect(step(del, Action.toggleAdd).$1, add);
    });

    test('the right column has only the scroll arrows, at R1 and R6', () {
      expect(softKeys(rte).right.map((k) => k?.label), [
        pagingUp,
        null,
        null,
        null,
        null,
        pagingDown,
      ]);
    });

    test('the route window lists the route from R5 up, the first point at '
        'the bottom, the reviewed point boxed', () {
      final window = routeWindow(
        const MapMode(subPage: RouteSubPage(reviewing: 2)),
        [1, 2],
        const Navigation(),
        name: 'B',
      )!;
      expect(window.title, 'B');
      expect(window.rows, [
        null,
        (
          label: 'END',
          display: KeyDisplay.disabled,
          underline: Underline.none,
          position: 2,
        ),
        (
          label: 'W02',
          display: KeyDisplay.boxed,
          underline: Underline.none,
          position: 1,
        ),
        (
          label: 'W01',
          display: KeyDisplay.plain,
          underline: Underline.underlined,
          position: 0,
        ),
      ]);
      expect(
        routeWindow(const MapMode(), [1], const Navigation(), name: 'A'),
        isNull,
      );
    });

    test('the point navigation heads to is underlined', () {
      List<Underline?> underlines(Navigation navigation) => [
        for (final row in routeWindow(
          rte,
          [1, 2, 3],
          navigation,
          name: 'A',
        )!.rows)
          row?.underline,
      ];
      expect(underlines(const Navigation(leg: 1)), [
        Underline.none,
        Underline.none,
        Underline.underlined,
        Underline.none,
      ]);
      expect(underlines(const Navigation(direct: 3)), [
        Underline.none,
        Underline.underlined,
        Underline.none,
        Underline.none,
      ]);
      expect(underlines(const Navigation(direct: 4)), [
        Underline.none,
        Underline.none,
        Underline.none,
        Underline.none,
      ]);
    });

    test('END follows the last point, disabled but in ADD format with a '
        'point chosen', () {
      expect(
        routeWindow(rte, [], const Navigation(), name: 'A')!.rows.last?.display,
        KeyDisplay.disabled,
      );
      expect(
        routeWindow(add, [], const Navigation(), name: 'A')!.rows.last?.display,
        KeyDisplay.disabled,
      );
      expect(
        routeWindow(
          review(add, 1),
          [],
          const Navigation(),
          name: 'A',
        )!.rows.last,
        (
          label: 'END',
          display: KeyDisplay.plain,
          underline: Underline.none,
          position: 0,
        ),
      );
      expect(
        routeWindow(add, [1], const Navigation(), name: 'A')!.rows[2]?.label,
        'END',
      );
    });

    test('entering ADD format with the last point in view scrolls to END', () {
      const route = [1, 2, 3, 4];
      String? top(Mode mode) => routeWindow(
        mode,
        route,
        const Navigation(),
        name: 'A',
      )!.rows.first?.label;
      expect(top(step(rte, Action.toggleAdd, route: route).$1), 'END');
      const back = MapMode(subPage: RouteSubPage(scroll: 0));
      expect(top(step(back, Action.toggleAdd, route: [...route, 5]).$1), 'W04');
    });

    test('swipes scroll the window through the route, no further', () {
      const route = [1, 2, 3, 4, 5];
      final (forward, _) = step(rte, Action.scrollRouteForward, route: route);
      expect(
        routeWindow(
          forward,
          route,
          const Navigation(),
          name: 'A',
        )!.rows.map((r) => r?.label),
        ['W05', 'W04', 'W03', 'W02'],
      );
      expect(step(forward, Action.scrollRouteBack, route: route).$1, rte);
      expect(step(rte, Action.scrollRouteBack, route: route).$1, rte);
      final (withEnd, _) = step(
        forward,
        Action.scrollRouteForward,
        route: route,
      );
      expect(
        step(withEnd, Action.scrollRouteForward, route: route).$1,
        withEnd,
      );
      expect(
        routeWindow(
          withEnd,
          route,
          const Navigation(),
          name: 'A',
        )!.rows.first?.label,
        'END',
      );
    });

    test('the arrows at R1 and R6 go to the next or previous page of four '
        'from wherever a swipe left the window, no further than the ends', () {
      final route = [for (var i = 1; i <= 9; i++) i];
      List<String?> shown(Mode mode) => routeWindow(
        mode,
        route,
        const Navigation(),
        name: 'A',
      )!.rows.map((r) => r?.label).toList();
      final right = softKeys(rte).right;
      final forward = right.first!.action, back = right.last!.action;
      final (second, _) = step(rte, forward, route: route);
      expect(shown(second), ['W08', 'W07', 'W06', 'W05']);
      final (swiped, _) = step(rte, Action.scrollRouteForward, route: route);
      expect(shown(step(swiped, forward, route: route).$1), [
        'W08',
        'W07',
        'W06',
        'W05',
      ]);
      final (last, _) = step(second, forward, route: route);
      expect(shown(last), ['END', 'W09', 'W08', 'W07']);
      expect(step(last, forward, route: route).$1, last);
      expect(shown(step(last, back, route: route).$1), [
        'W08',
        'W07',
        'W06',
        'W05',
      ]);
      expect(shown(step(swiped, back, route: route).$1), shown(rte));
      expect(step(rte, back, route: route).$1, rte);
    });

    test('outside a format, a tap reviews a route point, or a direct '
        'route\'s point, shown in the status window; a tap on any other '
        'waypoint does nothing, and one clear of every waypoint ends the '
        'review', () {
      const route = [1, 2];
      expect(mapTap(rte), MapTap.pickOnRoute);
      final reviewing = pickOnRoute(rte, route, const Navigation(), 2);
      expect(reviewed(reviewing), 2);
      expect(
        status(reviewing, waypoints, date: date, route: route),
        PointReview(
          routeReviewLines(waypoints[1], here: null, date: date).join('\n'),
        ),
      );
      expect(
        reviewed(pickOnRoute(rte, route, const Navigation(direct: 5), 5)),
        5,
      );
      expect(pickOnRoute(reviewing, route, const Navigation(), 5), reviewing);
      expect(pickOnRoute(reviewing, route, const Navigation(), null), rte);
    });

    test('in ADD format, a tap chooses a waypoint off the route to add, its '
        'label highlighted and END enabled, with no review; a tap on a '
        'route point does nothing', () {
      const route = [1, 2];
      expect(mapTap(add), MapTap.pickOnRoute);
      final choosing = pickOnRoute(add, route, const Navigation(), 3);
      expect(highlighted(choosing), {3});
      expect(
        routeWindow(
          choosing,
          route,
          const Navigation(),
          name: 'A',
        )!.rows[1]?.display,
        KeyDisplay.plain,
      );
      expect(status(choosing, waypoints, date: date, route: route), isNull);
      expect(pickOnRoute(choosing, route, const Navigation(), 1), choosing);
      expect(pickOnRoute(add, route, const Navigation(), 2), add);
    });

    test('in ADD format, POINT> at L1, the chosen point under it, opens a '
        'prompt for a point, its value boxed while it is open', () {
      const asking = MapMode(
        subPage: RouteSubPage(
          format: RouteFormat.add,
          prompt: PointPrompt.point,
        ),
      );
      expect(softKeys(add).left[0], (
        label: 'POINT>',
        opens: Opens.nothing,
        display: KeyDisplay.plain,
        action: Action.togglePointPrompt,
      ));
      expect(
        softKeys(
          const MapMode(
            subPage: RouteSubPage(format: RouteFormat.add, reviewing: 3),
          ),
        ).left[0]?.label,
        'POINT>\nW03',
      );
      expect(step(add, Action.togglePointPrompt).$1, asking);
      expect(softKeys(asking).left[0]?.display, KeyDisplay.entering);
      expect(step(asking, Action.togglePointPrompt).$1, add);
      expect(
        status(asking, waypoints, date: date),
        const TextPrompt(
          prompt: 'POINT:',
          limit: indexLimit,
          initial: 'W',
          keys: PromptKeys.digits,
        ),
      );
    });

    test('in ADD format, entering the index of a waypoint off the route '
        'chooses it; one on the route, or naming none, just closes the '
        'prompt', () {
      const route = [1, 2];
      const asking = MapMode(
        subPage: RouteSubPage(
          format: RouteFormat.add,
          prompt: PointPrompt.point,
        ),
      );
      for (final text in ['W03', 'w3', '3']) {
        expect(enterText(asking, waypoints, text, route: route), (
          const MapMode(
            subPage: RouteSubPage(format: RouteFormat.add, reviewing: 3),
          ),
          waypoints,
        ));
      }
      for (final text in ['W02', 'W09', 'lunch']) {
        expect(enterText(asking, waypoints, text, route: route), (
          add,
          waypoints,
        ));
      }
    });

    test('entering or leaving ADD format ends the review or the choice', () {
      expect(step(review(rte, 1), Action.toggleAdd).$1, add);
      expect(step(review(add, 3), Action.toggleAdd).$1, rte);
      expect(step(review(add, 3), Action.toggleRouteDelete).$1, del);
      expect(step(review(rte, 1), Action.toggleRouteDelete).$1, review(del, 1));
    });

    test('in ADD format, a route slot takes the chosen waypoint, the '
        'point there moving one later, staying in ADD format', () {
      final reviewing = pickOnRoute(add, [1, 2], const Navigation(), 3);
      expectEdit(
        edit(pressRouteSlot(reviewing, [1, 2], const Navigation(), 2)),
        add,
        [1, 2, 3],
      );
      expectEdit(
        edit(pressRouteSlot(reviewing, [1, 2], const Navigation(), 0)),
        add,
        [3, 1, 2],
      );
      expectEdit(
        edit(pressRouteSlot(add, [1, 2], const Navigation(), 2)),
        add,
        [1, 2],
      );
    });

    test('outside a format, a route slot reviews its point', () {
      expect(
        pressRouteSlot(rte, [1, 2], const Navigation(), 1).$1,
        review(rte, 2),
      );
    });

    test('in DEL format, a route slot or a tap on a route point takes the '
        'point out of the route, staying in DEL format; END does nothing', () {
      expectEdit(
        edit(pressRouteSlot(del, [1, 2, 1], const Navigation(), 2)),
        del,
        [1, 2],
      );
      expectEdit(
        edit(pressRouteSlot(del, [1, 2], const Navigation(), 2)),
        del,
        [1, 2],
      );
      expect(mapTap(del), MapTap.leaveRoute);
      expectEdit(
        edit(leaveRouteAt(del, [1, 2, 1], const Navigation(), 1)),
        del,
        [2],
      );
    });

    test('DIR enters DIR format and leaves it, as does leaving the '
        'sub-page', () {
      expect(step(rte, Action.toggleRouteDirect).$1, dir);
      expect(step(dir, Action.toggleRouteDirect).$1, rte);
      expect(
        step(step(dir, Action.toggleRoute).$1, Action.toggleRoute).$1,
        rte,
      );
    });

    test('in DIR format, a tap on a waypoint off the route sets a direct '
        'route to it and leaves DIR format', () {
      const navigation = Navigation(leg: 1);
      expect(mapTap(dir), MapTap.directTo);
      expect(directTo(dir, navigation, [1, 2], 4), (
        rte,
        const Navigation(leg: 1, direct: 4),
      ));
    });

    test('in DIR format, choosing a route point makes it the next in the '
        'sequence, with no direct route, as on the TSD', () {
      const navigation = Navigation(leg: 1, direct: 7);
      expect(directTo(dir, navigation, [1, 2, 3], 3), (
        rte,
        const Navigation(leg: 2),
      ));
      expect(directTo(dir, navigation, [1, 2, 3], 1), (
        rte,
        const Navigation(),
      ));
      final (mode, route, next) = pressRouteSlot(dir, [1, 2], navigation, 0);
      expect(mode, rte);
      expect(route, [1, 2]);
      expect(next, const Navigation());
    });

    test('ADD does not put a point into a route that has it already, as on '
        'the TSD', () {
      final chosen = review(add, 2);
      final (mode, route, navigation) = pressRouteSlot(
        chosen,
        [1, 2],
        const Navigation(),
        0,
      );
      expect(mode, chosen);
      expect(route, [1, 2]);
      expect(navigation, const Navigation());
    });

    test('route edits keep navigation heading to the same point', () {
      const navigation = Navigation(leg: 1);
      expect(
        pressRouteSlot(review(add, 3), [1, 2], navigation, 0).$3,
        const Navigation(leg: 2),
      );
      expect(
        pressRouteSlot(del, [1, 2, 3], const Navigation(leg: 2), 0).$3,
        navigation,
      );
      expect(
        leaveRouteAt(del, [1, 2, 1, 3], const Navigation(leg: 3), 1).$3,
        navigation,
      );
    });

    test('in DEL format, a tap on a point off the route stays in DEL '
        'format', () {
      expectEdit(edit(leaveRouteAt(del, [1, 2], const Navigation(), 3)), del, [
        1,
        2,
      ]);
    });
  });

  group('reviewing a waypoint', () {
    final lunch = Waypoint(
      index: 1,
      position: const Place(lon: 24.0921, lat: 68.17315),
      label: 'LUNCH',
    );

    test('on the POINT sub-page, a tap on it reviews it, and neither a '
        'second tap nor one clear of every waypoint stops', () {
      final reviewing = review(const MapMode(subPage: PointSubPage()), 1);
      expect(reviewing, const MapMode(subPage: PointSubPage(reviewing: 1)));
      expect(review(reviewing, null), reviewing);
      expect(review(reviewing, 1), reviewing);
    });

    test('the POINT sub-page and its DEL and EDIT formats always review a '
        'point while there is one', () {
      for (final page in const <SubPage>[
        PointSubPage(prompt: PointPrompt.point),
        PointDelete(),
        PointEdit(),
      ]) {
        final kept = keepReviewing(MapMode(subPage: page), 3);
        expect(reviewed(kept), 3);
        expect(keepReviewing(kept, 4), kept);
      }
      expect(
        keepReviewing(const MapMode(subPage: PointSubPage()), 3),
        const MapMode(subPage: PointSubPage(reviewing: 3)),
      );
      const choosingMany = MapMode(subPage: PointDelete(many: {}));
      expect(keepReviewing(choosingMany, 3), choosingMany);
      const route = MapMode(subPage: RouteSubPage());
      expect(keepReviewing(route, 3), route);
    });

    test('shows it in the status window', () {
      const here = Place(lon: 24.0921, lat: 68.0921);
      expect(
        status(
          const MapMode(subPage: PointSubPage(reviewing: 1)),
          [lunch],
          here: here,
          date: date,
        ),
        PointReview(reviewLines(lunch, here: here, date: date).join('\n')),
      );
    });

    test('on the ROUTE sub-page, shows the cut-down review, measuring a '
        'route point ahead along the route; on the POINT sub-page, the full '
        'review, straight', () {
      const here = Place(lon: 24.0921, lat: 68.0921);
      final start = Waypoint(index: 2, position: const Place(lon: 24, lat: 68));
      final waypoints = [lunch, start];
      Status? reviewIn(SubPage subPage) => status(
        MapMode(subPage: subPage),
        waypoints,
        here: here,
        date: date,
        route: const [2, 1],
        navigation: const Navigation(),
      );
      expect(
        reviewIn(const RouteSubPage(reviewing: 1)),
        PointReview(
          routeReviewLines(
            lunch,
            here: here,
            date: date,
            via: [start.position],
          ).join('\n'),
        ),
      );
      expect(
        reviewIn(const PointSubPage(reviewing: 1)),
        PointReview(reviewLines(lunch, here: here, date: date).join('\n')),
      );
    });

    test('marks it reviewed', () {
      expect(reviewed(const MapMode(subPage: PointSubPage(reviewing: 1))), 1);
      expect(reviewed(const MapMode(subPage: PointSubPage())), isNull);
    });

    test('pauses in ADD format, coming back on leaving it, however far a '
        'point got, and ends on closing the sub-page', () {
      const reviewing = MapMode(subPage: PointSubPage(reviewing: 1));
      final adding = step(reviewing, Action.toggleAdd).$1;
      expect(adding, const MapMode(subPage: PointAdd(reviewed: 1)));
      expect(reviewed(adding), isNull);
      expect(step(adding, Action.toggleAdd).$1, reviewing);
      final (naming, _) = drop(adding, const [], const Place(lon: 0, lat: 0));
      expect(step(naming, Action.toggleAdd).$1, reviewing);
      final keying = step(adding, Action.toggleKeyPoint).$1;
      expect(step(keying, Action.toggleAdd).$1, reviewing);
      expect(step(reviewing, Action.togglePoint).$1, const MapMode());
    });
  });

  group('the EDIT format', () {
    const here = Place(lon: 24.1, lat: 68.0);
    const one = [Waypoint(index: 1, position: here, label: 'LUNCH')];
    const point = MapMode(subPage: PointSubPage(reviewing: 1));
    const edit = MapMode(subPage: PointEdit(reviewing: 1));

    test('EDIT at L3 on the POINT sub-page enters it, boxed, and leaves it, '
        'the review kept', () {
      expect(softKeys(point).left[2], (
        label: 'EDIT',
        opens: Opens.nothing,
        display: KeyDisplay.plain,
        action: Action.toggleEdit,
      ));
      expect(step(point, Action.toggleEdit).$1, edit);
      expect(softKeys(edit).left[2]?.display, KeyDisplay.boxed);
      expect(step(edit, Action.toggleEdit).$1, point);
      expect(mapTap(edit), MapTap.reviewWaypoint);
      expect(review(edit, 2), const MapMode(subPage: PointEdit(reviewing: 2)));
      expect(softKeys(edit).bottom[1]?.display, KeyDisplay.boxed);
    });

    test('TYPE> at L1, the reviewed point\'s type under it, prompts for its '
        'type, then its label, staying in EDIT format', () {
      expect(softKeys(edit, waypoints: one).left[0], (
        label: 'TYPE>\nWAYPOINT',
        opens: Opens.nothing,
        display: KeyDisplay.plain,
        action: Action.editType,
      ));
      final (typing, _) = step(edit, Action.editType);
      expect(
        typing,
        const MapMode(subPage: PointEdit(reviewing: 1, field: PointField.type)),
      );
      expect(
        softKeys(typing, waypoints: one).left[0]?.display,
        KeyDisplay.entering,
      );
      expect(mapTap(typing), isNull);
      expect(
        status(typing, one, date: date),
        const ChoicePrompt(
          prompt: 'W01 TYPE:',
          choices: [
            'START',
            'BREAK',
            'END',
            'NIGHT STOP',
            'PARKING',
            'WAYPOINT',
          ],
        ),
      );
      final (labeling, retyped) = choose(typing, one, PointType.rest.index);
      expect(retyped.single.type, PointType.rest);
      expect(
        status(labeling, retyped, date: date),
        const TextPrompt(
          prompt: 'W01 LABEL:',
          limit: labelLimit,
          initial: 'LUNCH',
        ),
      );
      final (done, named) = enterText(labeling, retyped, 'dinner');
      expect(done, edit);
      expect(named.single.label, 'DINNER');
      expect(named.single.type, PointType.rest);
    });

    test('TYPE> does nothing with no point reviewed', () {
      const none = MapMode(subPage: PointEdit());
      expect(step(none, Action.editType).$1, none);
      expect(softKeys(none).left[0]?.label, 'TYPE>');
    });
  });

  group('keying in a waypoint', () {
    const here = Place(lon: 24.1, lat: 68.0);
    const one = [Waypoint(index: 1, position: here)];
    const add = MapMode(subPage: PointAdd());
    const draft = (type: PointType.waypoint, label: '');
    const typing = MapMode(subPage: PointAdd(keyed: draft));

    test('TYPE> at L1 in ADD format starts it, its value boxed while it '
        'runs, and stops it', () {
      expect(softKeys(add).left[0]?.label, 'TYPE>');
      expect(step(add, Action.toggleKeyPoint).$1, typing);
      expect(softKeys(typing).left[0]?.label, 'TYPE>\nWAYPOINT');
      expect(softKeys(typing).left[0]?.display, KeyDisplay.entering);
      expect(step(typing, Action.toggleKeyPoint).$1, add);
    });

    test('asks for the type, then the label, then the place, starting from '
        'the phone\'s, as on the TSD; the point is made only at the end, '
        'under review', () {
      expect(
        status(typing, one, date: date),
        ChoicePrompt(
          prompt: 'W02 TYPE:',
          choices: [for (final type in PointType.values) type.text],
        ),
      );
      expect(mapTap(typing), isNull);
      final (labeling, afterType) = choose(typing, one, PointType.rest.index);
      expect(afterType, one);
      expect(
        status(labeling, one, date: date),
        const TextPrompt(prompt: 'W02 LABEL:', limit: labelLimit),
      );
      final (placing, afterLabel) = enterText(labeling, one, 'lunch');
      expect(afterLabel, one);
      expect(
        status(placing, one, here: here, date: date),
        TextPrompt(
          prompt: 'W02 LAT/LONG:',
          limit: 21,
          initial: latLonText(here),
        ),
      );
      final (done, waypoints) = enterText(placing, one, 'N680600E0240600');
      expect(done, const MapMode(subPage: PointSubPage(reviewing: 2)));
      final made = waypoints.last;
      expect(made.index, 2);
      expect(made.type, PointType.rest);
      expect(made.label, 'LUNCH');
      expect(made.position.lat, closeTo(68.1, 1e-6));
      expect(made.position.lon, closeTo(24.1, 1e-6));
    });

    test('the place can be another point\'s, by its number, or a tap on '
        'the map', () {
      const placing = MapMode(
        subPage: PointAdd(keyed: draft, field: PointField.place),
      );
      expect(enterText(placing, one, 'W01').$2.last.position, here);
      expect(mapTap(placing), MapTap.dropWaypoint);
      const there = Place(lon: 25, lat: 69);
      final (mode, waypoints) = drop(placing, one, there);
      expect(mode, const MapMode(subPage: PointSubPage(reviewing: 2)));
      expect(waypoints.last.position, there);
    });

    test('a place it cannot read keeps the prompt open and makes '
        'nothing', () {
      const placing = MapMode(
        subPage: PointAdd(keyed: draft, field: PointField.place),
      );
      expect(enterText(placing, one, 'N99'), (placing, one));
    });
  });

  group('dropping a waypoint', () {
    const here = Place(lon: 24.1, lat: 68.0);
    const one = [Waypoint(index: 1, position: here)];

    test('adds it and prompts for its type, the types listed', () {
      final (mode, waypoints) = drop(
        const MapMode(subPage: PointAdd()),
        one,
        here,
      );
      expect(waypoints.map((w) => w.indexText), ['W01', 'W02']);
      expect(mode, const MapMode(subPage: PointAdd(naming: 2)));
      expect(
        status(mode, waypoints, date: date),
        const ChoicePrompt(
          prompt: 'W02 TYPE:',
          choices: [
            'START',
            'BREAK',
            'END',
            'NIGHT STOP',
            'PARKING',
            'WAYPOINT',
          ],
        ),
      );
    });

    test('choosing a type sets it and prompts for the label', () {
      final (mode, waypoints) = choose(
        const MapMode(subPage: PointAdd(naming: 1)),
        one,
        PointType.night.index,
      );
      expect(waypoints.single.type, PointType.night);
      expect(
        mode,
        const MapMode(subPage: PointAdd(naming: 1, field: PointField.label)),
      );
      expect(
        status(mode, waypoints, date: date),
        const TextPrompt(prompt: 'W01 LABEL:', limit: labelLimit),
      );
    });

    test('arms no tap while the prompt is up', () {
      expect(mapTap(const MapMode(subPage: PointAdd(naming: 1))), isNull);
    });

    test('entering the label names it and leaves ADD format, reviewing '
        'it', () {
      final (mode, waypoints) = enterText(
        const MapMode(subPage: PointAdd(naming: 1, field: PointField.label)),
        one,
        'lunch',
      );
      expect(mode, const MapMode(subPage: PointSubPage(reviewing: 1)));
      expect(waypoints.single.mapText, 'LUNCH');
    });

    test('leaving ADD format closes the prompt, and the unfinished point '
        'goes', () {
      const naming = MapMode(subPage: PointAdd(naming: 1));
      final (left, _) = step(naming, Action.toggleAdd);
      expect(left, const MapMode(subPage: PointSubPage()));
      expect(leaveUnfinished(naming, left, one), isEmpty);
      final (closed, _) = step(naming, Action.togglePoint);
      expect(leaveUnfinished(naming, closed, one), isEmpty);
    });

    test('a point whose type or label is still being entered stays while '
        'its prompts do, and once finished', () {
      const typing = MapMode(subPage: PointAdd(naming: 1));
      const labeling = MapMode(
        subPage: PointAdd(naming: 1, field: PointField.label),
      );
      expect(leaveUnfinished(typing, labeling, one), one);
      const done = MapMode(subPage: PointSubPage(reviewing: 1));
      expect(leaveUnfinished(done, done, one), one);
    });
  });

  group('the zoom menu', () {
    test('ZOOM sits below the crosshairs', () {
      expect(softKeys(const MapMode()).right[2], (
        label: 'ZOOM',
        opens: Opens.nothing,
        display: KeyDisplay.plain,
        action: Action.openZoomMenu,
      ));
    });

    test('pressing ZOOM opens it in place of the right column', () {
      final (opened, _) = step(const MapMode(), Action.openZoomMenu);
      expect(opened, const MapMode(menu: OpenMenu.zoom));
      expect(softKeys(opened).right, isEmpty);
    });

    test('a tap in it closes it', () {
      expect(step(const MapMode(menu: OpenMenu.zoom), Action.closeMenu), (
        const MapMode(),
        null,
      ));
    });
  });

  group('the brightness menu', () {
    test('BRIGHT sits at L2 on the SHOW sub-page, and nowhere else', () {
      expect(softKeys(const MapMode(subPage: ShowSubPage())).left[1], (
        label: 'BRIGHT',
        opens: Opens.nothing,
        display: KeyDisplay.plain,
        action: Action.openBrightnessMenu,
      ));
      for (final subPage in [const NoSubPage(), const PointSubPage()]) {
        final keys = softKeys(MapMode(subPage: subPage));
        expect(
          [...keys.left, ...keys.right].map((k) => k?.label),
          isNot(contains('BRIGHT')),
        );
      }
    });

    test('pressing BRIGHT opens it in place of the left column, and a tap '
        'in it closes it', () {
      const show = MapMode(subPage: ShowSubPage());
      final (opened, _) = step(show, Action.openBrightnessMenu);
      expect(opened, show.copyWith(menu: OpenMenu.brightness));
      expect(softKeys(opened).left, isEmpty);
      expect(softKeys(opened).right, softKeys(show).right);
      expect(step(opened, Action.closeMenu), (show, null));
    });
  });
}

void presentPositionTests() {
  group('POSITION', () {
    const shown = MapMode(presentPosition: PresentPosition.shown);

    test('POSITION sits at L2 on the main page, boxed while on, and toggles '
        'it', () {
      expect(softKeys(const MapMode()).left[1], (
        label: 'POSITION',
        opens: Opens.nothing,
        display: KeyDisplay.plain,
        action: Action.togglePresentPosition,
      ));
      expect(softKeys(shown).left[1]?.display, KeyDisplay.boxed);
      expect(step(const MapMode(), Action.togglePresentPosition), (
        shown,
        null,
      ));
      expect(step(shown, Action.togglePresentPosition), (
        const MapMode(),
        null,
      ));
    });

    test(
      'the present position window shows ownpos in the TSD\'s layout '
      'while POSITION is on and a fix is known, blank where data is not kept',
      () {
        const here = Place(lat: 68.17315, lon: 24.0921);
        final now = DateTime.utc(2026, 12, 3, 12);
        List<String>? lines(
          Mode mode,
          Place? here, {
          double? accuracy,
          Freshness freshness = Freshness.live,
          DateTime? lastFix,
        }) => presentPositionLines(
          mode,
          here,
          accuracyM: accuracy,
          freshness: freshness,
          lastFix: lastFix,
          now: now,
        );
        expect(lines(shown, here), [
          '                               ',
          'N68 10.39 E024 5.53            ',
        ]);
        expect(lines(shown, null), isNull);
        expect(lines(const MapMode(), here), isNull);
      },
    );

    test('the present position window gives the fix\'s accuracy while it '
        'is current, and its age once it is not', () {
      const here = Place(lat: 68.17315, lon: 24.0921);
      final now = DateTime.utc(2026, 12, 3, 12);
      String first({
        double? accuracy,
        Freshness freshness = Freshness.live,
        Duration? age,
      }) => presentPositionLines(
        shown,
        here,
        accuracyM: accuracy,
        freshness: freshness,
        lastFix: age == null ? null : now.subtract(age),
        now: now,
      )!.first;
      expect(first(accuracy: 12.4), '${''.padLeft(27)}±12M');
      expect(first(accuracy: 1234), '${''.padLeft(25)}±1.2KM');
      expect(
        first(
          accuracy: 12,
          freshness: Freshness.stale,
          age: const Duration(seconds: 45),
        ).trim(),
        'LAST 45 S',
      );
      expect(
        first(
          freshness: Freshness.stale,
          age: const Duration(minutes: 4),
        ).trim(),
        'LAST 4 MIN',
      );
      expect(
        first(freshness: Freshness.stale, age: const Duration(hours: 2)).trim(),
        'LAST 2 H',
      );
    });

    test('the present position window shows on neither the POINT nor the '
        'ROUTE sub-page', () {
      List<String>? lines(SubPage subPage) => presentPositionLines(
        shown.copyWith(subPage: subPage),
        const Place(lat: 68, lon: 24),
        accuracyM: null,
        freshness: Freshness.live,
        lastFix: null,
        now: DateTime.utc(2026, 12, 7),
      );
      for (final subPage in [
        const PointSubPage(),
        const PointAdd(),
        const PointEdit(reviewing: 1),
        const PointDelete(),
        const RouteSubPage(),
      ]) {
        expect(lines(subPage), isNull, reason: '$subPage');
      }
      expect(lines(const ShowSubPage()), isNotNull);
    });
  });
}

void waypointStatusTests() {
  group('the waypoint status window', () {
    final waypoints = [
      Waypoint(index: 1, position: const Place(lon: 24, lat: 68)),
      Waypoint(index: 2, position: const Place(lon: 24, lat: 68.1)),
    ];
    const here = Place(lon: 24, lat: 68.05);
    const main = MapMode(waypointData: WaypointData.shown);

    test('shows the point navigation heads to and its distance', () {
      expect(
        waypointStatus(main, const Navigation(leg: 1), [1, 2], waypoints, here),
        (indexText: 'W02', distance: distanceKm(here, waypoints[1].position)),
      );
      expect(
        waypointStatus(main, const Navigation(direct: 1), [2], waypoints, null),
        (indexText: 'W01', distance: null),
      );
    });

    test('shows only on the main page, blank without a destination', () {
      for (final subPage in [const PointSubPage(), const RouteSubPage()]) {
        expect(
          waypointStatus(
            main.copyWith(subPage: subPage),
            const Navigation(),
            [1],
            waypoints,
            here,
          ),
          isNull,
        );
      }
      // No point to head to: the window stays, blank.
      expect(waypointStatus(main, const Navigation(), [], waypoints, here), (
        indexText: '',
        distance: null,
      ));
    });
  });
}

void routeMenuTests() {
  group('the route menu (RTM)', () {
    const rte = MapMode(
      orientation: MapOrientation.free,
      subPage: RouteSubPage(),
    );
    const rtm = RouteMenuMode(map: rte);

    test('RTM at B4 on the ROUTE sub-page opens it, a page of its own', () {
      expect(softKeys(rte).bottom[3], (
        label: 'RT MENU',
        opens: Opens.subPage,
        display: KeyDisplay.plain,
        action: Action.toggleRouteMenu,
      ));
      expect(step(rte, Action.toggleRouteMenu), (rtm, null));
    });

    test('its keys: the page arrows at B1 and B2, ROUTE boxed at partial '
        'intensity, RTM boxed, REVERSE ROUTE at R5, no others', () {
      final keys = softKeys(rtm);
      expect(keys.bottom.take(2), [
        (
          label: pagingBack,
          opens: Opens.nothing,
          display: KeyDisplay.plain,
          action: Action.pageRoutesBack,
        ),
        (
          label: pagingForward,
          opens: Opens.nothing,
          display: KeyDisplay.plain,
          action: Action.pageRoutesForward,
        ),
      ]);
      expect(keys.bottom[2], (
        label: 'ROUTE',
        opens: Opens.subPage,
        display: KeyDisplay.partial,
        action: Action.toggleRoute,
      ));
      expect(keys.bottom[3]?.display, KeyDisplay.boxed);
      expect(keys.top.nonNulls, isEmpty);
      expect(keys.left.nonNulls, isEmpty);
      expect(keys.right, [
        null,
        null,
        null,
        null,
        (
          label: 'REVERSE\nROUTE',
          opens: Opens.nothing,
          display: KeyDisplay.plain,
          action: Action.reverseRoute,
        ),
      ]);
    });

    test(
      'RTM returns to the ROUTE sub-page, and ROUTE to the main page, the map '
      'as it was',
      () {
        expect(step(rtm, Action.toggleRouteMenu), (rte, null));
        expect(step(rtm, Action.toggleRoute), (
          const MapMode(orientation: MapOrientation.free),
          null,
        ));
      },
    );

    test('NEW and DELETE choose what a press on a route does, NEW first', () {
      expect(rtm.select, RouteSelect.newRoute);
      final (deleting, _) = step(rtm, Action.selectDeleteRoute);
      expect(
        deleting,
        const RouteMenuMode(map: rte, select: RouteSelect.delete),
      );
      expect(step(deleting, Action.selectNewRoute), (rtm, null));
    });

    test('each route\'s box has PTS over its count and KM over its length, '
        'whole meters under 200 m, held at 999 and 999.9, and nothing '
        'without points', () {
      // A tenth of a degree of latitude is about 11.1 km.
      List<Place> north(int n, double step) => [
        for (var i = 0; i < n; i++) Place(lat: 68 + i * step, lon: 24),
      ];
      expect(routeStats(north(3, 0.1)), ['PTS', '3', '', 'KM', '22.2']);
      expect(routeStats(north(2, 0.001)), ['PTS', '2', '', 'M', '111']);
      expect(routeStats(north(1000, 0.1)), ['PTS', '999', '', 'KM', '999.9']);
      expect(routeStats([]), isEmpty);
      final waypoints = [
        for (final (i, place) in north(2, 0.1).indexed)
          Waypoint(index: i + 1, position: place),
      ];
      final columns = routeMenu(
        rtm,
        Routes().withRoute([1, 2]),
        waypoints: waypoints,
      )!;
      expect(columns[0]!.stats, routeStats(north(2, 0.1)));
      expect(columns[1]!.stats, isEmpty);
    });

    test('with a peek, holds that many more routes past each end, none '
        'beyond A or L; its scroll stops with L at the right', () {
      final columns = routeMenu(rtm, Routes(), peek: 1)!;
      expect(columns.map((c) => c?.name), [null, 'A', 'B', 'C', 'D', 'E']);
      expect(listScroll(rtm, const [], 0), (at: 0, last: 8));
    });

    test('the preview shows the current route\'s waypoints, only on the '
        'route menu', () {
      final waypoints = [
        Waypoint(index: 1, position: const Place(lat: 68, lon: 24)),
        Waypoint(index: 2, position: const Place(lat: 68.1, lon: 24)),
      ];
      final routes = Routes().withRoute([2, 1]);
      expect(routePreview(rtm, routes, waypoints), [
        waypoints[1],
        waypoints[0],
      ]);
      expect(routePreview(rte, routes, waypoints), isNull);
    });

    test('lists four routes at a time, the current boxed; swipes scroll '
        'through all twelve, no further', () {
      final routes = Routes()
          .withSequence(1, [1, 2, 3, 4, 5, 6, 7])
          .withCurrent(1);
      final columns = routeMenu(rtm, routes)!;
      expect(columns.map((c) => c!.name), ['A', 'B', 'C', 'D']);
      expect(columns[1]!.name, 'B');
      expect(columns[1]!.display, KeyDisplay.boxed);
      expect(columns[0]!.display, KeyDisplay.plain);
      var mode = rtm as Mode;
      for (var i = 0; i < 10; i++) {
        mode = step(mode, Action.scrollRoutesForward).$1;
      }
      expect(routeMenu(mode, routes)!.map((c) => c!.name), [
        'I',
        'J',
        'K',
        'L',
      ]);
      expect(step(rtm, Action.scrollRoutesBack).$1, rtm);
      expect(routeMenu(rte, routes), isNull);
    });

    test('the page arrows go to the next or previous page start, A, E or I, '
        'from wherever a swipe left it, and stop at the ends; PAGE counts '
        'the page started at or before the first route shown', () {
      List<String> names(Mode mode) => [
        for (final c in routeMenu(mode, Routes())!) c!.name,
      ];
      Mode press(Mode mode, Action action) => step(mode, action).$1;
      expect(routeMenuPage(rtm), (page: 1, pages: 3));
      final second = press(rtm, Action.pageRoutesForward);
      expect(names(second), ['E', 'F', 'G', 'H']);
      expect(routeMenuPage(second), (page: 2, pages: 3));
      final swiped = press(rtm, Action.scrollRoutesForward);
      expect(routeMenuPage(swiped), (page: 1, pages: 3));
      expect(names(press(swiped, Action.pageRoutesForward)), [
        'E',
        'F',
        'G',
        'H',
      ]);
      expect(names(press(swiped, Action.pageRoutesBack)), ['A', 'B', 'C', 'D']);
      final last = press(second, Action.pageRoutesForward);
      expect(names(last), ['I', 'J', 'K', 'L']);
      expect(press(last, Action.pageRoutesForward), last);
      expect(press(rtm, Action.pageRoutesBack), rtm);
    });

    test('in NEW, a press on a route makes it current, navigation starting '
        'at its first point, a direct route ending, even on the current '
        'route', () {
      const origin = Place(lon: 24, lat: 68);
      const going = Navigation(leg: 1, direct: 2, origin: origin);
      final routes = Routes().withRoute([1, 2]);
      final (mode, other, navigation) = pressRouteMenu(rtm, routes, going, 3);
      expect(mode, rtm);
      expect(other.current, 3);
      expect(other.sequences[0], [1, 2]);
      expect(navigation, const Navigation(origin: origin));
      expect(
        pressRouteMenu(rtm, routes, going, routes.current).$3,
        const Navigation(origin: origin),
      );
    });

    test('in DELETE, a press on a route chooses it, boxed in place of the '
        'current, for YES or NO', () {
      const deleting = RouteMenuMode(map: rte, select: RouteSelect.delete);
      final routes = Routes().withRoute([1, 2]);
      expect(routeMenu(deleting, routes)![0]!.display, KeyDisplay.boxed);
      final (chosen, same, navigation) = pressRouteMenu(
        deleting,
        routes,
        const Navigation(leg: 1),
        2,
      );
      expect(
        chosen,
        const RouteMenuMode(map: rte, select: RouteSelect.delete, deleting: 2),
      );
      expect(same, routes);
      expect(navigation, const Navigation(leg: 1));
      final columns = routeMenu(chosen, routes)!;
      expect(columns.map((c) => c!.display), [
        KeyDisplay.plain,
        KeyDisplay.plain,
        KeyDisplay.boxed,
        KeyDisplay.plain,
      ]);
      expect(columns.map((c) => c!.current), [true, false, false, false]);
    });

    test('YES empties the chosen route, navigation following; NO keeps it; '
        'either goes back to NEW', () {
      const chosen = RouteMenuMode(
        map: rte,
        select: RouteSelect.delete,
        deleting: 0,
      );
      final (mode, routes, navigation) = confirmRouteDelete(
        chosen,
        Routes().withRoute([1, 2]).withSequence(2, [3]),
        const Navigation(leg: 1),
      );
      expect(mode, rtm);
      expect(routes.route, isEmpty);
      expect(routes.sequences[2], [3]);
      expect(navigation, const Navigation());
      expect(
        confirmRouteDelete(
          chosen.copyWith(deleting: 2),
          Routes().withRoute([1, 2]),
          const Navigation(leg: 1),
        ).$3,
        const Navigation(leg: 1),
      );
      expect(step(chosen, Action.abortRouteDelete), (rtm, null));
    });

    test('REVERSE ROUTE turns the current route around, navigation heading '
        'to the same point', () {
      final (routes, navigation) = reverseRoute(
        Routes().withRoute([1, 2, 3]).withSequence(1, [4, 5]),
        const Navigation(leg: 2),
      );
      expect(routes.route, [3, 2, 1]);
      expect(routes.sequences[1], [4, 5]);
      expect(navigation, const Navigation(leg: 0));
    });
  });
}

void utilTests() {
  test('UTIL at B4 opens its sub-page from the main page and the SHOW '
      'sub-page, boxed while open, and closes it', () {
    const util = MapMode(subPage: UtilSubPage());
    expect(softKeys(const MapMode()).bottom[3], (
      label: 'UTIL',
      opens: Opens.subPage,
      display: KeyDisplay.plain,
      action: Action.toggleUtil,
    ));
    expect(softKeys(util).bottom[3]?.display, KeyDisplay.boxed);
    for (final from in [
      const MapMode(),
      const MapMode(subPage: ShowSubPage()),
    ]) {
      expect(softKeys(from).bottom[3]?.action, Action.toggleUtil);
      expect(step(from, Action.toggleUtil), (util, null));
    }
    expect(step(util, Action.toggleUtil), (const MapMode(), null));
  });

  test('DELETE MAPS at L4 gives way to its YES and NO, and comes back once '
      'they close', () {
    const util = MapMode(subPage: UtilSubPage());
    const asking = MapMode(subPage: UtilSubPage(format: UtilFormat.deleteMaps));
    expect(softKeys(util).left[3], (
      label: 'DELETE\nMAPS',
      opens: Opens.nothing,
      display: KeyDisplay.plain,
      action: Action.openDeleteMaps,
    ));
    expect(step(util, Action.openDeleteMaps), (asking, null));
    expect(softKeys(asking).left.nonNulls, isEmpty);
    expect(step(asking, Action.closeDeleteMaps), (util, null));
    expect(step(asking, Action.toggleUtil), (const MapMode(), null));
  });

  test('CONTOURS at L3, on at first, boxed while shown, and toggling them; '
      'not while DELETE MAPS asks', () {
    const util = MapMode(subPage: UtilSubPage());
    expect(softKeys(util).left[2], (
      label: 'CONTOURS',
      opens: Opens.nothing,
      display: KeyDisplay.boxed,
      action: Action.toggleContours,
    ));
    final (without, _) = step(util, Action.toggleContours);
    expect((without as MapMode).contours, Contours.hidden);
    expect(softKeys(without).left[2]?.display, KeyDisplay.plain);
    expect(step(without, Action.toggleContours), (util, null));
  });

  test('LICENSE at B2 in place of POINT, no ROUTE, and FRAME at R6, on at '
      'first, boxed while shown, and toggling it', () {
    const util = MapMode(subPage: UtilSubPage());
    final keys = softKeys(util);
    expect(keys.bottom.take(3), [
      null,
      (
        label: 'LICENSE',
        opens: Opens.subPage,
        display: KeyDisplay.plain,
        action: Action.toggleLicense,
      ),
      null,
    ]);
    expect(keys.right[5], (
      label: 'FRAME',
      opens: Opens.nothing,
      display: KeyDisplay.boxed,
      action: Action.toggleBezel,
    ));
    final (bare, _) = step(util, Action.toggleBezel);
    expect((bare as MapMode).bezel, Bezel.hidden);
    expect(softKeys(bare).right[5]?.display, KeyDisplay.plain);
    expect(step(bare, Action.toggleBezel).$1, util);
  });

  test('LICENSE opens a page of its own: LICENSE boxed, UTIL boxed at '
      'partial intensity, no others; LICENSE returns to UTIL, and UTIL to '
      'the main page, the map as it was', () {
    const util = MapMode(subPage: UtilSubPage(), grid: Grid.hidden);
    const license = LicenseMode(map: util);
    expect(step(util, Action.toggleLicense), (license, null));
    final keys = softKeys(license);
    expect(keys.bottom, [
      null,
      (
        label: 'LICENSE',
        opens: Opens.subPage,
        display: KeyDisplay.boxed,
        action: Action.toggleLicense,
      ),
      null,
      (
        label: 'UTIL',
        opens: Opens.subPage,
        display: KeyDisplay.partial,
        action: Action.toggleUtil,
      ),
    ]);
    expect([...keys.top, ...keys.left, ...keys.right].nonNulls, isEmpty);
    expect(step(license, Action.toggleLicense), (util, null));
    expect(step(license, Action.toggleUtil), (
      const MapMode(grid: Grid.hidden),
      null,
    ));
    expect(mapTap(license), isNull);
  });
}

void showTests() {
  group('the SHOW sub-page', () {
    const show = MapMode(subPage: ShowSubPage());

    test('SHOW at L1 opens it over the map from the main page and the '
        'ROUTE sub-page, boxed while open, and closes it', () {
      expect(
        softKeys(const MapMode(subPage: RouteSubPage())).left[0]?.label,
        'SHOW',
      );
      expect(softKeys(const MapMode()).left[0], (
        label: 'SHOW',
        opens: Opens.subPage,
        display: KeyDisplay.plain,
        action: Action.toggleShow,
      ));
      expect(softKeys(show).left[0]?.display, KeyDisplay.boxed);
      expect(step(const MapMode(), Action.toggleShow), (show, null));
      expect(step(show, Action.toggleShow), (const MapMode(), null));
      expect(
        step(const MapMode(subPage: RouteSubPage()), Action.toggleShow).$1,
        show,
      );
    });

    test('WAYPOINT DATA at L4, off at first, boxed while shown, and '
        'toggling it', () {
      SoftKeySpec key(String label, KeyDisplay display, Action action) => (
        label: label,
        opens: Opens.nothing,
        display: display,
        action: action,
      );
      expect(
        softKeys(show).left[3],
        key('WAYPOINT DATA', KeyDisplay.plain, Action.toggleWaypointData),
      );
      final (shown, _) = step(show, Action.toggleWaypointData);
      expect((shown as MapMode).waypointData, WaypointData.shown);
      expect(softKeys(shown).left[3]?.display, KeyDisplay.boxed);
      expect(step(shown, Action.toggleWaypointData).$1, show);
    });

    test('GRID at L3, on at first, boxed while shown, and toggling it', () {
      expect(softKeys(show).left[2], (
        label: 'GRID',
        opens: Opens.nothing,
        display: KeyDisplay.boxed,
        action: Action.toggleGrid,
      ));
      final (bare, _) = step(show, Action.toggleGrid);
      expect((bare as MapMode).grid, Grid.hidden);
      expect(softKeys(bare).left[2]?.display, KeyDisplay.plain);
      expect(step(bare, Action.toggleGrid).$1, show);
    });

    test('HUE at L5 opens the hue bar in place of the left column, and a '
        'tap in it closes it', () {
      expect(softKeys(show).left[4], (
        label: 'HUE',
        opens: Opens.nothing,
        display: KeyDisplay.plain,
        action: Action.openHueMenu,
      ));
      final (opened, _) = step(show, Action.openHueMenu);
      expect(opened, show.copyWith(menu: OpenMenu.hue));
      expect(softKeys(opened).left, isEmpty);
      expect(softKeys(opened).right, softKeys(show).right);
      expect(step(opened, Action.closeMenu), (show, null));
    });

    test('the right column is the main page\'s, R4 to R6 empty', () {
      expect(softKeys(show).right, softKeys(const MapMode()).right);
    });

    test('POSITION is not on it', () {
      expect(
        softKeys(show).left.map((k) => k?.label),
        isNot(contains('POSITION')),
      );
    });

    test(
      'the waypoint status shows on it, and only while WAYPOINT DATA is on',
      () {
        final waypoints = [
          Waypoint(index: 1, position: const Place(lon: 24, lat: 68)),
        ];
        ({String indexText, double? distance})? statusIn(MapMode mode) =>
            waypointStatus(mode, const Navigation(), [1], waypoints, null);
        expect(statusIn(show), isNull);
        expect(statusIn(show.copyWith(waypointData: WaypointData.shown)), (
          indexText: 'W01',
          distance: null,
        ));
      },
    );

    test('changing sub-page or page closes an open ZOOM or BRIGHT bar', () {
      final brightness = show.copyWith(menu: OpenMenu.brightness);
      expect(step(brightness, Action.toggleShow).$1, const MapMode());
      const zoom = MapMode(menu: OpenMenu.zoom);
      expect(
        step(zoom, Action.togglePoint).$1,
        const MapMode(subPage: PointSubPage()),
      );
      expect(step(zoom, Action.toggleShow).$1, show);
      expect(
        step(
          const MapMode(subPage: RouteSubPage(), menu: OpenMenu.zoom),
          Action.toggleRouteMenu,
        ).$1,
        const RouteMenuMode(map: MapMode(subPage: RouteSubPage())),
      );
    });

    test('a tap on the map does nothing on it', () {
      expect(mapTap(show), isNull);
    });
  });
}

void pointMenuTests() {
  group('the point menu (PT MENU)', () {
    const point = MapMode(
      orientation: MapOrientation.free,
      subPage: PointSubPage(),
    );
    const ptm = PointMenuMode(map: point);
    final date = DateTime.utc(2026);
    List<Waypoint> numbered(int count) => [
      for (var i = 1; i <= count; i++)
        Waypoint(
          index: i,
          position: Place(lon: 24, lat: 68 + i / 100),
        ),
    ];

    test('with a peek, holds that many more waypoints past each end, none '
        'beyond the list; its scroll goes to the last page start', () {
      final waypoints = numbered(8);
      final rows = pointMenu(ptm, waypoints, here: null, date: date, peek: 1)!;
      expect(rows.map((row) => row?.index), [null, 1, 2, 3, 4, 5, 6, 7]);
      expect(listScroll(ptm, const [], 8), (at: 0, last: 6));
    });

    test('PT MENU at B4 on the POINT sub-page opens it, a page of its own', () {
      for (final subPage in [
        const PointSubPage(),
        const PointAdd(),
        const PointEdit(),
        const PointDelete(),
      ]) {
        final map = point.copyWith(subPage: subPage);
        expect(softKeys(map).bottom[3], (
          label: 'PT MENU',
          opens: Opens.subPage,
          display: KeyDisplay.plain,
          action: Action.togglePointMenu,
        ));
        expect(step(map, Action.togglePointMenu).$1, PointMenuMode(map: map));
      }
    });

    test('its keys: the page arrows at T1 and T2, POINT boxed at partial '
        'intensity, PT MENU boxed, no others', () {
      final keys = softKeys(ptm);
      expect(keys.top, [
        (
          label: pagingBack,
          opens: Opens.nothing,
          display: KeyDisplay.plain,
          action: Action.pagePointsBack,
        ),
        (
          label: pagingForward,
          opens: Opens.nothing,
          display: KeyDisplay.plain,
          action: Action.pagePointsForward,
        ),
        null,
        null,
      ]);
      expect(keys.bottom, [
        null,
        (
          label: 'POINT',
          opens: Opens.subPage,
          display: KeyDisplay.partial,
          action: Action.togglePoint,
        ),
        null,
        (
          label: 'PT MENU',
          opens: Opens.subPage,
          display: KeyDisplay.boxed,
          action: Action.togglePointMenu,
        ),
      ]);
      expect(keys.left.nonNulls, isEmpty);
      expect(keys.right.nonNulls, isEmpty);
    });

    test('PT MENU returns to the POINT sub-page, and POINT to the main page, '
        'the map as it was', () {
      expect(step(ptm, Action.togglePointMenu), (point, null));
      expect(step(ptm, Action.togglePoint), (
        const MapMode(orientation: MapOrientation.free),
        null,
      ));
    });

    test('lists the waypoints six at a time by index: index, type code, '
        'label and coordinates; empty rows after the last', () {
      final waypoints = [
        Waypoint(
          index: 2,
          position: const Place(lat: 68.17315, lon: 24.0921),
          type: PointType.night,
          label: 'LUNCHBOX',
        ),
        Waypoint(index: 1, position: const Place(lat: 68, lon: 24)),
      ];
      final rows = pointMenu(ptm, waypoints, here: null, date: date)!;
      expect(rows, hasLength(6));
      expect(rows[0]?.index, 1);
      expect(rows[0]?.lines, ['W01 WP          N68 0.00 E024 0.00']);
      expect(rows[0]?.display, KeyDisplay.plain);
      expect(rows[1]?.lines, ['W02 NS LUNCHBOX N68 10.39 E024 5.53']);
      expect(rows.skip(2), everyElement(isNull));
      expect(pointMenu(point, waypoints, here: null, date: date), isNull);
    });

    test('the expand key at a row expands it into the review\'s lines, '
        'boxed, one row at a time; again collapses it', () {
      final waypoints = numbered(3);
      final one = togglePointInfo(ptm, 1);
      final rows = pointMenu(one, waypoints, here: null, date: date)!;
      expect(rows[0]?.lines, reviewLines(waypoints[0], here: null, date: date));
      expect(rows[0]?.display, KeyDisplay.boxed);
      final two = togglePointInfo(one, 2);
      expect(
        pointMenu(
          two,
          waypoints,
          here: null,
          date: date,
        )!.take(2).map((r) => r?.display),
        [KeyDisplay.plain, KeyDisplay.boxed],
      );
      expect(togglePointInfo(one, 1), ptm);
    });

    test('an expanded row shows the elevation known of its waypoint\'s '
        'place', () {
      final waypoints = numbered(3);
      final rows = pointMenu(
        togglePointInfo(ptm, 1),
        waypoints,
        here: null,
        date: date,
        elevations: {waypoints[0].position: 512},
      )!;
      expect(
        rows[0]?.lines,
        reviewLines(waypoints[0], here: null, date: date, elevation: 512),
      );
    });

    test('a swipe scrolls a row at a time; the page arrows go to the next or '
        'previous page start, from wherever a swipe left it; neither goes '
        'past the last page\'s start', () {
      const points = 8;
      final waypoints = numbered(points);
      Mode press(Mode mode, Action action) =>
          step(mode, action, points: points).$1;
      int? first(Mode mode) =>
          pointMenu(mode, waypoints, here: null, date: date)!.first?.index;
      expect(pointMenuPage(ptm, points), (page: 1, pages: 2));
      final swiped = press(ptm, Action.scrollPointsForward);
      expect(first(swiped), 2);
      expect(pointMenuPage(swiped, points), (page: 1, pages: 2));
      final second = press(swiped, Action.pagePointsForward);
      expect(first(second), 7);
      expect(pointMenuPage(second, points), (page: 2, pages: 2));
      expect(press(second, Action.pagePointsForward), second);
      expect(press(second, Action.scrollPointsForward), second);
      expect(first(press(swiped, Action.pagePointsBack)), 1);
      expect(press(ptm, Action.pagePointsBack), ptm);
      expect(press(ptm, Action.scrollPointsBack), ptm);
      expect(pointMenuPage(ptm, 0), (page: 1, pages: 1));
      expect(step(ptm, Action.scrollPointsForward).$1, ptm);
    });

    test('a tap on the map does nothing', () {
      expect(mapTap(ptm), isNull);
    });

    test('a tap on a row returns to the POINT sub-page reviewing its point, '
        'the map no longer following the position', () {
      const following = PointMenuMode(
        map: MapMode(centering: Centering.following, subPage: PointAdd()),
        scroll: 6,
        expanded: 7,
      );
      expect(
        acquirePoint(following, 7),
        const MapMode(subPage: PointSubPage(reviewing: 7)),
      );
      expect(acquirePoint(point, 7), point);
    });
  });
}

void multipleDeleteTests() {
  group('MULTIPLE in the DEL format', () {
    const del = MapMode(subPage: PointDelete(reviewing: 2));
    const many = MapMode(subPage: PointDelete(many: {}));
    final waypoints = [
      for (var i = 1; i <= 3; i++)
        Waypoint(
          index: i,
          position: Place(lon: 24, lat: 68 + i / 100),
        ),
    ];

    test('MULTIPLE sits at L5 in DEL format, boxed while on; pressing it '
        'turns it on, the review ended, and off again', () {
      expect(softKeys(del).left.skip(1), [
        null,
        null,
        null,
        (
          label: 'MULTIPLE',
          opens: Opens.nothing,
          display: KeyDisplay.plain,
          action: Action.toggleMultipleDelete,
        ),
      ]);
      expect(softKeys(many).left[4]?.display, KeyDisplay.boxed);
      expect(step(del, Action.toggleMultipleDelete), (many, null));
      expect(step(many, Action.toggleMultipleDelete), (
        const MapMode(subPage: PointDelete()),
        null,
      ));
    });

    test('a drag on the map selects, a tap does nothing; outside MULTIPLE '
        'a drag moves the map', () {
      expect(mapDrag(many), MapDrag.select);
      expect(mapTap(many), isNull);
      expect(mapDrag(del), MapDrag.move);
      expect(mapDrag(const MapMode()), MapDrag.move);
    });

    test('the points a drag boxed replace those selected before, and are '
        'highlighted', () {
      final one = selectForDelete(many, {1, 3});
      expect(one, const MapMode(subPage: PointDelete(many: {1, 3})));
      expect(highlighted(one), {1, 3});
      expect(
        selectForDelete(one, {2}),
        const MapMode(subPage: PointDelete(many: {2})),
      );
      expect(selectForDelete(del, {1}), del);
      expect(highlighted(del), {2});
      expect(highlighted(const MapMode()), isEmpty);
    });

    test('YES deletes every selected point, from the routes too, and leaves '
        'DEL format', () {
      final (mode, left, routes, navigation) = confirmDelete(
        const MapMode(subPage: PointDelete(many: {1, 3})),
        waypoints,
        Routes().withRoute([1, 2, 3]).withSequence(3, [3, 2]),
        const Navigation(leg: 2, direct: 3),
      );
      expect(mode, const MapMode(subPage: PointSubPage()));
      expect(left, [waypoints[1]]);
      expect(routes.route, [2]);
      expect(routes.sequences[3], [2]);
      expect(navigation.direct, isNull);
    });

    test('YES with none selected deletes nothing; NO leaves DEL format', () {
      final (mode, left, _, _) = confirmDelete(
        many,
        waypoints,
        Routes(),
        const Navigation(),
      );
      expect(mode, many);
      expect(left, waypoints);
      expect(step(many, Action.abortDelete), (
        const MapMode(subPage: PointSubPage()),
        null,
      ));
    });
  });
}
