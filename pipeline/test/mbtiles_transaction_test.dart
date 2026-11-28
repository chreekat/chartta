import 'dart:io';
import 'dart:typed_data';

import 'package:pipeline/mbtiles.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test(
    'a transaction commits what its async body stored, and rolls back on error',
    () async {
      final dir = Directory.systemTemp.createTempSync('mbtiles_tx');
      addTearDown(() => dir.deleteSync(recursive: true));
      final db = createMbtiles(p.join(dir.path, 't.mbtiles'));

      final n = await transaction(db, () async {
        await Future<void>.delayed(const Duration(milliseconds: 1));
        putTile(db, (zoom: 8, column: 1, row: 1), Uint8List.fromList([1]));
        return 1;
      });
      expect(n, 1);
      expect(tileCount(db), 1);

      await expectLater(
        transaction(db, () async {
          putTile(db, (zoom: 8, column: 1, row: 2), Uint8List.fromList([2]));
          throw StateError('boom');
        }),
        throwsStateError,
      );
      expect(tileCount(db), 1);
      db.close();
    },
  );
}
