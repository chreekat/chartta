import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chartta_flutter/main.dart';

void main() {
  testWidgets('the button toggles the you-are-here marker', (tester) async {
    await tester.pumpWidget(const CharttaApp());

    expect(find.byKey(MapPage.markerKey), findsNothing);

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pump();
    expect(find.byKey(MapPage.markerKey), findsOneWidget);

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pump();
    expect(find.byKey(MapPage.markerKey), findsNothing);
  });
}
