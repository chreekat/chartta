/// The app's saved state, in SQLite, readable by every version of the app
/// and kept whole by every version's writes; ARCHITECTURE.md's decision 8
/// has the rule. A table has its key columns and one JSON value, every
/// other field a member of that JSON; tables are only ever added, nothing
/// gates on a schema version, and a new field is a new member with a
/// default. Pure Dart.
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
  // A row's doc is a JSON object; see writeDocs.
  for (final table in DocTable.values) {
    db.execute(
      'CREATE TABLE IF NOT EXISTS ${table.name} '
      '(${table.key} ${table.keyType} PRIMARY KEY, doc TEXT NOT NULL)',
    );
  }
  return db;
}

/// A table of JSON documents, each under its key.
enum DocTable {
  /// The waypoints, by number.
  waypoint('id', 'INTEGER'),

  /// The routes, by name.
  route('name', 'TEXT');

  const DocTable(this.key, this.keyType);

  final String key;
  final String keyType;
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
/// the members this build does not write and loses those it sets null,
/// and any other value replaces the stored one. Keys not in [settings]
/// stay as they are.
void writeSettings(Database db, Map<String, Object?> settings) {
  if (settings.isEmpty) return;
  final upsert = db.prepare(
    "INSERT INTO setting (key, value) VALUES (?1, json_patch('{}', ?2)) "
    'ON CONFLICT (key) DO UPDATE SET value = CASE '
    'WHEN json_valid(value) THEN json_patch(value, json(?2)) '
    'ELSE excluded.value END',
  );
  _transaction(db, () {
    for (final MapEntry(:key, :value) in settings.entries) {
      upsert.execute([key, jsonEncode(value)]);
    }
  }, upsert.close);
}

/// Every document in [table] by its key; one that is not a JSON object is
/// left out.
Map<K, Map<String, Object?>> readDocs<K>(Database db, DocTable table) => {
  for (final row in db.select('SELECT ${table.key}, doc FROM ${table.name}'))
    if (_decoded(row['doc']) case (final Map<String, Object?> doc,))
      row[table.key] as K: doc,
};

/// Saves into [table] of [db], in one transaction, each of [patches]
/// merged into the document under its key as a JSON merge patch (members
/// it lacks stay, and a null member is removed), and removes the
/// documents under [deleted].
void writeDocs<K>(
  Database db,
  DocTable table, {
  Map<K, Map<String, Object?>> patches = const {},
  Set<K> deleted = const {},
}) {
  if (patches.isEmpty && deleted.isEmpty) return;
  final upsert = db.prepare(
    'INSERT INTO ${table.name} (${table.key}, doc) '
    "VALUES (?1, json_patch('{}', ?2)) "
    'ON CONFLICT (${table.key}) DO UPDATE SET doc = CASE '
    'WHEN json_valid(doc) THEN json_patch(doc, json(?2)) '
    'ELSE excluded.doc END',
  );
  final delete = db.prepare(
    'DELETE FROM ${table.name} WHERE ${table.key} = ?1',
  );
  _transaction(
    db,
    () {
      for (final MapEntry(:key, :value) in patches.entries) {
        upsert.execute([key, jsonEncode(value)]);
      }
      for (final key in deleted) {
        delete.execute([key]);
      }
    },
    () {
      upsert.close();
      delete.close();
    },
  );
}

/// What a save of documents keyed by [K] writes, going from [before] to
/// [after]: each document's members that changed, a removed one as null,
/// but none of those a document's [offLimits] names while it is in
/// [before]; and the keys of those [after] lacks.
({Map<K, Map<String, Object?>> patches, Set<K> deleted}) docsChanged<K>({
  required Map<K, Map<String, Object?>> before,
  required Map<K, Map<String, Object?>> after,
  Map<K, Set<String>> offLimits = const {},
}) {
  final patches = <K, Map<String, Object?>>{};
  for (final MapEntry(:key, value: doc) in after.entries) {
    final was = before[key] ?? const {};
    final Set<String> locked = before.containsKey(key)
        ? offLimits[key] ?? const {}
        : const {};
    final patch = {
      for (final member in {...was.keys, ...doc.keys})
        if (!locked.contains(member) &&
            jsonEncode(doc[member]) != jsonEncode(was[member]))
          member: doc[member],
    };
    if (patch.isNotEmpty) patches[key] = patch;
  }
  return (
    patches: patches,
    deleted: {
      for (final key in before.keys)
        if (!after.containsKey(key)) key,
    },
  );
}

/// Runs [work] in a transaction on [db], then [done] either way.
void _transaction(Database db, void Function() work, void Function() done) {
  db.execute('BEGIN');
  try {
    work();
    db.execute('COMMIT');
  } catch (_) {
    db.execute('ROLLBACK');
    rethrow;
  } finally {
    done();
  }
}
