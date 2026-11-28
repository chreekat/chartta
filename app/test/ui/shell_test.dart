import 'package:chartta/modes/mode.dart';
import 'package:chartta/ui/shell.dart';
import 'package:chartta/ui/soft_key.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets('the shell shows the mode\'s keys over the map, boxed as the '
      'mode says, and reports a press by position', (tester) async {
    final presses = <int>[];
    await tester.pumpWidget(
      host(
        Shell(
          mode: const MapMode(orientation: MapOrientation.northUp),
          map: const ColoredBox(color: Colors.green),
          onKey: presses.add,
        ),
      ),
    );
    final keys = tester.widgetList<SoftKey>(find.byType(SoftKey)).toList();
    expect(keys.map((key) => key.label), ['N-UP', 'CTR']);
    expect(keys[0].display, KeyDisplay.boxed);
    await tester.tap(find.byType(SoftKey).at(1));
    expect(presses, [1]);

    await tester.pumpWidget(
      host(
        Shell(
          mode: const MapMode(orientation: MapOrientation.free),
          map: const ColoredBox(color: Colors.green),
          onKey: presses.add,
        ),
      ),
    );
    expect(
      tester.widget<SoftKey>(find.byType(SoftKey).first).display,
      KeyDisplay.plain,
    );
  });
}
