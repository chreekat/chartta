import 'package:chartta/modes/mode.dart';
import 'package:chartta/ui/soft_key.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget host(Widget child) => MaterialApp(
  theme: ThemeData(
    colorScheme: const ColorScheme.dark(
      surface: Colors.black,
      onSurface: Colors.white,
    ),
  ),
  home: Scaffold(body: SizedBox(width: 120, child: child)),
);

/// The decoration of the box around the label.
BoxDecoration? boxOf(WidgetTester tester) {
  final box = tester.widgetList<Container>(find.byType(Container)).last;
  return box.decoration as BoxDecoration?;
}

void main() {
  testWidgets(
    'a boxed key is boxed a hair wider than its label, filled with the '
    'background; a plain one is not boxed and shows the map',
    (tester) async {
      await tester.pumpWidget(
        host(
          SoftKey(
            label: 'n-up',
            display: KeyDisplay.plain,
            alignment: Alignment.centerRight,
            onPressed: () {},
          ),
        ),
      );
      expect((boxOf(tester)?.border as Border?)?.top.color, Colors.transparent);
      expect(boxOf(tester)?.color, Colors.transparent);
      await tester.pumpWidget(
        host(
          SoftKey(
            label: 'n-up',
            display: KeyDisplay.boxed,
            alignment: Alignment.centerRight,
            onPressed: () {},
          ),
        ),
      );
      expect((boxOf(tester)?.border as Border?)?.top.color, Colors.white);
      expect(boxOf(tester)?.color, Colors.black);
      final boxWidth = tester.getSize(find.byType(Container).last).width;
      final textWidth = tester.getSize(find.byType(Text)).width;
      expect(
        boxWidth,
        closeTo(textWidth, 2 * (SoftKey.boxMargin + SoftKey.boxWidth)),
      );
      expect(boxWidth, lessThan(120));
    },
  );

  testWidgets(
    'the label is uppercase, fixed-width, and on a backdrop the size of '
    'its glyphs',
    (tester) async {
      await tester.pumpWidget(
        host(
          SoftKey(
            label: 'load area',
            display: KeyDisplay.plain,
            alignment: Alignment.centerRight,
            onPressed: () {},
          ),
        ),
      );
      final text = tester.widget<Text>(find.byType(Text));
      expect(text.data, 'LOAD AREA');
      expect(text.style?.fontFamily, 'monospace');
      expect(text.style?.color, Colors.white);
      expect(text.style?.backgroundColor, Colors.black);
    },
  );

  testWidgets('an inverse key swaps ink and paper and has no box', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        SoftKey(
          label: 'ctr',
          display: KeyDisplay.inverse,
          alignment: Alignment.centerRight,
          onPressed: () {},
        ),
      ),
    );
    final text = tester.widget<Text>(find.byType(Text));
    expect(text.style?.color, Colors.black);
    expect(text.style?.backgroundColor, Colors.white);
    expect((boxOf(tester)?.border as Border?)?.top.color, Colors.transparent);
    expect(boxOf(tester)?.color, Colors.white);
  });

  testWidgets('a tap calls onPressed; a key is at least 56 dp tall', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      host(
        SoftKey(
          label: 'x',
          display: KeyDisplay.plain,
          alignment: Alignment.centerRight,
          onPressed: () => taps++,
        ),
      ),
    );
    await tester.tap(find.byType(SoftKey));
    expect(taps, 1);
    expect(
      tester.getSize(find.byType(SoftKey)).height,
      greaterThanOrEqualTo(SoftKey.minHeight),
    );
  });

  testWidgets('a key with a value shows it boxed below its label', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        SoftKey(
          label: 'input',
          value: 'tap',
          display: KeyDisplay.plain,
          alignment: Alignment.centerLeft,
          onPressed: () {},
        ),
      ),
    );
    final label = tester.getRect(find.text('INPUT'));
    final value = tester.getRect(find.text('TAP'));
    expect(value.top, greaterThan(label.bottom));
    expect(value.left, label.left);
    final valueBox = tester.widget<Container>(
      find
          .ancestor(of: find.text('TAP'), matching: find.byType(Container))
          .first,
    );
    expect(
      ((valueBox.decoration as BoxDecoration?)?.border as Border?)?.top.color,
      Colors.white,
    );
  });
}
