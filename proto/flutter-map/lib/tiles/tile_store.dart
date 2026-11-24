import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

import 'tile_range.dart';

/// Raster tiles in one SQLite table, `tile(z, x, y, bytes, fetched_at)`.
///
/// A rowid table, not WITHOUT ROWID: tile blobs overflow a clustered index's
/// pages and cost 9% more disk that way (measured, see README.md).
/// The map layer reads only from here; see `StoreTileProvider`.
class TileStore {
  TileStore._(this._db) {
    _db.execute('''
      CREATE TABLE IF NOT EXISTS tile (
        z INTEGER NOT NULL,
        x INTEGER NOT NULL,
        y INTEGER NOT NULL,
        bytes BLOB NOT NULL,
        fetched_at INTEGER NOT NULL,
        PRIMARY KEY (z, x, y)
      )
    ''');
    _read = _db.prepare(
      'SELECT bytes FROM tile WHERE z = ? AND x = ? AND y = ?',
    );
    _write = _db.prepare(
      'INSERT OR REPLACE INTO tile (z, x, y, bytes, fetched_at) '
      'VALUES (?, ?, ?, ?, ?)',
    );
  }

  factory TileStore.open(String path) => TileStore._(sqlite3.open(path));

  factory TileStore.inMemory() => TileStore._(sqlite3.openInMemory());

  final Database _db;
  late final PreparedStatement _read;
  late final PreparedStatement _write;

  Uint8List? read(TileId id) {
    final rows = _read.select([id.z, id.x, id.y]);
    return rows.isEmpty ? null : rows.first.columnAt(0) as Uint8List;
  }

  bool contains(TileId id) => read(id) != null;

  /// [fetchedAt] is kept as whole seconds since the Unix epoch, UTC.
  void write(TileId id, Uint8List bytes, {required DateTime fetchedAt}) {
    _write.execute([
      id.z,
      id.x,
      id.y,
      bytes,
      fetchedAt.toUtc().millisecondsSinceEpoch ~/ 1000,
    ]);
  }

  int tileCount({int? z}) {
    final rows = z == null
        ? _db.select('SELECT COUNT(*) FROM tile')
        : _db.select('SELECT COUNT(*) FROM tile WHERE z = ?', [z]);
    return rows.first.columnAt(0) as int;
  }

  /// Sum of the stored PNG bytes, without SQLite's own overhead.
  int payloadBytes() =>
      _db
              .select('SELECT COALESCE(SUM(LENGTH(bytes)), 0) FROM tile')
              .first
              .columnAt(0)
          as int;

  /// Size of the database as SQLite accounts for it (pages times page size);
  /// equals the file size for an on-disk store.
  int databaseBytes() {
    final pages = _db.select('PRAGMA page_count').first.columnAt(0) as int;
    final pageSize = _db.select('PRAGMA page_size').first.columnAt(0) as int;
    return pages * pageSize;
  }

  /// Runs [body] inside one transaction; bulk writes are far faster this way.
  void batch(void Function() body) {
    _db.execute('BEGIN');
    try {
      body();
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  void close() {
    _read.close();
    _write.close();
    _db.close();
  }
}
