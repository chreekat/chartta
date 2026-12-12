import 'dart:io';

import 'package:chartta/geo/geo.dart';
import 'package:chartta/modes/mode.dart';
import 'package:chartta/points/waypoint.dart';
import 'package:chartta/routes/navigation.dart';
import 'package:chartta/store/nav.dart';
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
    writeSettings(first, {'hue': 200.0});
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
    Map<String, Object?> doc(double hue) =>
        settingsDoc(hue: hue, brightness: 0.7, map: const MapMode());
    expect(
      settingsChanged(settingsFrom({}), before: doc(120), after: doc(130)),
      {'hue': 130.0},
    );
    expect(
      settingsChanged(
        settingsFrom({'hue': 120}),
        before: doc(120),
        after: doc(120),
      ),
      isEmpty,
    );
    expect(
      settingsChanged(
        settingsFrom({'hue': 'green'}),
        before: doc(120),
        after: doc(130),
      ),
      isEmpty,
    );
  });

  test('the options, brightness and camera saved are the ones read back, '
      'and the app opens on the main page with them', () {
    const map = MapMode(
      orientation: MapOrientation.free,
      centering: Centering.following,
      presentPosition: PresentPosition.shown,
      waypointData: WaypointData.shown,
      bezel: Bezel.hidden,
      grid: Grid.hidden,
      inactiveRoutes: InactiveRoutes.hidden,
      subPage: ShowSubPage(),
    );
    const camera = (
      center: Place(lat: 68, lon: 24.1),
      zoom: 12.5,
      bearing: 30.0,
    );
    final db = fresh();
    addTearDown(db.close);
    writeSettings(
      db,
      settingsDoc(hue: 10, brightness: 0.5, map: map, camera: camera),
    );
    final read = settingsFrom(readSettings(db));
    expect(startingMap(read), map.copyWith(subPage: const NoSubPage()));
    expect(read.brightness, const Known(0.5));
    expect(read.camera, const Known(camera));
    expect(startingMap(settingsFrom({})), const MapMode());
  });

  test('the current route and navigation saved are the ones read back; '
      'ones not understood are not', () {
    const navigation = Navigation(
      leg: 2,
      direct: 5,
      origin: Place(lat: 68, lon: 24),
    );
    final db = fresh();
    addTearDown(db.close);
    Map<String, Object?> doc(Navigation navigation) => settingsDoc(
      hue: 1,
      brightness: 0.7,
      map: const MapMode(),
      currentRoute: 3,
      navigation: navigation,
    );
    writeSettings(db, doc(navigation));
    var read = settingsFrom(readSettings(db));
    expect(read.currentRoute, const Known(3));
    expect(read.navigation, const Known(navigation));
    // A direct route ended and no origin: the stored ones go.
    writeSettings(db, doc(const Navigation(leg: 2)));
    read = settingsFrom(readSettings(db));
    expect(read.navigation, const Known(Navigation(leg: 2)));
    expect(
      settingsFrom({
        'currentRoute': 'M',
        'navigation': {'leg': -1},
      }),
      isA<Settings>()
          .having((s) => s.currentRoute, 'currentRoute', isA<NotUnderstood>())
          .having((s) => s.navigation, 'navigation', isA<NotUnderstood>()),
    );
  });

  test('a camera lacking its bearing faces north; one this build cannot read '
      'is not understood', () {
    expect(
      settingsFrom({
        'camera': {'lat': 68, 'lon': 24, 'zoom': 10},
      }).camera,
      const Known((center: Place(lat: 68, lon: 24), zoom: 10.0, bearing: 0.0)),
    );
    for (final camera in [
      {'lat': 68, 'lon': 24},
      {'lat': 'north', 'lon': 24, 'zoom': 10},
      {'lat': 68, 'lon': 24, 'zoom': 10, 'bearing': 'up'},
    ]) {
      expect(settingsFrom({'camera': camera}).camera, isA<NotUnderstood>());
    }
  });

  test('an option or brightness not understood puts its key off limits and '
      'keeps its default', () {
    final read = settingsFrom({
      'orientation': 'track-up',
      'brightness': 7,
      'grid': 'hidden',
    });
    expect(offLimitsOf(read), {
      Action.toggleNorthUp,
      Action.openBrightnessMenu,
    });
    expect(startingMap(read).orientation, const MapMode().orientation);
    expect(startingMap(read).grid, Grid.hidden);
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
    final expected = <String, void Function(Settings, Database)>{
      '001-hue.sql': (read, _) {
        expect(read.hue, const Known(200.0));
        expect(startingMap(read), const MapMode());
      },
      '002-settings.sql': (read, _) {
        expect(read.hue, const Known(200.0));
        expect(read.brightness, const Known(0.5));
        expect(
          startingMap(read),
          const MapMode(
            orientation: MapOrientation.free,
            centering: Centering.following,
            presentPosition: PresentPosition.shown,
            waypointData: WaypointData.shown,
            bezel: Bezel.hidden,
            grid: Grid.hidden,
            inactiveRoutes: InactiveRoutes.hidden,
          ),
        );
        expect(
          read.camera,
          const Known((
            center: Place(lat: 68, lon: 24.1),
            zoom: 12.5,
            bearing: 30.0,
          )),
        );
        expect(offLimitsOf(read), isEmpty);
      },
      '003-nav.sql': (read, db) {
        expect(read.currentRoute, const Known(1));
        expect(
          read.navigation,
          const Known(Navigation(leg: 1, origin: Place(lat: 68, lon: 24))),
        );
        expect(
          [
            for (final MapEntry(:key, :value) in readDocs<int>(
              db,
              DocTable.waypoint,
            ).entries)
              waypointFrom(key, value)!.waypoint,
          ],
          const [
            Waypoint(
              index: 1,
              position: Place(lat: 68, lon: 24.1),
              type: PointType.start,
            ),
            Waypoint(
              index: 2,
              position: Place(lat: 68.05, lon: 24.15),
              label: 'LUNCH',
              type: PointType.rest,
            ),
            Waypoint(
              index: 4,
              position: Place(lat: 68.1, lon: 24.2),
              type: PointType.night,
            ),
          ],
        );
        final routes = routesFrom(readDocs<String>(db, DocTable.route));
        expect(routes.sequences[0], isEmpty);
        expect(routes.sequences[1], [1, 2, 4]);
      },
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
        expected[name]!(settingsFrom(readSettings(bootstrap(db))), db);
      });
    }
  });
}
