/// The app's saved state, in SQLite, readable by every version of the app
/// and kept whole by every version's writes; ARCHITECTURE.md's decision 8
/// has the rule. Pure Dart.
library;

import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

/// Opens the store at [path], creating the file and any table it lacks.
Database openStore(String path) => bootstrap(sqlite3.open(path));

/// [db] with every table this build reads, adding those it lacks and
/// leaving every other table and row as it is.
Database bootstrap(Database db) {
  // A setting's value is JSON; see writeSettings.
  db.execute(
    'CREATE TABLE IF NOT EXISTS setting '
    '(key TEXT PRIMARY KEY, value TEXT NOT NULL)',
  );
  return db;
}

/// Every setting in [db] by key, its value decoded from JSON; one that
/// does not decode is left out.
Map<String, Object?> readSettings(Database db) => {
  for (final row in db.select('SELECT key, value FROM setting'))
    if (_decoded(row['value']) case (final value,)) row['key'] as String: value,
};

/// [text] decoded from JSON, or null when it is not JSON.
(Object?,)? _decoded(Object? text) {
  if (text is! String) return null;
  try {
    return (jsonDecode(text),);
  } on FormatException {
    return null;
  }
}

/// Saves [settings] into [db] in one transaction, each value merged into
/// the one stored under its key as a JSON merge patch: an object keeps
/// the members this build does not write, and any other value replaces
/// the stored one. Keys not in [settings] stay as they are.
void writeSettings(Database db, Map<String, Object?> settings) {
  if (settings.isEmpty) return;
  final upsert = db.prepare(
    'INSERT INTO setting (key, value) VALUES (?1, json(?2)) '
    'ON CONFLICT (key) DO UPDATE SET value = CASE '
    'WHEN json_valid(value) THEN json_patch(value, excluded.value) '
    'ELSE excluded.value END',
  );
  db.execute('BEGIN');
  try {
    for (final MapEntry(:key, :value) in settings.entries) {
      upsert.execute([key, jsonEncode(value)]);
    }
    db.execute('COMMIT');
  } catch (_) {
    db.execute('ROLLBACK');
    rethrow;
  } finally {
    upsert.close();
  }
}
