import 'dart:typed_data';

import 'package:chartta_tb_flutter_map/tiles/tile_range.dart';
import 'package:chartta_tb_flutter_map/tiles/tile_store.dart';
import 'package:test/test.dart';

void main() {
  late TileStore store;
  setUp(() => store = TileStore.inMemory());
  tearDown(() => store.close());

  const tile = TileId(z: 8, x: 144, y: 60);
  final png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2, 3]);
  final when = DateTime.utc(2026, 11, 24, 12);

  test('a missing tile reads as null', () {
    expect(store.read(tile), isNull);
    expect(store.contains(tile), isFalse);
  });

  test('a written tile reads back byte for byte', () {
    store.write(tile, png, fetchedAt: when);
    expect(store.read(tile), png);
    expect(store.contains(tile), isTrue);
  });

  test('rewriting a tile replaces it instead of duplicating', () {
    store.write(tile, png, fetchedAt: when);
    final newer = Uint8List.fromList([9, 9, 9]);
    store.write(tile, newer, fetchedAt: when.add(const Duration(days: 1)));
    expect(store.read(tile), newer);
    expect(store.tileCount(), 1);
  });

  test('tile counts can be asked per zoom', () {
    store.write(tile, png, fetchedAt: when);
    store.write(const TileId(z: 9, x: 1, y: 1), png, fetchedAt: when);
    store.write(const TileId(z: 9, x: 1, y: 2), png, fetchedAt: when);
    expect(store.tileCount(), 3);
    expect(store.tileCount(z: 9), 2);
    expect(store.tileCount(z: 10), 0);
  });

  test('payload bytes add up', () {
    store.write(tile, png, fetchedAt: when);
    store.write(const TileId(z: 9, x: 1, y: 1), Uint8List(10), fetchedAt: when);
    expect(store.payloadBytes(), png.length + 10);
  });

  test('the database size is at least one page', () {
    expect(store.databaseBytes(), greaterThan(0));
  });
}
