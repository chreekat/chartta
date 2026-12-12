import 'package:chartta/geo/geo.dart';
import 'package:chartta/points/waypoint.dart';
import 'package:chartta/routes/route.dart';
import 'package:chartta/store/nav.dart';
import 'package:chartta/store/store.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  const here = Place(lat: 68, lon: 24.1);

  test('a waypoint saved is the one read back', () {
    const lunch = Waypoint(
      index: 3,
      position: here,
      label: 'LUNCH',
      type: PointType.rest,
    );
    final read = waypointFrom(3, waypointDoc(lunch))!;
    expect(read.waypoint, lunch);
    expect(read.notUnderstood, isEmpty);
    expect(
      waypointDoc(const Waypoint(index: 1, position: here))['label'],
      null,
    );
  });

  test('a type or label this build does not understand leaves the waypoint '
      'plain or unnamed, and is named as not understood', () {
    final read = waypointFrom(2, {
      'lat': 68,
      'lon': 24.1,
      'type': 'shelter',
      'label': {'fi': 'LAAVU'},
      'later': true,
    })!;
    expect(read.waypoint, const Waypoint(index: 2, position: here));
    expect(read.notUnderstood, {'type', 'label'});
  });

  test('a waypoint whose position does not read is damaged, and left out', () {
    expect(waypointFrom(1, {'lat': 'north', 'lon': 24}), isNull);
    expect(waypointFrom(1, {'lon': 24}), isNull);
  });

  test('routes saved are the ones read back; a route whose points do not '
      'read is empty', () {
    final routes = Routes().withSequence(1, [3, 1, 2]).withCurrent(1);
    final read = routesFrom(routeDocs(routes), current: 1);
    expect(read.sequences, routes.sequences);
    expect(read.current, 1);
    expect(
      routeFrom({
        'points': [1, 'two'],
      }),
      isEmpty,
    );
  });

  group('a save of documents', () {
    test('patches only the members that changed, a removed one as null, '
        'and deletes those gone', () {
      final change = docsChanged(
        before: {
          1: {'lat': 68.0, 'label': 'A'},
          2: {'lat': 69.0},
        },
        after: {
          1: {'lat': 68.0, 'label': null},
          3: {'lat': 70.0},
        },
      );
      expect(change.patches, {
        1: {'label': null},
        3: {'lat': 70.0},
      });
      expect(change.deleted, {2});
    });

    test(
      'never writes a member not understood, unless the document is new',
      () {
        final change = docsChanged(
          before: {
            1: {'type': 'waypoint', 'label': 'A'},
          },
          after: {
            1: {'type': 'parking', 'label': 'B'},
            2: {'type': 'parking'},
          },
          offLimits: {
            1: {'type'},
            2: {'type'},
          },
        );
        expect(change.patches, {
          1: {'label': 'B'},
          2: {'type': 'parking'},
        });
      },
    );

    test('keeps the members this build does not write, and removes those '
        'it sets null', () {
      final db = bootstrap(sqlite3.openInMemory());
      addTearDown(db.close);
      db.execute(
        "INSERT INTO waypoint VALUES (1, "
        "'{\"lat\": 68, \"lon\": 24, \"label\": \"A\", \"later\": [1]}')",
      );
      writeDocs<int>(
        db,
        DocTable.waypoint,
        patches: {
          1: {'label': null, 'lat': 69},
          2: {'lat': 70, 'lon': 25, 'label': null},
        },
      );
      expect(readDocs<int>(db, DocTable.waypoint), {
        1: {
          'lat': 69,
          'lon': 24,
          'later': [1],
        },
        2: {'lat': 70, 'lon': 25},
      });
      writeDocs<int>(db, DocTable.waypoint, deleted: {1});
      expect(readDocs<int>(db, DocTable.waypoint).keys, [2]);
    });
  });

  test('a newer build\'s store survives this build reading it and saving '
      'its edits', () {
    final db = bootstrap(sqlite3.openInMemory());
    addTearDown(db.close);
    // As a newer build might write it: a point type, a member, a setting
    // value and a table this build does not know.
    db.execute('''
      CREATE TABLE track (id INTEGER PRIMARY KEY, doc TEXT NOT NULL);
      INSERT INTO track VALUES (1, '{"fixes": []}');
      INSERT INTO waypoint VALUES
        (1, '{"lat":68,"lon":24,"type":"shelter","label":"LAAVU","ele":312}'),
        (2, '{"lat":68.1,"lon":24.1,"type":"waypoint","ele":290}');
      INSERT INTO setting VALUES ('orientation', '"track-up"');
    ''');
    final read = {
      for (final MapEntry(:key, :value) in readDocs<int>(
        db,
        DocTable.waypoint,
      ).entries)
        key: waypointFrom(key, value)!,
    };
    // What this build saves: point 2 renamed, a new point 3, and point 1,
    // drawn plain, retyped.
    var waypoints = [for (final r in read.values) r.waypoint];
    waypoints = nameWaypoint(waypoints, 2, 'lunch');
    // Kept off limits by the app; the save holds even if it were not.
    waypoints = retypeWaypoint(waypoints, 1, PointType.parking);
    waypoints = [...waypoints, const Waypoint(index: 3, position: here)];
    final change = docsChanged(
      before: {
        for (final r in read.values) r.waypoint.index: waypointDoc(r.waypoint),
      },
      after: {for (final w in waypoints) w.index: waypointDoc(w)},
      offLimits: {
        for (final r in read.values)
          if (r.notUnderstood.isNotEmpty) r.waypoint.index: r.notUnderstood,
      },
    );
    writeDocs<int>(
      db,
      DocTable.waypoint,
      patches: change.patches,
      deleted: change.deleted,
    );
    writeSettings(db, {'hue': 10.0});
    final docs = readDocs<int>(db, DocTable.waypoint);
    expect(docs[1], {
      'lat': 68,
      'lon': 24,
      'type': 'shelter',
      'label': 'LAAVU',
      'ele': 312,
    });
    expect(docs[2], {
      'lat': 68.1,
      'lon': 24.1,
      'type': 'waypoint',
      'ele': 290,
      'label': 'LUNCH',
    });
    expect(
      docs[3],
      waypointDoc(const Waypoint(index: 3, position: here))..remove('label'),
    );
    expect(readSettings(db)['orientation'], 'track-up');
    expect(db.select('SELECT doc FROM track').single['doc'], '{"fixes": []}');
  });
}
