import 'dart:typed_data';

import 'package:chartta_tb_flutter_map/main.dart';
import 'package:chartta_tb_flutter_map/tiles/downloader.dart';
import 'package:chartta_tb_flutter_map/tiles/mml.dart';
import 'package:chartta_tb_flutter_map/tiles/test_area.dart';
import 'package:chartta_tb_flutter_map/tiles/tile_range.dart';
import 'package:chartta_tb_flutter_map/tiles/tile_store.dart';
import 'package:chartta_tb_flutter_map/ui/soft_key.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';

SoftKey softKey(WidgetTester tester, String label) =>
    tester.widget<SoftKey>(find.widgetWithText(SoftKey, label));

MapCamera camera(WidgetTester tester) =>
    tester.state<MapPageState>(find.byType(MapPage)).controller.camera;

void main() {
  late TileStore store;
  setUp(() => store = TileStore.inMemory());
  tearDown(() => store.close());

  Widget app({
    MmlApiKey Function() apiKey = MmlApiKey.fromEnvironment,
    TileFetcher Function(MmlApiKey)? fetcherFor,
    ZoomRange zooms = testZooms,
  }) => CharttaApp(
    store: store,
    apiKey: apiKey,
    fetcherFor:
        fetcherFor ??
        (_) =>
            (id) async => const FetchRefused(599),
    downloadZooms: zooms,
  );

  testWidgets('only drag, pinch zoom and pinch move are live gestures', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
    expect(
      map.options.interactionOptions.flags,
      InteractiveFlag.drag |
          InteractiveFlag.pinchZoom |
          InteractiveFlag.pinchMove,
    );
    expect(map.options.onTap, isNull);
    expect(map.options.onLongPress, isNull);
  });

  testWidgets('N-UP is boxed at start and the map is unrotated', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    expect(softKey(tester, 'N-UP').state, KeyState.active);
    expect(softKey(tester, 'HDG-UP').state, KeyState.inactive);
    expect(camera(tester).rotation, 0);
  });

  testWidgets('HDG-UP rotates the map and takes the box', (tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.widgetWithText(SoftKey, 'HDG-UP'));
    await tester.pump();
    expect(softKey(tester, 'HDG-UP').state, KeyState.active);
    expect(softKey(tester, 'N-UP').state, KeyState.inactive);
    expect(camera(tester).rotation, MapPage.fixedHeading);

    await tester.tap(find.widgetWithText(SoftKey, 'N-UP'));
    await tester.pump();
    expect(softKey(tester, 'N-UP').state, KeyState.active);
    expect(camera(tester).rotation, 0);
  });

  testWidgets('the status row shows zoom, store size and attribution', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    expect(find.textContaining('Z'), findsWidgets);
    expect(find.textContaining('MB'), findsOneWidget);
    expect(find.text('© Maanmittauslaitos'), findsOneWidget);
  });

  testWidgets('DL AREA without a key fails loudly on the key itself', (
    tester,
  ) async {
    await tester.pumpWidget(app(apiKey: () => MmlApiKey('')));
    await tester.tap(find.widgetWithText(SoftKey, 'DL AREA'));
    await tester.pump();
    expect(find.widgetWithText(SoftKey, 'NO KEY'), findsOneWidget);
    expect(store.tileCount(), 0);
  });

  testWidgets('DL AREA fills the store and reports completion', (tester) async {
    await tester.pumpWidget(
      app(
        apiKey: () => MmlApiKey('test'),
        fetcherFor: (_) =>
            (id) async => FetchedTile(Uint8List(3)),
        zooms: const ZoomRange(min: 8, max: 9),
      ),
    );
    await tester.tap(find.widgetWithText(SoftKey, 'DL AREA'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(SoftKey, 'DL DONE'), findsOneWidget);
    expect(
      store.tileCount(),
      testArea.tileCountOver(const ZoomRange(min: 8, max: 9)),
    );
  });

  testWidgets('a refusal shows its status on the key', (tester) async {
    await tester.pumpWidget(
      app(
        apiKey: () => MmlApiKey('test'),
        fetcherFor: (_) =>
            (id) async => const FetchRefused(429),
        zooms: const ZoomRange(min: 8, max: 8),
      ),
    );
    await tester.tap(find.widgetWithText(SoftKey, 'DL AREA'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(SoftKey, 'DL 429'), findsOneWidget);
  });
}
