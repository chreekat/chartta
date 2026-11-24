import 'dart:async';
import 'dart:convert';

import 'package:chartta_tb_flutter_map/map/store_tile_provider.dart';
import 'package:chartta_tb_flutter_map/tiles/tile_range.dart';
import 'package:chartta_tb_flutter_map/tiles/tile_store.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

/// A 2 by 2 red RGBA PNG.
final png2x2 = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAYAAABytg0kAAAAEUlEQVR4nGP4z8DwH4QZYAwAR8oH+WdZbrcAAAAASUVORK5CYII=',
);

Future<ImageInfo> resolve(ImageProvider provider) {
  final done = Completer<ImageInfo>();
  provider
      .resolve(ImageConfiguration.empty)
      .addListener(
        ImageStreamListener(
          (info, _) => done.complete(info),
          onError: (error, _) => done.completeError(error),
        ),
      );
  return done.future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late TileStore store;
  setUp(() => store = TileStore.inMemory());
  tearDown(() => store.close());

  const id = TileId(z: 8, x: 144, y: 60);

  test('a stored tile decodes to its own image', () async {
    store.write(id, png2x2, fetchedAt: DateTime.now());
    final info = await resolve(StoreTileImage(store, id));
    expect(info.image.width, 2);
    expect(info.image.height, 2);
  });

  test(
    'a tile missing from the store decodes to the blank placeholder',
    () async {
      final info = await resolve(StoreTileImage(store, id));
      expect(info.image.width, 1);
      expect(info.image.height, 1);
    },
  );

  test('providers for the same tile and store are the same cache key', () {
    expect(StoreTileImage(store, id), StoreTileImage(store, id));
    expect(
      StoreTileImage(store, id).hashCode,
      StoreTileImage(store, id).hashCode,
    );
  });
}
