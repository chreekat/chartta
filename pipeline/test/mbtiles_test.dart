import 'dart:io';
import 'dart:typed_data';

import 'package:pipeline/mbtiles.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('mbtiles_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('a stored tile reads back under its TMS row', () {
    final file = p.join(dir.path, 'a.mbtiles');
    final data = Uint8List.fromList([0x1a, 1, 2, 3]);
    final db = createMbtiles(file);
    putTile(db, (zoom: 14, column: 9288, row: 3920), data);
    db.close();

    final again = openMbtiles(file);
    expect(readTile(again, (zoom: 14, column: 9288, row: 3920)), data);
    expect(readTile(again, (zoom: 14, column: 9288, row: 3921)), isNull);
    expect(rawRow(again, zoom: 14, column: 9288, tmsRow: 16383 - 3920), data);
    again.close();
  });

  test('putTile twice keeps the later data (a resumed crawl overwrites)', () {
    final file = p.join(dir.path, 'b.mbtiles');
    final db = createMbtiles(file);
    putTile(db, (zoom: 8, column: 1, row: 1), Uint8List.fromList([1]));
    putTile(db, (zoom: 8, column: 1, row: 1), Uint8List.fromList([2]));
    expect(readTile(db, (zoom: 8, column: 1, row: 1)), [2]);
    expect(tileCount(db), 1);
    db.close();
  });

  test('hasTile answers without reading the blob', () {
    final file = p.join(dir.path, 'c.mbtiles');
    final db = createMbtiles(file);
    putTile(db, (zoom: 8, column: 1, row: 1), Uint8List.fromList([1]));
    expect(hasTile(db, (zoom: 8, column: 1, row: 1)), isTrue);
    expect(hasTile(db, (zoom: 8, column: 1, row: 2)), isFalse);
    db.close();
  });

  test('metadata is a name/value table readable by name', () {
    final file = p.join(dir.path, 'd.mbtiles');
    final db = createMbtiles(file);
    setMetadata(db, {'format': 'pbf', 'minzoom': '8'});
    setMetadata(db, {'minzoom': '9'});
    expect(metadata(db), {'format': 'pbf', 'minzoom': '9'});
    removeMetadata(db, ['minzoom', 'maxzoom']);
    expect(metadata(db), {'format': 'pbf'});
    db.close();
  });

  test(
    'create refuses to clobber an existing file; open refuses a missing one',
    () {
      final file = p.join(dir.path, 'e.mbtiles');
      createMbtiles(file).close();
      expect(() => createMbtiles(file), throwsA(isA<FileSystemException>()));
      expect(
        () => openMbtiles(p.join(dir.path, 'nope.mbtiles')),
        throwsA(isA<FileSystemException>()),
      );
    },
  );
}
