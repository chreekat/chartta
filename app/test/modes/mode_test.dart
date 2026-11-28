import 'package:chartta/modes/mode.dart';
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
        value: null,
        display: KeyDisplay.boxed,
        action: Action.toggleNorthUp,
      ));
      expect(free[0], (
        label: 'N-UP',
        value: null,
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
        value: null,
        display: KeyDisplay.plain,
        action: Action.centerOnMe,
      ));
      expect(seeking[1], (
        label: 'CTR',
        value: null,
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
        value: null,
        display: KeyDisplay.boxed,
        action: Action.togglePoint,
      );
      expect(softKeys(const MapMode()).bottom, [
        (
          label: 'POINT',
          value: null,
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
        value: null,
        display: KeyDisplay.plain,
        action: add.action,
      ));
      expect(softKeys(const MapMode(subPage: PointAdd())).left, [
        (
          label: add.label,
          value: null,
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

  test('the input drops a waypoint in ADD format only', () {
    expect(armedDrop(const MapMode(subPage: PointAdd())), DropInput.tap);
    expect(armedDrop(const MapMode(subPage: PointSubPage())), isNull);
    expect(armedDrop(const MapMode()), isNull);
  });

  group('the INPUT multi-state key', () {
    const point = MapMode(subPage: PointSubPage());
    const open = MapMode(subPage: PointSubPage(inputs: OptionList.open));

    test('sits below ADD on the POINT sub-page, showing the input', () {
      expect(softKeys(point).left[1], (
        label: 'INPUT',
        value: 'TAP',
        display: KeyDisplay.plain,
        action: Action.toggleInputs,
      ));
      expect(
        softKeys(const MapMode(input: DropInput.hold, subPage: PointSubPage()))
            .left[1]
            .value,
        'HOLD',
      );
      expect(softKeys(const MapMode(subPage: PointAdd())).left, hasLength(1));
    });

    test('opens its options in its place and below, the input boxed', () {
      expect(step(point, Action.toggleInputs), (open, null));
      expect(softKeys(open).left.skip(1), [
        (
          label: 'TAP',
          value: null,
          display: KeyDisplay.boxed,
          action: Action.inputTap,
        ),
        (
          label: 'HOLD',
          value: null,
          display: KeyDisplay.plain,
          action: Action.inputHold,
        ),
        (
          label: 'XHAIR',
          value: null,
          display: KeyDisplay.plain,
          action: Action.inputCrosshair,
        ),
      ]);
    });

    test('choosing an option sets the input and closes the list', () {
      expect(step(open, Action.inputHold), (
        const MapMode(input: DropInput.hold, subPage: PointSubPage()),
        null,
      ));
      expect(step(open, Action.inputTap), (point, null));
    });
  });

  group('XHAIR input', () {
    const add = MapMode(input: DropInput.crosshair, subPage: PointAdd());

    test('puts a momentary DROP below ADD in ADD format', () {
      expect(softKeys(add).left[1], (
        label: 'DROP',
        value: null,
        display: KeyDisplay.plain,
        action: Action.dropAtCenter,
      ));
      expect(
        softKeys(
          const MapMode(
            input: DropInput.crosshair,
            subPage: PointAdd(naming: 1),
          ),
        ).left,
        hasLength(1),
      );
    });

    test('pressing DROP asks to drop a waypoint at the map center', () {
      expect(step(add, Action.dropAtCenter), (add, Effect.dropAtCenter));
      expect(after(Effect.dropAtCenter), isNull);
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

    test('arms no drop while the prompt is up', () {
      expect(armedDrop(const MapMode(subPage: PointAdd(naming: 1))), isNull);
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

  test('facing north has no follow-up', () {
    expect(after(Effect.faceNorth), isNull);
  });
}
