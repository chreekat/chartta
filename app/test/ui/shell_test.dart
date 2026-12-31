import 'package:chartta/credits/credits.dart';
import 'package:chartta/geo/geo.dart';
import 'package:chartta/modes/mode.dart';
import 'package:chartta/points/waypoint.dart';
import 'package:chartta/routes/navigation.dart';
import 'package:chartta/routes/route.dart';
import 'package:chartta/ui/shell.dart';
import 'package:chartta/ui/soft_key.dart';
import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart' hide Action;
import 'package:flutter_test/flutter_test.dart';

Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));

/// The Shell showing the route window over [route] on the ROUTE sub-page.
Shell routeShell(
  List<int> route, {
  void Function(Action action)? onKey,
  void Function(int position)? onRouteSlot,
}) {
  const mode = MapMode(subPage: RouteSubPage());
  return Shell(
    mode: mode,
    map: const ColoredBox(color: Colors.green),
    onKey: onKey ?? (_) {},
    routeWindow: routeWindow(
      mode,
      route,
      const Navigation(),
      name: 'A',
      peek: Shell.peek,
    ),
    listScroll: listScroll(mode, route, 0),
    onRouteSlot: onRouteSlot,
  );
}

/// A drag from [from] by [by], past the touch slop, slow enough and held
/// still before lifting, so it does not fling; then whatever settling it
/// starts.
Future<void> slowDrag(WidgetTester tester, Offset from, Offset by) async {
  final gesture = await tester.startGesture(from);
  final slop = by / by.distance * (kTouchSlop + 1);
  await gesture.moveBy(slop);
  await tester.pump(const Duration(milliseconds: 20));
  const parts = 10;
  for (var i = 0; i < parts; i++) {
    await gesture.moveBy(by / parts.toDouble());
    await tester.pump(const Duration(milliseconds: 20));
  }
  await tester.pump(const Duration(milliseconds: 300));
  await gesture.up();
  await tester.pumpAndSettle();
}

/// The key [mode]'s layout puts at [slot] of [row], found by the label the
/// layout gives it, so a test of a slot does not depend on which key is
/// there.
Finder slot(
  Mode mode,
  List<SoftKeySpec?> Function(SoftKeyLayout layout) row,
  int slot,
) => keyLabeled(row(softKeys(mode))[slot]!.label);

/// The soft key labeled [label], whether its face is text or an icon.
Finder keyLabeled(String label) =>
    find.byWidgetPredicate((w) => w is SoftKey && w.label == label);

