import 'package:chartta/modes/mode.dart';
import 'package:chartta/points/review.dart';
import 'package:chartta/points/waypoint.dart';
import 'package:maplibre/maplibre.dart' show Geographic;
import 'package:test/test.dart';

void main() {
  group('MAP mode soft keys', () {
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

    test('CTR sits below N-UP, inverse while the position is sought', () {
      final idle = softKeys(const MapMode()).right;
      final seeking = softKeys(const MapMode(centering: Centering.seeking))
          .right;
      expect(idle[1], (
        label: 'CTR',
        opens: Opens.nothing,
        display: KeyDisplay.plain,
        action: Action.centerOnMe,
      ));
      expect(seeking[1], (
        label: 'CTR',
        opens: Opens.nothing,
        display: KeyDisplay.inverse,
        action: Action.centerOnMe,
      ));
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

    test('leaves a search for the position running', () {
      final (mode, _) = step(
        const MapMode(centering: Centering.seeking),
        Action.toggleNorthUp,
      );
      expect((mode as MapMode).centering, Centering.seeking);
    });
  });

  group('pressing CTR', () {
    test('starts seeking the position and asks the map to center on it', () {
      final (mode, effect) = step(
        const MapMode(orientation: MapOrientation.free),
        Action.centerOnMe,
      );
      expect(
        mode,
        const MapMode(
          orientation: MapOrientation.free,
          centering: Centering.seeking,
        ),
      );
      expect(effect, Effect.centerOnPosition);
    });

    test('while already seeking does nothing', () {
      const seeking = MapMode(centering: Centering.seeking);
      expect(step(seeking, Action.centerOnMe), (seeking, null));
    });

    test('is over once the centering has ended, found or not', () {
      expect(after(Effect.centerOnPosition), Action.centeringEnded);
      expect(
        step(
          const MapMode(
            orientation: MapOrientation.free,
            centering: Centering.seeking,
          ),
          Action.centeringEnded,
        ),
        (const MapMode(orientation: MapOrientation.free), null),
      );
    });
  });

  group('the POINT sub-page', () {
    test('POINT sits in the bottom row, boxed while the sub-page is open', () {
      const point = (
        label: 'POINT',
        opens: Opens.subPage,
        display: KeyDisplay.boxed,
        action: Action.togglePoint,
      );
      expect(softKeys(const MapMode()).bottom, [
        (
          label: 'POINT',
          opens: Opens.subPage,
          display: KeyDisplay.plain,
          action: Action.togglePoint,
        ),
      ]);
      expect(softKeys(const MapMode(subPage: PointSubPage())).bottom, [point]);
    });

    test('keeps N-UP and CTR where they are', () {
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
  });

  group('the ADD format', () {
    test('ADD shows on the POINT sub-page only, boxed in ADD format', () {
      const add = (label: 'ADD', action: Action.toggleAdd);
      expect(softKeys(const MapMode()).left, isEmpty);
      expect(softKeys(const MapMode(subPage: PointSubPage())).left.first, (
        label: add.label,
        opens: Opens.nothing,
        display: KeyDisplay.plain,
        action: add.action,
      ));
      expect(softKeys(const MapMode(subPage: PointAdd())).left, [
        (
          label: add.label,
          opens: Opens.nothing,
          display: KeyDisplay.boxed,
          action: add.action,
        ),
      ]);
      expect(
        softKeys(const MapMode(subPage: PointAdd())).bottom.single.display,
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

    test('shows the ident the next waypoint will get', () {
      const here = Geographic(lon: 24.1, lat: 68.0);
      const one = [Waypoint(index: 1, position: here)];
      expect(
        status(const MapMode(subPage: PointAdd()), one),
        const StatusLine('W02'),
      );
      expect(status(const MapMode(subPage: PointSubPage()), one), isNull);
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
      position: const Geographic(lon: 24.0921, lat: 68.17315),
      freeText: 'LUNCH',
    );
    final kyla = Waypoint(
      index: 2,
      position: const Geographic(lon: 24.0, lat: 68.0),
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
        expect(left.length, 4);
        expect(left[1], isNull);
        expect(left[2], isNull);
        expect(left[3], del);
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

    test('its YES and NO menu takes L3 and L4; no other left key shows', () {
      expect(softKeys(const MapMode(subPage: PointDelete())).left, isEmpty);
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

    test('YES deletes the reviewed waypoint and leaves it', () {
      final (mode, waypoints) = confirmDelete(
        const MapMode(subPage: PointDelete(reviewing: 1)),
        [lunch, kyla],
      );
      expect(mode, const MapMode(subPage: PointSubPage()));
      expect(waypoints, [kyla]);
    });

    test('YES does nothing while no waypoint is reviewed', () {
      final (mode, waypoints) = confirmDelete(
        const MapMode(subPage: PointDelete()),
        [lunch],
      );
      expect(mode, const MapMode(subPage: PointDelete()));
      expect(waypoints, [lunch]);
    });

    test('a tap on a waypoint reviews it, shown in the status window', () {
      const deleting = MapMode(subPage: PointDelete());
      expect(mapTap(deleting), MapTap.reviewWaypoint);
      final reviewing = review(deleting, 1);
      expect(reviewing, const MapMode(subPage: PointDelete(reviewing: 1)));
      expect(reviewed(reviewing), 1);
      expect(
        status(reviewing, [lunch]),
        StatusLine(reviewLines(lunch, here: null).join('\n')),
      );
      expect(review(reviewing, 1), deleting);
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

  group('reviewing a waypoint', () {
    final lunch = Waypoint(
      index: 1,
      position: const Geographic(lon: 24.0921, lat: 68.17315),
      freeText: 'LUNCH',
    );

    test('a tap on it reviews it, and a tap clear of every waypoint stops', () {
      final reviewing = review(const MapMode(subPage: PointSubPage()), 1);
      expect(reviewing, const MapMode(subPage: PointSubPage(reviewing: 1)));
      expect(review(reviewing, null), const MapMode(subPage: PointSubPage()));
    });

    test('a second tap on it stops', () {
      expect(
        review(const MapMode(subPage: PointSubPage(reviewing: 1)), 1),
        const MapMode(subPage: PointSubPage()),
      );
    });

    test('shows it in the status window', () {
      const here = Geographic(lon: 24.0921, lat: 68.0921);
      expect(
        status(const MapMode(subPage: PointSubPage(reviewing: 1)), [
          lunch,
        ], here: here),
        StatusLine(reviewLines(lunch, here: here).join('\n')),
      );
    });

    test('marks it reviewed', () {
      expect(reviewed(const MapMode(subPage: PointSubPage(reviewing: 1))), 1);
      expect(reviewed(const MapMode(subPage: PointSubPage())), isNull);
    });

    test('ends on entering ADD format or closing the sub-page', () {
      const reviewing = MapMode(subPage: PointSubPage(reviewing: 1));
      expect(
        step(reviewing, Action.toggleAdd).$1,
        const MapMode(subPage: PointAdd()),
      );
      expect(step(reviewing, Action.togglePoint).$1, const MapMode());
    });
  });

  group('dropping a waypoint', () {
    const here = Geographic(lon: 24.1, lat: 68.0);
    const one = [Waypoint(index: 1, position: here)];

    test('adds it and prompts for its free text', () {
      final (mode, waypoints) = drop(
        const MapMode(subPage: PointAdd()),
        one,
        here,
      );
      expect(waypoints.map((w) => w.ident), ['W01', 'W02']);
      expect(mode, const MapMode(subPage: PointAdd(naming: 2)));
      expect(status(mode, waypoints), const FreeTextPrompt(ident: 'W02'));
    });

    test('arms no tap while the prompt is up', () {
      expect(mapTap(const MapMode(subPage: PointAdd(naming: 1))), isNull);
    });

    test('entering the free text names it and leaves ADD format', () {
      final (mode, waypoints) = enterFreeText(
        const MapMode(subPage: PointAdd(naming: 1)),
        one,
        'lunch',
      );
      expect(mode, const MapMode(subPage: PointSubPage()));
      expect(waypoints.single.label, 'LUNCH');
    });

    test('leaving ADD format closes the prompt, the waypoint unnamed', () {
      expect(
        step(const MapMode(subPage: PointAdd(naming: 1)), Action.toggleAdd),
        (const MapMode(subPage: PointSubPage()), null),
      );
    });
  });

  group('the zoom menu', () {
    test('ZOOM sits below CTR', () {
      expect(softKeys(const MapMode()).right[2], (
        label: 'ZOOM',
        opens: Opens.nothing,
        display: KeyDisplay.plain,
        action: Action.openZoomMenu,
      ));
    });

    test('pressing ZOOM opens it in place of the right column', () {
      final (opened, _) = step(const MapMode(), Action.openZoomMenu);
      expect(opened, const MapMode(zoomMenu: ZoomMenu.open));
      expect(softKeys(opened).right, isEmpty);
    });

    test('a tap in it closes it', () {
      expect(step(const MapMode(zoomMenu: ZoomMenu.open), Action.closeMenu), (
        const MapMode(),
        null,
      ));
    });

    test('stays open across sub-pages', () {
      expect(step(const MapMode(zoomMenu: ZoomMenu.open), Action.togglePoint), (
        const MapMode(zoomMenu: ZoomMenu.open, subPage: PointSubPage()),
        null,
      ));
    });
  });

  test('facing north has no follow-up', () {
    expect(after(Effect.faceNorth), isNull);
  });
}
