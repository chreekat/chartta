import 'dart:io';
import 'dart:typed_data';

import 'package:mml_crawl/mbtiles.dart';
import 'package:mml_crawl/tiles.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('mbtiles_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('a stored tile reads back under its TMS row', () {
    final file = p.join(dir.path, 'a.mbtiles');
    final data = Uint8List.fromList([0x1a, 1, 2, 3]);
    final db = Mbtiles.create(file);
    db.putTile(const Tile(14, 9288, 3920), data);
    db.close();

    final again = Mbtiles.open(file);
    expect(again.tile(const Tile(14, 9288, 3920)), data);
    expect(again.tile(const Tile(14, 9288, 3921)), isNull);
    expect(again.rawRow(zoom: 14, column: 9288, tmsRow: 16383 - 3920), data);
    again.close();
  });

  test('putTile twice keeps the later data (a resumed crawl overwrites)', () {
    final file = p.join(dir.path, 'b.mbtiles');
    final db = Mbtiles.create(file);
    db.putTile(const Tile(8, 1, 1), Uint8List.fromList([1]));
    db.putTile(const Tile(8, 1, 1), Uint8List.fromList([2]));
    expect(db.tile(const Tile(8, 1, 1)), [2]);
    expect(db.tileCount(), 1);
    db.close();
  });

  test('hasTile answers without reading the blob', () {
    final file = p.join(dir.path, 'c.mbtiles');
    final db = Mbtiles.create(file);
    db.putTile(const Tile(8, 1, 1), Uint8List.fromList([1]));
    expect(db.hasTile(const Tile(8, 1, 1)), isTrue);
    expect(db.hasTile(const Tile(8, 1, 2)), isFalse);
    db.close();
  });

  test('metadata is a name/value table readable by name', () {
    final file = p.join(dir.path, 'd.mbtiles');
    final db = Mbtiles.create(file);
    db.setMetadata({'format': 'pbf', 'minzoom': '8'});
    db.setMetadata({'minzoom': '9'});
    expect(db.metadata(), {'format': 'pbf', 'minzoom': '9'});
    db.close();
  });

  test(
    'create refuses to clobber an existing file; open refuses a missing one',
    () {
      final file = p.join(dir.path, 'e.mbtiles');
      Mbtiles.create(file).close();
      expect(() => Mbtiles.create(file), throwsA(isA<FileSystemException>()));
      expect(
        () => Mbtiles.open(p.join(dir.path, 'nope.mbtiles')),
        throwsA(isA<FileSystemException>()),
      );
    },
  );
}
