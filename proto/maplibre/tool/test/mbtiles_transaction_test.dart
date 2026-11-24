import 'dart:io';
import 'dart:typed_data';

import 'package:mml_crawl/mbtiles.dart';
import 'package:mml_crawl/tiles.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test(
    'a transaction commits what its async body stored, and rolls back on error',
    () async {
      final dir = Directory.systemTemp.createTempSync('mbtiles_tx');
      addTearDown(() => dir.deleteSync(recursive: true));
      final db = Mbtiles.create(p.join(dir.path, 't.mbtiles'));

      final n = await db.transaction(() async {
        await Future<void>.delayed(const Duration(milliseconds: 1));
        db.putTile(const Tile(8, 1, 1), Uint8List.fromList([1]));
        return 1;
      });
      expect(n, 1);
      expect(db.tileCount(), 1);

      await expectLater(
        db.transaction(() async {
          db.putTile(const Tile(8, 1, 2), Uint8List.fromList([2]));
          throw StateError('boom');
        }),
        throwsStateError,
      );
      expect(db.tileCount(), 1);
      db.close();
    },
  );
}
