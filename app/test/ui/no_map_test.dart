import 'dart:async';

import 'package:chartta/map/fetch.dart';
import 'package:chartta/modes/mode.dart';
import 'package:chartta/ui/no_map.dart';
import 'package:chartta/ui/soft_key.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('LOAD is in inverse video while it runs, with how much is '
      'there; a failure says why, and LOAD can be pressed again', (
    tester,
  ) async {
    final loads = <Completer<void>>[];
    late void Function(int, int) progress;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NoMap(
            path: '/map.pmtiles',
            load: (onProgress) {
              progress = onProgress;
              loads.add(Completer());
              return loads.last.future;
            },
          ),
        ),
      ),
    );
    KeyDisplay display() =>
        tester.widget<SoftKey>(find.byType(SoftKey)).display;
    expect(display(), KeyDisplay.plain);

    await tester.tap(find.text('LOAD'));
    progress(1500000, 30000000);
    await tester.pump();
    expect(display(), KeyDisplay.inverse);
    expect(find.text('1.5 / 30.0 MB'), findsOneWidget);
    await tester.tap(find.text('LOAD'));
    expect(loads, hasLength(1));

    loads.last.completeError(FetchFailure.keyRefused);
    await tester.pumpAndSettle();
    expect(display(), KeyDisplay.plain);
    expect(find.text('KEY REFUSED'), findsOneWidget);
    await tester.tap(find.text('LOAD'));
    expect(loads, hasLength(2));
  });
}
