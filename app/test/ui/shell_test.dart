import 'package:chartta/map/brightness.dart';
import 'package:chartta/modes/mode.dart';
import 'package:chartta/routes/navigation.dart';
import 'package:chartta/ui/shell.dart';
import 'package:chartta/ui/soft_key.dart';
import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart' hide Action;
import 'package:flutter_test/flutter_test.dart';

Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));

/// The key [mode]'s layout puts at [slot] of [row], found by the label the
/// layout gives it, so a test of a slot does not depend on which key is
/// there.
Finder slot(
  Mode mode,
  List<SoftKeySpec?> Function(SoftKeyLayout layout) row,
  int slot,
) => find.widgetWithText(SoftKey, row(softKeys(mode))[slot]!.label);

void main() {
  testWidgets('the free text prompt sends what was entered', (tester) async {
    final entered = <String>[];
    await tester.pumpWidget(
      host(
        Shell(
          mode: const MapMode(subPage: PointAdd(naming: 2)),
          status: const FreeTextPrompt(ident: 'W02'),
          map: const ColoredBox(color: Colors.green),
          onKey: (_) {},
          onFreeText: entered.add,
        ),
      ),
    );
    expect(find.text('W02 FREE:'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'lunch');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    expect(entered, ['LUNCH']);
  });

  testWidgets('the left column sits against the left edge, and the status '
      'window above the bottom row', (tester) async {
    await tester.pumpWidget(
      host(
        Shell(
          mode: const MapMode(subPage: PointAdd()),
          status: const StatusLine('W01'),
          map: const ColoredBox(color: Colors.green),
          onKey: (_) {},
        ),
      ),
    );
    final screen = tester.getRect(find.byType(Shell));
    const mode = MapMode(subPage: PointAdd());
    final l1 = tester.getRect(slot(mode, (k) => k.left, 0));
    expect(l1.left, screen.left);
    final window = tester.getRect(find.text('W01'));
    expect(
      window.bottom,
      lessThan(tester.getRect(slot(mode, (k) => k.bottom, 3)).top),
    );
  });

  testWidgets('the bottom row ends at the bottom right corner', (tester) async {
    await tester.pumpWidget(
      host(
        Shell(
          mode: const MapMode(),
          map: const ColoredBox(color: Colors.green),
          onKey: (_) {},
        ),
      ),
    );
    final screen = tester.getRect(find.byType(Shell));
    const mode = MapMode();
    final b4 = tester.getRect(slot(mode, (k) => k.bottom, 3));
    expect(b4.bottomRight, screen.bottomRight);
    final lowest = softKeys(mode).right.lastIndexWhere((k) => k != null);
    expect(
      tester.getRect(slot(mode, (k) => k.right, lowest)).bottom,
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
        final key = find.widgetWithText(SoftKey, spec.label);
        expect(tester.widget<SoftKey>(key).display, spec.display);
        await tester.tap(key);
        expect(presses.last, spec.action);
      }
    }
  });

  testWidgets('a drag up in the zoom menu zooms in, down zooms out, and a '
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
    final menu = tester.getCenter(find.text('IN')) + const Offset(0, 100);
    await tester.dragFrom(
      menu,
      const Offset(0, -2 * Shell.dragPerZoomLevel - kTouchSlop),
    );
    expect(zooms.fold(0.0, (a, b) => a + b), closeTo(2, 0.05));
    zooms.clear();
    await tester.dragFrom(
      menu,
      const Offset(0, Shell.dragPerZoomLevel + kTouchSlop),
    );
    expect(zooms.fold(0.0, (a, b) => a + b), closeTo(-1, 0.05));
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
    expect(no.top, l4.top);
    expect(yes.bottom, no.top);
    expect(find.widgetWithText(SoftKey, 'DEL'), findsNothing);
    await tester.tap(find.text('YES'));
    expect(confirmed, 1);
    await tester.tap(find.text('NO'));
    expect(keys, [Action.abortDelete]);
  });

  testWidgets('the route window takes R2 to R5, sends a pressed row\'s '
      'route position, and scrolls a slot per slot swiped, down forward', (
    tester,
  ) async {
    final pressed = <int>[];
    final keys = <Action>[];
    const mode = MapMode(subPage: RouteSubPage());
    await tester.pumpWidget(
      host(
        Shell(
          mode: mode,
          map: const ColoredBox(color: Colors.green),
          onKey: keys.add,
          routeWindow: routeWindow(mode, [1, 2], const Navigation()),
          onRouteSlot: pressed.add,
        ),
      ),
    );
    final w01 = tester.getRect(find.widgetWithText(SoftKey, 'W01'));
    final w02 = tester.getRect(find.widgetWithText(SoftKey, 'W02'));
    expect(w02.bottom, w01.top);
    final screen = tester.getRect(find.byType(Shell));
    expect(
      w01.bottom,
      screen.bottom - SoftKey.minHeight - Shell.columnGap - SoftKey.minHeight,
    );
    await tester.tap(find.text('W02'));
    expect(pressed, [1]);
    await tester.dragFrom(
      w02.center,
      const Offset(0, 2 * SoftKey.minHeight + kTouchSlop + 10),
    );
    expect(keys, [Action.scrollRouteForward, Action.scrollRouteForward]);
    keys.clear();
    await tester.dragFrom(
      w01.center,
      const Offset(0, -(SoftKey.minHeight + kTouchSlop + 10)),
    );
    expect(keys, [Action.scrollRouteBack]);
  });

  testWidgets('the brightness menu shows the brightness, and a drag up its '
      'whole height brightens from the dimmest to full', (tester) async {
    final deltas = <double>[];
    await tester.pumpWidget(
      host(
        Shell(
          mode: const MapMode(menu: OpenMenu.brightness),
          map: const ColoredBox(color: Colors.green),
          onKey: (_) {},
          brightness: 0.7,
          onBrightness: deltas.add,
        ),
      ),
    );
    expect(find.text('70%'), findsOneWidget);
    await tester.dragFrom(
      tester.getCenter(find.text('70%')),
      const Offset(0, -Shell.dragPerBrightness / 2 - kTouchSlop),
    );
    expect(
      deltas.fold(0.0, (a, b) => a + b),
      closeTo((1 - minBrightness) / 2, 0.02),
    );
  });

  testWidgets('the top row sits just above R1, and PP\'s window shows the '
      'present position above the status window', (tester) async {
    final keys = <Action>[];
    await tester.pumpWidget(
      host(
        Shell(
          mode: const MapMode(),
          map: const ColoredBox(color: Colors.green),
          onKey: keys.add,
          status: const StatusLine('W01'),
          presentPosition: const ['', 'N68 10.39 E024 5.53'],
        ),
      ),
    );
    const mode = MapMode();
    final t3 = tester.getRect(slot(mode, (k) => k.top, 2));
    final r1 = tester.getRect(slot(mode, (k) => k.right, 0));
    expect(t3.bottom, lessThanOrEqualTo(r1.top));
    expect(r1.top - t3.bottom, lessThan(SoftKey.minHeight));
    await tester.tap(slot(mode, (k) => k.top, 2));
    expect(keys, [softKeys(mode).top[2]!.action]);
    expect(
      tester.getRect(find.textContaining('N68 10.39')).bottom,
      lessThan(tester.getRect(find.text('W01')).top),
    );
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

  testWidgets('B2 and B3 end at a fixed gap in the middle of the bottom '
      'row, kept for the command heading, with or without it', (tester) async {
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
      final b3 = tester.getRect(slot(const MapMode(), (k) => k.bottom, 2));
      expect(b3.left, screen.center.dx + Shell.headingGap / 2);
      expect(b3.right, screen.left + screen.width * 3 / 4);
    }
  });

  testWidgets('the top row keeps the same gap in its middle', (tester) async {
    await tester.pumpWidget(
      host(
        Shell(
          mode: const MapMode(),
          map: const ColoredBox(color: Colors.green),
          onKey: (_) {},
        ),
      ),
    );
    final screen = tester.getRect(find.byType(Shell));
    final t3 = tester.getRect(slot(const MapMode(), (k) => k.top, 2));
    expect(t3.left, screen.center.dx + Shell.headingGap / 2);
    expect(t3.right, screen.left + screen.width * 3 / 4);
  });
}
