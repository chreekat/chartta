import 'dart:async';
import 'dart:io';

import 'package:chartta/advisories/advisories.dart';
import 'package:chartta/credits/credits.dart';
import 'package:chartta/geo/geo.dart';
import 'package:chartta/map/archive.dart';
import 'package:chartta/map/fetch.dart';
import 'package:chartta/map/sheets.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// A display centered on [center], reaching [lat] and [lon] degrees from it.
MapSight _sight(
  Place center,
  double zoom, {
  double lat = .1,
  double lon = .1,
}) => (
  zoom: zoom,
  center: center,
  northWest: Place(lat: center.lat + lat, lon: center.lon - lon),
  southEast: Place(lat: center.lat - lat, lon: center.lon + lon),
);

const _pallas = Place(lat: 68.0, lon: 24.1);
const _world = (zoom: 0, column: 0, row: 0);
const _coarse = (zoom: 6, column: 36, row: 15);
const _fine = (zoom: 9, column: 290, row: 122);

void main() {
  test(
    'each grid is needed from its own zoom on, that at the center first',
    () {
      expect(sheetsNeeded(_sight(_pallas, 5.9)), {_world});
      expect(sheetsNeeded(_sight(_pallas, 6)), {_world, _coarse});
      expect(sheetsNeeded(_sight(_pallas, 9)), {_world, _coarse, _fine});
      final wide = sheetsNeeded(_sight(_pallas, 9, lon: .7)).toList();
      expect(wide.take(3), [_world, _coarse, _fine]);
      expect(
        {
          for (final sheet in wide)
            if (sheet.zoom == 9) sheet.column,
        },
        {289, 290, 291},
      );
    },
  );

  test('a display past the edges of the map needs what is on it', () {
    const pole = Place(lat: 89, lon: 0);
    expect(sheetsNeeded(_sight(pole, 0, lat: 178, lon: 200)), {_world});
    expect(sheetsNeeded(_sight(pole, 6, lat: 1)).map((sheet) => sheet.row), {
      0,
    });
  });

  test('a display across the antimeridian needs the sheets on both sides', () {
    const fiji = Place(lat: -17, lon: 179.95);
    expect(
      {
        for (final sheet in sheetsNeeded(_sight(fiji, 9)))
          if (sheet.zoom == 9) sheet.column,
      },
      {511, 0},
    );
  });

  test('the advisory is for the sheets at the center, the finest first', () {
    Advisory? advisory(double zoom, Map<Sheet, FetchFailure> troubles) =>
        detailAdvisory(_sight(_pallas, zoom), (sheet) => troubles[sheet]);
    const beside = (zoom: 9, column: 291, row: 122);
    expect(advisory(10, {beside: FetchFailure.notServed}), isNull);
    expect(
      advisory(10, {
        _coarse: FetchFailure.noAnswer,
        _fine: FetchFailure.notServed,
      }),
      Advisory.noDetail,
    );
    expect(
      advisory(10, {_fine: FetchFailure.noAnswer}),
      Advisory.detailNotReached,
    );
    expect(advisory(7, {_fine: FetchFailure.notServed}), isNull);
  });

  group('sheets on the phone', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('sheets'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('sheets are kept in the newest directory made for them, the only one '
        'left', () {
      final first = sheetsDir(dir.path);
      expect(sheetsDir(dir.path), first);
      final second = newSheetsDir(dir.path);
      expect(second, isNot(first));
      expect(sheetsDir(dir.path), second);
      expect(Directory(first).existsSync(), isFalse);
    });

    const beside = (zoom: 9, column: 291, row: 122);
    const map = (sheet: _fine, archive: Archive.map);
    const elevation = (sheet: _fine, archive: Archive.elevation);
    const contours = (sheet: _fine, archive: Archive.contours);
    const besideMap = (sheet: beside, archive: Archive.map);

    /// What the service has of every sheet, by hash.
    late Map<Archive, String> served;
    late List<Attribution> credits;

    /// Why the service says nothing of what it has, if it does not.
    FetchFailure? silent;

    /// How many times the service was asked what it has.
    late int questions;
    late List<Piece> asked;
    late Completer<void> answer;
    late void Function(double fraction) gain;
    late DateTime now;
    late Completer<void> changed;

    /// Sheets whose fetches each wait for a new [answer], or to be abandoned.
    Sheets open() => Sheets(
      dir: dir.path,
      clock: () => now,
      onChange: () {
        if (!changed.isCompleted) changed.complete();
      },
      ask: (client, sheet) async {
        questions++;
        if (silent case final failure?) throw failure;
        return {
          for (final MapEntry(key: archive, value: sha256) in served.entries)
            archive: (
              url: Uri(path: sheetPath(sheet)),
              sha256: sha256,
              size: 1,
              credits: credits,
            ),
        };
      },
      fetch: (client, archive, served, dir, {required onGain}) async {
        final [zoom, column, row] = [
          for (final part in served.url.pathSegments) int.parse(part),
        ];
        asked.add((
          sheet: (zoom: zoom, column: column, row: row),
          archive: archive,
        ));
        gain = onGain;
        answer = Completer();
        await answer.future;
        Directory(dir).createSync(recursive: true);
        keepCredits(archive, served, dir: dir);
        final file = File(p.join(dir, archiveFile(archive, served.sha256)));
        if (served.sha256 == 'undrawable') {
          file.writeAsBytesSync(
            File(p.join('test', 'map', 'osm.pmtiles')).readAsBytesSync()
              ..[99] = 0,
          );
        } else {
          File(p.join('test', 'map', 'osm.pmtiles')).copySync(file.path);
        }
      },
    );
    setUp(() {
      served = {for (final archive in Archive.values) archive: 'old'};
      credits = const [];
      silent = null;
      questions = 0;
      asked = [];
      now = DateTime(2026);
      changed = Completer();
    });

    /// Has [sheets] want [needed], and lets the first fetch begin.
    Future<void> want(
      Sheets sheets,
      Set<Sheet> needed, {
      Network network = Network.metered,
    }) async {
      sheets.want(needed, network: network);
      await pumpEventQueue();
    }

    /// Ends the fetch under way, and lets the next begin.
    Future<void> end([FetchFailure? failure]) async {
      changed = Completer();
      if (failure == null) {
        answer.complete();
      } else {
        answer.completeError(failure);
      }
      await changed.future;
      await pumpEventQueue();
    }

    /// Sheets holding all there is of [_fine].
    Future<Sheets> full() async {
      final sheets = open();
      await want(sheets, {_fine});
      for (final _ in Archive.values) {
        await end();
      }
      asked.clear();
      questions = 0;
      return sheets;
    }

    test(
      'one archive comes at a time, every map before any contours, those '
      'before any elevations, and is there when the app next opens',
      () async {
        final sheets = open();
        await want(sheets, {_fine, beside});
        expect(asked, [map]);
        await end();
        expect(asked, [map, besideMap]);
        expect(sheets.held, {_fine: MapKind.vector});
        await end();
        expect(asked.last, contours);
        await end();
        expect(sheets.contours, {_fine: 1});
        await end();
        expect(asked.last, elevation);
        await end();
        expect(sheets.hasElevations(_fine), isTrue);
        final reopened = open();
        await reopened.open();
        expect(reopened.held.keys, {_fine, beside});
        expect(reopened.contours[_fine], 1);
        expect(reopened.hasElevations(_fine), isTrue);
        expect(reopened.hasElevations(beside), isFalse);
      },
    );

    test('the service is asked what it has of a sheet once a day', () async {
      final sheets = await full();
      now = now.add(const Duration(hours: 23));
      await want(sheets, {_fine});
      expect(questions, 0);
      now = now.add(const Duration(hours: 1));
      await want(sheets, {_fine});
      await want(sheets, {_fine});
      expect(questions, 1);
      expect(asked, isEmpty);
    });

    test('a newer map comes only over an unmetered network, and the one here '
        'is drawn until then', () async {
      final sheets = await full();
      final old = sheets.fileOf(_fine, Archive.map);
      served[Archive.map] = 'new';
      now = now.add(const Duration(days: 1));
      await want(sheets, {_fine});
      expect(questions, 1);
      expect(asked, isEmpty);
      await want(sheets, {_fine}, network: Network.unmetered);
      expect(asked, [map]);
      gain(.4);
      expect(sheets.mapPercent, isNull);
      expect(sheets.fileOf(_fine, Archive.map), old);
      await end();
      expect(asked, [map]);
      expect(sheets.fileOf(_fine, Archive.map), isNot(old));
      // The map may still be reading it.
      expect(File(old).existsSync(), isTrue);
      final reopened = open();
      await reopened.open();
      expect(
        reopened.fileOf(_fine, Archive.map),
        sheets.fileOf(_fine, Archive.map),
      );
      expect(File(old).existsSync(), isFalse);
    });

    test('a map the phone lacks comes before a newer one', () async {
      final sheets = await full();
      served[Archive.map] = 'new';
      now = now.add(const Duration(days: 1));
      await want(sheets, {_fine, beside}, network: Network.unmetered);
      expect(asked, [besideMap]);
    });

    test('failing to ask for anything newer is no trouble, and is not tried '
        'again for an hour', () async {
      for (final failure in [FetchFailure.noAnswer, FetchFailure.keyRefused]) {
        final sheets = await full();
        now = now.add(const Duration(days: 1));
        silent = failure;
        await want(sheets, {_fine});
        expect(sheets.trouble(_fine), isNull);
        expect(sheets.trouble(beside), isNull);
        now = now.add(const Duration(minutes: 59));
        await want(sheets, {_fine});
        expect(questions, 1);
        now = now.add(const Duration(minutes: 1));
        await want(sheets, {_fine});
        expect(questions, 2);
        silent = null;
        dir.listSync().forEach((held) => held.deleteSync(recursive: true));
      }
    });

    test('a sheet the service no longer has stays on the phone', () async {
      final sheets = await full();
      now = now.add(const Duration(days: 1));
      silent = FetchFailure.notServed;
      await want(sheets, {_fine}, network: Network.unmetered);
      expect(sheets.held, {_fine: MapKind.vector});
      expect(asked, isEmpty);
    });

    test('a newer map the app cannot draw comes once, and does not replace the '
        'one here', () async {
      final sheets = await full();
      final old = sheets.fileOf(_fine, Archive.map);
      served[Archive.map] = 'undrawable';
      now = now.add(const Duration(days: 1));
      await want(sheets, {_fine}, network: Network.unmetered);
      await end();
      now = now.add(const Duration(days: 1));
      await want(sheets, {_fine}, network: Network.unmetered);
      expect(asked, [map]);
      expect(sheets.fileOf(_fine, Archive.map), old);
      final reopened = open();
      await reopened.open();
      expect(reopened.fileOf(_fine, Archive.map), old);
    });

    test('a kind of archive the service adds to a sheet comes to a phone that '
        'has the rest', () async {
      served.remove(Archive.contours);
      final sheets = open();
      await want(sheets, {_fine});
      await end();
      await end();
      expect(asked, [map, elevation]);
      served[Archive.contours] = 'old';
      now = now.add(const Duration(days: 1));
      await want(sheets, {_fine});
      expect(asked.last, contours);
    });

    test('whose the data is comes with it, stays with it, and is put right '
        'without fetching it again', () async {
      const us = (owner: 'Us', license: 'Free', url: 'us.example');
      const them = (owner: 'Them', license: 'Free', url: 'them.example');
      credits = [us];
      final sheets = await full();
      expect(sheets.attributions[Archive.map], {us});
      credits = [us, them];
      now = now.add(const Duration(days: 1));
      await want(sheets, {_fine});
      expect(asked, isEmpty);
      expect(sheets.attributions[Archive.map], {us, them});
      final reopened = open();
      await reopened.open();
      expect(reopened.attributions[Archive.elevation], {us, them});
    });

    test('what an older app kept is held, and not fetched again', () async {
      final osm = File(p.join('test', 'map', 'osm.pmtiles'));
      final kept = Directory(p.join(dir.path, sheetPath(_fine)))
        ..createSync(recursive: true);
      for (final archive in Archive.values) {
        osm.copySync(p.join(kept.path, '${archive.name}.pmtiles'));
        served[archive] = await sha256Of(osm.path);
      }
      final sheets = open();
      await sheets.open();
      expect(sheets.held, {_fine: MapKind.vector});
      await want(sheets, {_fine}, network: Network.unmetered);
      expect(questions, 1);
      expect(asked, isEmpty);
    });

    test('an interrupted fetch goes on at once, and is no trouble', () async {
      final sheets = open();
      await want(sheets, {_fine});
      await end(FetchFailure.interrupted);
      expect(asked, [map, map]);
      expect(sheets.trouble(_fine), isNull);
    });

    test('trouble is over, and how much is here known, once some of a sheet '
        'comes', () async {
      for (final failure in [FetchFailure.noAnswer, FetchFailure.notServed]) {
        final sheets = open();
        await want(sheets, {_fine});
        await end(failure);
        expect(sheets.trouble(_fine), failure);
        expect(sheets.mapPercent, isNull);
        now = now.add(const Duration(minutes: 1));
        await want(sheets, {_fine});
        expect(sheets.mapPercent, isNull);
        gain(0);
        expect(sheets.mapPercent, 0);
        changed = Completer();
        gain(0.42);
        expect(changed.isCompleted, isTrue);
        expect(sheets.mapPercent, 42);
        expect(sheets.trouble(_fine), isNull);
      }
    });

    test('no answer troubles every sheet not held, and nothing is asked for '
        'until a while after, longer each time up to a minute', () async {
      final sheets = open();
      await want(sheets, {_fine});
      for (final seconds in [10, 20, 40, 60, 60]) {
        asked.clear();
        await end(FetchFailure.noAnswer);
        expect(sheets.trouble(beside), FetchFailure.noAnswer);
        now = now.add(Duration(seconds: seconds - 1));
        await want(sheets, {beside});
        expect(asked, isEmpty);
        now = now.add(const Duration(seconds: 1));
        await want(sheets, {beside});
        expect(asked, [besideMap]);
      }
    });

    test(
      'a sheet on its way is put off for one needed in its place or at the '
      'center, but not for one elsewhere, and discarding waits for nothing',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        final requests = StreamIterator(server);
        final sheets = Sheets(
          dir: sheetsDir(dir.path),
          onChange: () {},
          ask: (client, sheet) => fetchManifest(
            client,
            Uri.parse('http://localhost:${server.port}/${sheetPath(sheet)}'),
            key: 'key',
          ),
          fetch: (_, _, _, _, {required onGain}) async {},
        )..want({_fine});
        await requests.moveNext();
        expect(requests.current.uri.path, '/9/290/122');
        sheets.want({beside});
        await requests.moveNext();
        expect(requests.current.uri.path, '/9/291/122');
        expect(sheets.trouble(_fine), isNull);
        sheets.want({_fine, beside}, center: {_fine});
        await requests.moveNext();
        expect(requests.current.uri.path, '/9/290/122');
        // Neither puts it off, so the next request is this test's own.
        sheets
          ..want({_fine, beside}, center: {_fine})
          ..want({beside, _fine});
        await pumpEventQueue();
        final other = HttpClient();
        addTearDown(() => other.close(force: true));
        final asked = other
            .get('localhost', server.port, 'other')
            .then((request) => request.close());
        await requests.moveNext();
        expect(requests.current.uri.path, '/other');
        await requests.current.response.close();
        await asked;
        await sheets.discard();
        expect(Directory(sheets.dir).existsSync(), isFalse);
      },
    );

    test('a sheet refused troubles itself alone, and is asked for again after '
        'a minute', () async {
      final sheets = open();
      await want(sheets, {_fine, beside});
      await end(FetchFailure.notServed);
      expect(asked, [map, besideMap]);
      expect(sheets.trouble(_fine), FetchFailure.notServed);
      expect(sheets.trouble(beside), isNull);
      await end(FetchFailure.notServed);
      asked.clear();
      await want(sheets, {_fine});
      expect(asked, isEmpty);
      now = now.add(const Duration(minutes: 1));
      await want(sheets, {_fine});
      expect(asked, [map]);
    });
  });
}
