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
    'a boxed key is boxed a hair wider than its label and shows the map '
    'inside the box; a plain one is not boxed',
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
      expect(boxOf(tester)?.color, Colors.transparent);
      final boxWidth = tester.getSize(find.byType(Container).last).width;
      final textWidth = tester.getSize(find.byType(Text)).width;
      expect(
        boxWidth,
        closeTo(textWidth, 2 * (SoftKey.boxMargin + SoftKey.boxWidth)),
      );
      expect(boxWidth, lessThan(120));
    },
  );

  testWidgets('an underlined key is underlined unless boxed, the box taking '
      'its place', (tester) async {
    Future<TextDecoration?> decoration(KeyDisplay display) async {
      await tester.pumpWidget(
        host(
          SoftKey(
            label: 'w01',
            display: display,
            underline: Underline.underlined,
            alignment: Alignment.centerRight,
            onPressed: () {},
          ),
        ),
      );
      return tester.widget<Text>(find.byType(Text)).style?.decoration;
    }

    expect(await decoration(KeyDisplay.plain), TextDecoration.underline);
    expect(await decoration(KeyDisplay.boxed), isNull);
  });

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
      expect(text.style?.fontFamily, 'Chartta Mono');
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

  testWidgets('a page key has an arrow above its label, as wide as it; its '
      'box encloses both and shows the map inside', (tester) async {
    await tester.pumpWidget(
      host(
        SoftKey(
          label: 'point',
          opens: Opens.subPage,
          display: KeyDisplay.boxed,
          alignment: Alignment.bottomCenter,
          onPressed: () {},
        ),
      ),
    );
    final arrow = tester.getRect(find.byType(PageArrow));
    final label = tester.getRect(find.text('POINT'));
    expect(arrow.bottom, lessThanOrEqualTo(label.top));
    expect(arrow.left, label.left);
    expect(arrow.width, label.width);
    final boxFinder = find
        .ancestor(of: find.byType(PageArrow), matching: find.byType(Container))
        .first;
    final decoration =
        tester.widget<Container>(boxFinder).decoration as BoxDecoration?;
    expect((decoration?.border as Border?)?.top.color, Colors.white);
    expect(decoration?.color, Colors.transparent);
  });
}
