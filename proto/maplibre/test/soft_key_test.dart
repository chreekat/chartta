import 'package:chartta_tb_maplibre/soft_key.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget host(Widget child) => MaterialApp(
  home: Scaffold(body: SizedBox(width: 120, child: child)),
);

Border? borderOf(WidgetTester tester) {
  final box = tester.widget<Container>(find.byType(Container));
  return (box.decoration as BoxDecoration?)?.border as Border?;
}

void main() {
  testWidgets('an active key is boxed, an inactive one is not', (tester) async {
    await tester.pumpWidget(host(SoftKey(label: 'n-up', onPressed: () {})));
    expect(borderOf(tester), isNull);
    await tester.pumpWidget(
      host(SoftKey(label: 'n-up', active: true, onPressed: () {})),
    );
    expect(borderOf(tester), isNotNull);
  });

  testWidgets('the label is uppercase and fixed-width', (tester) async {
    await tester.pumpWidget(
      host(SoftKey(label: 'load area', onPressed: () {})),
    );
    final text = tester.widget<Text>(find.byType(Text));
    expect(text.data, 'LOAD AREA');
    expect(text.style?.fontFamily, 'monospace');
  });

  testWidgets('a tap calls onPressed; a key is at least 56 dp tall', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(host(SoftKey(label: 'x', onPressed: () => taps++)));
    await tester.tap(find.byType(SoftKey));
    expect(taps, 1);
    expect(
      tester.getSize(find.byType(SoftKey)).height,
      greaterThanOrEqualTo(SoftKey.minHeight),
    );
  });

  testWidgets('a key without an action ignores taps', (tester) async {
    await tester.pumpWidget(host(const SoftKey(label: 'x', onPressed: null)));
    await tester.tap(find.byType(SoftKey));
    await tester.pump();
    expect(find.byType(SoftKey), findsOneWidget);
  });
}