void main() {
  showTests();
  routeMenuTests();
  testWidgets('how much of a map is here shows in one place, grid or no grid, '
      'one digit or two, until all of it is', (tester) async {
    Future<void> show(Grid grid, int? percent) => tester.pumpWidget(
      host(
        Shell(
          mode: MapMode(grid: grid),
          map: const ColoredBox(color: Colors.green),
          onKey: (_) {},
          metersPerPixel: 10,
          mapPercent: percent,
        ),
      ),
    );
    await show(Grid.shown, 42);
    final at = tester.getRect(find.text('MAP 42%'));
    await show(Grid.hidden, 42);
    expect(tester.getRect(find.text('MAP 42%')), at);
    await show(Grid.shown, 8);
    expect(tester.getRect(find.text('MAP  8%')), at);
    for (final percent in [100, null]) {
      await show(Grid.shown, percent);
      expect(find.textContaining('MAP '), findsNothing);
    }
  });

  testWidgets('a prompt sends what was entered', (tester) async {
    final entered = <String>[];
    await tester.pumpWidget(
      host(
        Shell(
          mode: const MapMode(subPage: PointAdd(naming: 2)),
          status: const TextPrompt(prompt: 'W02 LABEL:', limit: labelLimit),
          map: const ColoredBox(color: Colors.green),
          onKey: (_) {},
          onText: (text) {
            entered.add(text);
            return Entry.accepted;
          },
        ),
      ),
    );
    expect(find.text('W02 LABEL:'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'lunch');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    expect(entered, ['LUNCH']);
  });

  testWidgets('an entry refused keeps the prompt open, the keyboard up and '
      'the text as typed, and shakes it, settling where it was', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        Shell(
          mode: const MapMode(subPage: PointAdd(naming: 2)),
          status: const TextPrompt(prompt: 'W02 LAT/LONG:', limit: 21),
          map: const ColoredBox(color: Colors.green),
          onKey: (_) {},
          onText: (_) => Entry.refused,
        ),
      ),
    );
    final at = tester.getTopLeft(find.text('W02 LAT/LONG:'));
    await tester.enterText(find.byType(TextField), 'n99');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    expect(tester.getTopLeft(find.text('W02 LAT/LONG:')), isNot(at));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('W02 LAT/LONG:')), at);
    expect(find.text('N99'), findsOneWidget);
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('the left column sits against the left edge, and the status '
      'window above the bottom row', (tester) async {
    await tester.pumpWidget(
      host(
        Shell(
          mode: const MapMode(subPage: PointSubPage()),
          status: const TextPrompt(
            prompt: 'W01 LABEL:',
            limit: 10,
            initial: '',
          ),
          map: const ColoredBox(color: Colors.green),
          onKey: (_) {},
        ),
      ),
    );
    final screen = tester.getRect(find.byType(Shell));
    const mode = MapMode(subPage: PointSubPage());
    final l1 = tester.getRect(slot(mode, (k) => k.left, 0));
    expect(l1.left, screen.left);
    final window = tester.getRect(find.text('W01 LABEL:'));
    expect(
      window.bottom,
      lessThan(tester.getRect(slot(mode, (k) => k.bottom, 2)).top),
    );
  });

  testWidgets('the bottom row ends at the bottom, as far in from the right '
      'as it starts from the left', (tester) async {
    await tester.pumpWidget(
      host(
        Shell(
          mode: const MapMode(subPage: RouteSubPage()),
          map: const ColoredBox(color: Colors.green),
          onKey: (_) {},
        ),
      ),
    );
    final screen = tester.getRect(find.byType(Shell));
    const mode = MapMode(subPage: RouteSubPage());
    final b4 = tester.getRect(slot(mode, (k) => k.bottom, 3));
    final b3 = tester.getRect(slot(mode, (k) => k.bottom, 2));
    final b1Left = b3.left - 2 * b3.width;
    expect(b4.bottom, screen.bottom);
    expect(screen.right - b4.right, closeTo(b1Left - screen.left, 1e-9));
    final lowest = softKeys(mode).left.lastIndexWhere((k) => k != null);
    expect(
      tester.getRect(slot(mode, (k) => k.left, lowest)).bottom,
      lessThan(b4.top),
    );
  });

  testWidgets('the shell shows each of the mode\'s keys over the map, '
      'boxed as the mode says, and sends its action when pressed', (
    tester,
  ) async {
    for (final mode in const [
      MapMode(orientation: MapOrientation.northUp),
      MapMode(orientation: MapOrientation.free),
    ]) {
      final presses = <Action>[];
      await tester.pumpWidget(
        host(
          Shell(
            mode: mode,
            map: const ColoredBox(color: Colors.green),
            onKey: presses.add,
          ),
        ),
      );
      final layout = softKeys(mode);
      for (final spec in [
        ...layout.top,
        ...layout.left,
        ...layout.right,
        ...layout.bottom,
      ].nonNulls) {
        final key = keyLabeled(spec.label);
        expect(tester.widget<SoftKey>(key).display, spec.display);
        await tester.tap(key);
        expect(presses.last, spec.action);
      }
    }
  });

  testWidgets('a drag up in the zoom menu zooms out, down zooms in, and a '
      'tap in it closes it', (tester) async {
    final zooms = <double>[];
    final keys = <Action>[];
    await tester.pumpWidget(
      host(
        Shell(
          mode: const MapMode(menu: OpenMenu.zoom),
          map: const ColoredBox(color: Colors.green),
          onKey: keys.add,
          onZoom: zooms.add,
        ),
      ),
    );
    final menu = tester.getCenter(find.text('OUT')) + const Offset(0, 100);
    await tester.dragFrom(
      menu,
      const Offset(0, -2 * Shell.dragPerZoomLevel - kTouchSlop),
    );
    expect(zooms.fold(0.0, (a, b) => a + b), closeTo(-2, 0.05));
    zooms.clear();
    await tester.dragFrom(
      menu,
      const Offset(0, Shell.dragPerZoomLevel + kTouchSlop),
    );
    expect(zooms.fold(0.0, (a, b) => a + b), closeTo(1, 0.05));
    expect(keys, isEmpty);
    await tester.tapAt(const Offset(200, 200));
    expect(keys, isEmpty);
    await tester.tapAt(menu);
    expect(keys, [Action.closeMenu]);
  });

  testWidgets('in DEL format, YES and NO take the places of L3 and L4; YES '
      'confirms, NO sends its action', (tester) async {
    final keys = <Action>[];
    var confirmed = 0;
    Widget shell(SubPage subPage) => host(
      Shell(
        mode: MapMode(subPage: subPage),
        map: const ColoredBox(color: Colors.green),
        onKey: keys.add,
        onConfirmDelete: () => confirmed++,
      ),
    );
    await tester.pumpWidget(shell(const PointSubPage()));
    final l4 = tester.getRect(
      slot(const MapMode(subPage: PointSubPage()), (k) => k.left, 3),
    );
    await tester.pumpWidget(shell(const PointDelete()));
    final yes = tester.getRect(find.widgetWithText(SoftKey, 'YES'));
    final no = tester.getRect(find.widgetWithText(SoftKey, 'NO'));
    expect(no.top, closeTo(l4.top, 1e-9));
    expect(yes.bottom, closeTo(no.top, 1e-9));
    expect(find.widgetWithText(SoftKey, 'DEL'), findsNothing);
    await tester.tap(find.text('YES'));
    expect(confirmed, 1);
    await tester.tap(find.text('NO'));
    expect(keys, [Action.abortDelete]);
  });

  testWidgets('in DELETE MAPS, YES confirms deleting the maps, NO sends its '
      'action', (tester) async {
    final keys = <Action>[];
    var confirmed = 0;
    await tester.pumpWidget(
      host(
        Shell(
          mode: const MapMode(
            subPage: UtilSubPage(format: UtilFormat.deleteMaps),
          ),
          map: const ColoredBox(color: Colors.green),
          onKey: keys.add,
          onConfirmMapsDelete: () => confirmed++,
        ),
      ),
    );
    await tester.tap(find.text('YES'));
    expect(confirmed, 1);
    expect(keys, isEmpty);
    await tester.tap(find.text('NO'));
    expect(confirmed, 1);
    expect(keys, [Action.closeDeleteMaps]);
  });

  testWidgets('the route window takes R2 to R5, sends a pressed row\'s '
      'route position, and scrolls a slot per slot swiped, down forward', (
    tester,
  ) async {
    final pressed = <int>[];
    final keys = <Action>[];
    await tester.pumpWidget(
      host(
        routeShell(
          [1, 2, 3, 4, 5, 6, 7, 8],
          onKey: keys.add,
          onRouteSlot: pressed.add,
        ),
      ),
    );
    final w01 = tester.getRect(find.widgetWithText(SoftKey, 'W01'));
    final w02 = tester.getRect(find.widgetWithText(SoftKey, 'W02'));
    expect(w02.bottom, closeTo(w01.top, 1e-9));
    final screen = tester.getRect(find.byType(Shell));
    expect(
      w01.bottom,
      closeTo(screen.bottom - Shell.columnBottom - SoftKey.minHeight, 1e-9),
    );
    await tester.tap(find.text('W02'));
    expect(pressed, [1]);
    await slowDrag(
      tester,
      w02.center,
      const Offset(0, 2 * SoftKey.minHeight + 10),
    );
    expect(keys, [Action.scrollRouteForward, Action.scrollRouteForward]);
    keys.clear();
    await slowDrag(tester, w01.center, const Offset(0, -SoftKey.minHeight));
    expect(keys, [Action.scrollRouteBack]);
  });

  testWidgets('a list moves with the finger and settles on a slot when let '
      'go', (tester) async {
    await tester.pumpWidget(host(routeShell([1, 2, 3, 4, 5, 6, 7, 8])));
    final w01 = tester.getRect(find.widgetWithText(SoftKey, 'W01'));
    final gesture = await tester.startGesture(w01.center);
    await gesture.moveBy(const Offset(0, kTouchSlop + 1));
    await tester.pump();
    await gesture.moveBy(const Offset(0, 20));
    await tester.pump();
    expect(
      tester.getRect(find.widgetWithText(SoftKey, 'W01')).top,
      closeTo(w01.top + 20, 1),
    );
    // The point after the window's top comes in above it.
    expect(find.widgetWithText(SoftKey, 'W05'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.getRect(find.widgetWithText(SoftKey, 'W01')), w01);
  });

  testWidgets('a flick glides on past where the finger left the list, no '
      'further than its end', (tester) async {
    final keys = <Action>[];
    await tester.pumpWidget(
      host(routeShell([1, 2, 3, 4, 5, 6, 7, 8], onKey: keys.add)),
    );
    await tester.fling(
      find.widgetWithText(SoftKey, 'W02'),
      const Offset(0, SoftKey.minHeight),
      3000,
    );
    await tester.pumpAndSettle();
    // Nine entries, four in view.
    expect(keys, List.filled(5, Action.scrollRouteForward));
  });

  testWidgets('the brightness menu shows the brightness, and a drag up its '
      'whole height asks for the whole range', (tester) async {
    final changes = <double>[];
    await tester.pumpWidget(
      host(
        Shell(
          mode: const MapMode(menu: OpenMenu.brightness),
          map: const ColoredBox(color: Colors.green),
          onKey: (_) {},
          brightness: 0.7,
          onBrightness: changes.add,
        ),
      ),
    );
    expect(find.text('70%'), findsOneWidget);
    await tester.dragFrom(
      tester.getCenter(find.text('70%')),
      const Offset(0, -Shell.dragPerBrightness / 2 - kTouchSlop),
    );
    expect(changes.fold(0.0, (a, b) => a + b), closeTo(0.5, 0.02));
  });

  testWidgets('the route window fits four characters and about one '
      'either side; the swipe menus fit their four-character values in one '
      'line', (tester) async {
    await tester.pumpWidget(host(routeShell([1])));
    final character = tester.getSize(find.text('W01')).width / 3;
    final screen = tester.getRect(find.byType(Shell));
    // The title is written down the window's inner border.
    final border = tester.getCenter(find.text('A')).dx;
    expect(
      screen.right - border,
      inInclusiveRange(5 * character, 6 * character),
    );
    await tester.pumpWidget(
      host(
        Shell(
          mode: const MapMode(menu: OpenMenu.brightness),
          map: const ColoredBox(color: Colors.green),
          onKey: (_) {},
          brightness: 1,
        ),
      ),
    );
    expect(
      tester.getSize(find.text('100%')).height,
      tester.getSize(find.text('HI')).height,
    );
  });

  testWidgets('a status window takes the present position window\'s '
      'place', (tester) async {
    Future<Rect> line(
      String text, {
      Status? status,
      List<String>? position,
    }) async {
      await tester.pumpWidget(
        host(
          Shell(
            mode: const MapMode(),
            map: const ColoredBox(color: Colors.green),
            onKey: (_) {},
            status: status,
            presentPosition: position,
          ),
        ),
      );
      return tester.getRect(find.textContaining(text));
    }

    final position = await line(
      'N68 10.39',
      position: const ['', 'N68 10.39 E024 5.53'],
    );
    final status = await line(
      'W01 LABEL:',
      status: const TextPrompt(prompt: 'W01 LABEL:', limit: 10, initial: ''),
    );
    expect(status.bottom, moreOrLessEquals(position.bottom, epsilon: 1));
  });

  testWidgets('the waypoint status window gives the closing speed '
      'right-aligned in three digits from the index, and the ETE ending '
      'under the distance\'s last digit; 0 and no ETE while unknown, at the '
      'same size', (tester) async {
    Future<void> pump({double? closingKmh, Duration? ete}) => tester.pumpWidget(
      host(
        Shell(
          mode: const MapMode(),
          map: const ColoredBox(color: Colors.green),
          onKey: (_) {},
          waypointStatus: (indexText: 'W02', distance: 12.3),
          waypointClosingKmh: closingKmh,
          waypointEte: ete,
        ),
      ),
    );
    Finder text(String shown) =>
        find.byWidgetPredicate((w) => w is Text && w.data?.trim() == shown);
    Rect window() => tester.getRect(
      find.ancestor(of: text('W02'), matching: find.byType(Container)).first,
    );

    await pump(closingKmh: -4.6, ete: const Duration(hours: 2, minutes: 40));
    final index = tester.getRect(text('W02'));
    final distance = tester.getRect(text('12.3'));
    final closing = tester.getRect(text('-5'));
    final ete = tester.getRect(text('02:40'));
    expect(closing.left, index.left);
    expect(tester.widget<Text>(text('-5')).data, ' -5');
    expect(closing.top, greaterThanOrEqualTo(index.bottom));
    expect(ete.right, distance.right);
    expect(ete.top, greaterThanOrEqualTo(distance.bottom));
    final known = window();

    await pump();
    expect(tester.getRect(text('0')).left, index.left);
    expect(tester.widget<Text>(text('0')).data, '  0');
    expect(find.textContaining(':'), findsNothing);
    expect(window(), known);
  });

  testWidgets('advisories show in a strip across the top, and CLR clears '
      'them', (tester) async {
    var cleared = 0;
    await tester.pumpWidget(
      host(
        Shell(
          mode: const MapMode(),
          map: const ColoredBox(color: Colors.green),
          onKey: (_) {},
          advisories: const ['LOCATION OFF', 'NO GPS FIX'],
          onClearAdvisories: () => cleared++,
        ),
      ),
    );
    final screen = tester.getRect(find.byType(Shell));
    final off = tester.getRect(find.text('LOCATION OFF'));
    expect(off.top, lessThan(screen.top + SoftKey.minHeight));
    expect(find.text('NO GPS FIX'), findsOneWidget);
    await tester.tap(find.widgetWithText(SoftKey, 'CLR'));
    expect(cleared, 1);
  });

  testWidgets('the LICENSE page lists every credit, a swipe reaching the '
      'last, clear of the keys', (tester) async {
    final credits = creditsFor({
      for (var i = 0; i < 9; i++)
        'USE $i': [(owner: 'Owner $i', license: 'License', url: 'url')],
    });
    await tester.pumpWidget(
      host(
        Shell(
          mode: const LicenseMode(map: MapMode(subPage: UtilSubPage())),
          map: const ColoredBox(color: Colors.green),
          credits: credits,
          onKey: (_) {},
        ),
      ),
    );
    final window = tester.getRect(find.byType(ListView));
    for (final key in ['LICENSE', 'UTIL']) {
      final label = tester.getRect(find.text(key));
      expect(window.overlaps(label), isFalse, reason: key);
    }
    for (final credit in credits) {
      await tester.scrollUntilVisible(find.text(credit.use), 100);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tap on the command heading presses no key', (tester) async {
    final keys = <Action>[];
    await tester.pumpWidget(
      host(
        Shell(
          mode: const MapMode(),
          map: const ColoredBox(color: Colors.green),
          onKey: keys.add,
          commandHeading: 123,
        ),
      ),
    );
    await tester.tap(find.text('123'));
    expect(keys, isEmpty);
  });

  testWidgets('the bottom row is four equal slots, touching, its lines as '
      'far apart as the MPD\'s, with or without the command heading', (
    tester,
  ) async {
    for (final heading in [null, 123.0]) {
      await tester.pumpWidget(
        host(
          Shell(
            mode: const MapMode(),
            map: const ColoredBox(color: Colors.green),
            onKey: (_) {},
            commandHeading: heading,
          ),
        ),
      );
      final screen = tester.getRect(find.byType(Shell));
      // Four lines, with 1.4 of their pitches beside the first and last.
      final width = screen.width / (2 * 1.4 + 3);
      final third = tester.getRect(slot(const MapMode(), (k) => k.bottom, 2));
      expect(third.left, closeTo(screen.center.dx, 1e-9));
      expect(third.width, closeTo(width, 1e-9));
    }
  });
}

void showTests() {
  testWidgets('a side key takes taps on its label, a margin past its end, '
      'and its full height, leaving the map beside a short label', (
    tester,
  ) async {
    final keys = <Action>[];
    await tester.pumpWidget(
      host(
        Shell(
          mode: const MapMode(subPage: RouteSubPage()),
          map: const ColoredBox(color: Colors.green),
          onKey: keys.add,
        ),
      ),
    );
    final label = tester.getRect(find.text('ADD'));
    await tester.tapAt(label.centerRight + const Offset(SoftKey.edgeMargin, 0));
    await tester.tapAt(
      Offset(label.center.dx, label.center.dy - SoftKey.minHeight / 2 + 2),
    );
    expect(keys, [Action.toggleAdd, Action.toggleAdd]);
    keys.clear();
    await tester.tapAt(
      label.centerRight + const Offset(2 * SoftKey.edgeMargin + 4, 0),
    );
    expect(keys, isEmpty);
  });

  testWidgets('a tap anywhere on a long side label presses its key', (
    tester,
  ) async {
    final keys = <Action>[];
    await tester.pumpWidget(
      host(
        Shell(
          mode: const MapMode(subPage: ShowSubPage()),
          map: const ColoredBox(color: Colors.green),
          onKey: keys.add,
        ),
      ),
    );
    final label = tester.getRect(find.text('WAYPOINT DATA'));
    expect(label.right, greaterThan(Shell.keyWidth));
    await tester.tapAt(label.centerRight - const Offset(4, 0));
    expect(keys, [Action.toggleWaypointData]);
  });
}

void routeMenuTests() {
  const rtm = RouteMenuMode(map: MapMode(subPage: RouteSubPage()));

  Widget menu(Mode mode, {void Function(int)? onPress}) => host(
    Shell(
      mode: mode,
      map: const ColoredBox(color: Colors.green),
      onKey: (_) {},
      routeMenu: routeMenu(
        mode,
        Routes().withRoute([1, 2]),
        waypoints: const [
          Waypoint(index: 1, position: Place(lat: 68, lon: 24)),
          Waypoint(index: 2, position: Place(lat: 68.1, lon: 24)),
        ],
        peek: Shell.peek,
      ),
      listScroll: listScroll(mode, const [], 0),
      onRouteMenu: onPress,
    ),
  );

  testWidgets('a tap on a route\'s box presses it, as on its name', (
    tester,
  ) async {
    final pressed = <int>[];
    await tester.pumpWidget(menu(rtm, onPress: pressed.add));
    await tester.tap(find.text('KM'));
    expect(pressed, [0]);
  });

  testWidgets('CURRENT under the current route\'s name is as large as the '
      'name, as on the TSD', (tester) async {
    await tester.pumpWidget(menu(rtm));
    double? size(String text) =>
        tester.widget<Text>(find.text(text)).style?.fontSize;
    expect(size('CURRENT'), size('A'));
  });

  testWidgets('a route\'s box lists its lines left-justified, a blank one '
      'keeping its place', (tester) async {
    await tester.pumpWidget(menu(rtm));
    final pts = tester.getRect(find.text('PTS'));
    final count = tester.getRect(find.text('2'));
    final km = tester.getRect(find.text('KM'));
    expect([count.left, km.left], [pts.left, pts.left]);
    expect(km.top - count.bottom, closeTo(count.height, 0.01));
  });

  testWidgets('the route menu\'s selection menu is titled RTE, and DEL once '
      'DELETE has chosen a route', (tester) async {
    String title() => [
      for (final letter in ['T', 'L'])
        if (find.text(letter).evaluate().isNotEmpty) letter,
    ].join();
    await tester.pumpWidget(menu(rtm));
    expect(find.text('NEW'), findsOneWidget);
    expect(title(), 'T');
    await tester.pumpWidget(
      menu(
        const RouteMenuMode(
          map: MapMode(subPage: RouteSubPage()),
          select: RouteSelect.delete,
          deleting: 1,
        ),
      ),
    );
    expect(find.text('YES'), findsOneWidget);
    expect(title(), 'L');
  });
}
