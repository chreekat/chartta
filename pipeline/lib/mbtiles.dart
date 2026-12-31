/// MBTiles 1.3 files: `tiles` in TMS rows plus a `metadata` table, read and
/// written through a plain sqlite3 [Database].
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

import 'tiles.dart';

/// A new, empty MBTiles file at [path], which must not exist yet.
Database createMbtiles(String path) {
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
  return db;
}

/// The existing MBTiles file at [path].
Database openMbtiles(String path) {
  if (!File(path).existsSync()) {
    throw FileSystemException('MBTiles file not found', path);
  }
  return sqlite3.open(path);
}

/// Stores [data] as [tile], replacing what was there.
void putTile(Database db, Tile tile, Uint8List data) {
  db.execute(
    'INSERT OR REPLACE INTO tiles (zoom_level, tile_column, tile_row, tile_data) '
    'VALUES (?, ?, ?, ?)',
    [tile.zoom, tile.column, tmsRow(tile), data],
  );
}

/// The data stored for [tile], if any.
Uint8List? readTile(Database db, Tile tile) =>
    rawRow(db, zoom: tile.zoom, column: tile.column, tmsRow: tmsRow(tile));

/// The blob as stored, addressed the way a reader addresses the table.
Uint8List? rawRow(
  Database db, {
  required int zoom,
  required int column,
  required int tmsRow,
}) {
  final rows = db.select(
    'SELECT tile_data FROM tiles '
    'WHERE zoom_level = ? AND tile_column = ? AND tile_row = ?',
    [zoom, column, tmsRow],
  );
  if (rows.isEmpty) return null;
  return rows.first['tile_data'] as Uint8List;
}

/// Whether [tile] is stored, without reading its data.
bool hasTile(Database db, Tile tile) => db.select(
  'SELECT 1 FROM tiles '
  'WHERE zoom_level = ? AND tile_column = ? AND tile_row = ?',
  [tile.zoom, tile.column, tmsRow(tile)],
).isNotEmpty;

int tileCount(Database db) =>
    db.select('SELECT COUNT(*) AS n FROM tiles').first['n'] as int;

/// Sets each of [values], keeping the other metadata.
void setMetadata(Database db, Map<String, String> values) {
  final stmt = db.prepare(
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

/// Removes the metadata of these [names], if there is any.
void removeMetadata(Database db, List<String> names) {
  for (final name in names) {
    db.execute('DELETE FROM metadata WHERE name = ?', [name]);
  }
}

Map<String, String> metadata(Database db) => {
  for (final row in db.select('SELECT name, value FROM metadata'))
    row['name'] as String: row['value'] as String,
};

/// Runs [body] in one transaction; bulk inserts are otherwise one fsync each.
Future<T> transaction<T>(Database db, Future<T> Function() body) async {
  db.execute('BEGIN');
  try {
    final result = await body();
    db.execute('COMMIT');
    return result;
  } catch (_) {
    db.execute('ROLLBACK');
    rethrow;
  }
}
