import 'dart:io';

import 'package:chartta/store/settings.dart';
import 'package:chartta/store/store.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  Database fresh() => bootstrap(sqlite3.openInMemory());

  test('a setting saved is there when the store is opened again', () {
    final dir = Directory.systemTemp.createTempSync('chartta_store');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/chartta.sqlite';
    final first = openStore(path);
    expect(settingsFrom(readSettings(first)).hue, const Absent<double>());
    writeSettings(first, settingsDoc(hue: 200));
    first.close();
    final again = openStore(path);
    addTearDown(again.close);
    expect(settingsFrom(readSettings(again)).hue, const Known(200.0));
  });

  test('a save keeps what this build does not write: other keys, and an '
      'object\'s other members', () {
    final db = fresh();
    addTearDown(db.close);
    db.execute(
      "INSERT INTO setting VALUES ('later', '1'), "
      "('camera', '{\"zoom\": 9, \"tilt\": 30}')",
    );
    writeSettings(db, {
      'hue': 50.0,
      'camera': {'zoom': 12},
    });
    expect(readSettings(db), {
      'later': 1,
      'camera': {'zoom': 12, 'tilt': 30},
      'hue': 50.0,
    });
  });

  test('a value that is not JSON is skipped on reading and replaced on '
      'saving', () {
    final db = fresh();
    addTearDown(db.close);
    db.execute("INSERT INTO setting VALUES ('hue', 'green')");
    expect(readSettings(db), isEmpty);
    writeSettings(db, {'hue': 10.0});
    expect(readSettings(db), {'hue': 10.0});
  });

  test('a setting is absent, understood, or not understood, and unknown '
      'ones are ignored', () {
    expect(settingsFrom({'later': 1}).hue, const Absent<double>());
    expect(settingsFrom({'hue': 200}).hue, const Known(200.0));
    for (final value in ['green', 400, null]) {
      expect(settingsFrom({'hue': value}).hue, const NotUnderstood<double>());
    }
  });

  test('a save writes only what changed, and never a setting not '
      'understood', () {
    final before = settingsDoc(hue: 120);
    final after = settingsDoc(hue: 130);
    expect(
      settingsChanged((hue: const Absent()), before: before, after: after),
      {'hue': 130.0},
    );
    expect(
      settingsChanged((hue: const Known(120)), before: before, after: before),
      isEmpty,
    );
    expect(
      settingsChanged(
        (hue: const NotUnderstood()),
        before: before,
        after: after,
      ),
      isEmpty,
    );
  });

  test('opening keeps tables and rows this build does not know', () {
    final db = sqlite3.openInMemory();
    addTearDown(db.close);
    db.execute('CREATE TABLE later (x)');
    db.execute("INSERT INTO later VALUES ('kept')");
    bootstrap(db);
    expect(db.select('SELECT x FROM later').single['x'], 'kept');
  });

  group('every store in the corpus reads with this build', () {
    // What each store in test/store/corpus/ holds, as this build reads it.
    final expected = <String, Settings>{
      '001-hue.sql': (hue: const Known(200.0)),
    };
    final files = Directory('test/store/corpus')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.sql'))
        .toList();

    test('each store has its expectation', () {
      expect({
        for (final f in files) f.uri.pathSegments.last,
      }, expected.keys.toSet());
    });

    for (final file in files) {
      final name = file.uri.pathSegments.last;
      test(name, () {
        final db = sqlite3.openInMemory();
        addTearDown(db.close);
        db.execute(file.readAsStringSync());
        expect(settingsFrom(readSettings(bootstrap(db))), expected[name]);
      });
    }
  });
}
