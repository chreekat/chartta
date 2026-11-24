import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

import '../tiles/tile_range.dart';
import '../tiles/tile_store.dart';

/// Serves `TileLayer` from a [TileStore] and nowhere else: a tile the store
/// lacks is drawn blank, so the layer's background shows through there.
class StoreTileProvider extends TileProvider {
  StoreTileProvider(this.store);

  final TileStore store;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      StoreTileImage(
        store,
        TileId(z: coordinates.z, x: coordinates.x, y: coordinates.y),
      );
}

/// A 1 by 1 fully transparent PNG, drawn where the store has no tile.
final _blankTile = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR4nGNgAAIAAAUAAXpeqz8AAAAASUVORK5CYII=',
);

class StoreTileImage extends ImageProvider<StoreTileImage> {
  const StoreTileImage(this.store, this.id);

  final TileStore store;
  final TileId id;

  @override
  Future<StoreTileImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    StoreTileImage key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(_decode(decode));

  Future<ImageInfo> _decode(ImageDecoderCallback decode) async {
    final bytes = store.read(id) ?? _blankTile;
    final codec = await decode(await ui.ImmutableBuffer.fromUint8List(bytes));
    final frame = await codec.getNextFrame();
    codec.dispose();
    return ImageInfo(image: frame.image);
  }

  @override
  bool operator ==(Object other) =>
      other is StoreTileImage && other.store == store && other.id == id;

  @override
  int get hashCode => Object.hash(store, id);
}
