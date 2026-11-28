import 'dart:io';
import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

import 'tiles.dart';

/// An MBTiles 1.3 file: `tiles` in TMS rows plus a `metadata` table.
class Mbtiles {
  Mbtiles._(this._db);

  final Database _db;

  static Mbtiles create(String path) {
    if (File(path).existsSync()) {
      throw FileSystemException('MBTiles file already exists', path);
    }
    final db = sqlite3.open(path);
    db.execute('''
      CREATE TABLE metadata (name TEXT, value TEXT);
      CREATE UNIQUE INDEX metadata_name ON metadata (name);
      CREATE TABLE tiles (
        zoom_level INTEGER, tile_column INTEGER, tile_row INTEGER,
        tile_data BLOB
      );
      CREATE UNIQUE INDEX tile_index ON tiles (zoom_level, tile_column, tile_row);
    ''');
    return Mbtiles._(db);
  }

  static Mbtiles open(String path) {
    if (!File(path).existsSync()) {
      throw FileSystemException('MBTiles file not found', path);
    }
    return Mbtiles._(sqlite3.open(path));
  }

  void putTile(Tile tile, Uint8List data) {
    _db.execute(
      'INSERT OR REPLACE INTO tiles (zoom_level, tile_column, tile_row, tile_data) '
      'VALUES (?, ?, ?, ?)',
      [tile.zoom, tile.column, tmsRow(tile), data],
    );
  }

  Uint8List? tile(Tile tile) =>
      rawRow(zoom: tile.zoom, column: tile.column, tmsRow: tmsRow(tile));

  /// The blob as stored, addressed the way a reader addresses the table.
  Uint8List? rawRow({
    required int zoom,
    required int column,
    required int tmsRow,
  }) {
    final rows = _db.select(
      'SELECT tile_data FROM tiles '
      'WHERE zoom_level = ? AND tile_column = ? AND tile_row = ?',
      [zoom, column, tmsRow],
    );
    if (rows.isEmpty) return null;
    return rows.first['tile_data'] as Uint8List;
  }

  bool hasTile(Tile tile) => _db.select(
    'SELECT 1 FROM tiles '
    'WHERE zoom_level = ? AND tile_column = ? AND tile_row = ?',
    [tile.zoom, tile.column, tmsRow(tile)],
  ).isNotEmpty;

  int tileCount() =>
      _db.select('SELECT COUNT(*) AS n FROM tiles').first['n'] as int;

  void setMetadata(Map<String, String> values) {
    final stmt = _db.prepare(
      'INSERT OR REPLACE INTO metadata (name, value) VALUES (?, ?)',
    );
    try {
      for (final entry in values.entries) {
        stmt.execute([entry.key, entry.value]);
      }
    } finally {
      stmt.close();
    }
  }

  Map<String, String> metadata() => {
    for (final row in _db.select('SELECT name, value FROM metadata'))
      row['name'] as String: row['value'] as String,
  };

  /// Runs [body] in one transaction; bulk inserts are otherwise one fsync each.
  Future<T> transaction<T>(Future<T> Function() body) async {
    _db.execute('BEGIN');
    try {
      final result = await body();
      _db.execute('COMMIT');
      return result;
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  void close() => _db.close();
}
