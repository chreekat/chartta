import 'dart:async';
import 'dart:io';

import 'package:chartta/advisories/advisories.dart';
import 'package:chartta/geo/geo.dart';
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

    late List<Piece> asked;
    late Completer<void> answer;
    late void Function(double fraction) gain;
    late DateTime now;
    late Completer<void> changed;

    /// Sheets whose fetches each wait for a new [answer], or to be abandoned.
    Sheets open() => Sheets(
      dir: dir.path,
      clock: () => now,
      onChange: () => changed.complete(),
      fetch: (client, piece, dir, {required onGain}) async {
        asked.add(piece);
        gain = onGain;
        answer = Completer();
        await answer.future;
        Directory(dir).createSync(recursive: true);
        File(p.join('test', 'map', 'osm.pmtiles'))
            .copySync(p.join(dir, piece.archive.fileName));
      },
    );
    setUp(() {
      asked = [];
      now = DateTime(2026);
      changed = Completer();
    });

    /// Ends the fetch under way, and lets the next begin.
    Future<void> end([FetchFailure? failure]) async {
      changed = Completer();
      if (failure == null) {
        answer.complete();
      } else {
        answer.completeError(failure);
      }
      await changed.future;
    }

    test(
      'one archive comes at a time, every map before any contours, those '
      'before any elevations, and is there when the app next opens',
      () async {
        final sheets = open()..want({_fine, beside});
        expect(asked, [map]);
        await end();
        expect(asked, [map, besideMap]);
        expect(sheets.held.keys, {_fine});
        await end();
        expect(asked.last, contours);
        await end();
        expect(sheets.contours, {_fine: 1});
        await end();
        expect(asked.last, elevation);
        await end();
        expect(sheets.hasElevations(_fine), isTrue);
        changed = Completer();
        final reopened = open();
        await reopened.open();
        expect(reopened.held.keys, {_fine, beside});
        expect(reopened.contours[_fine], 1);
        expect(reopened.hasElevations(_fine), isTrue);
        expect(reopened.hasElevations(beside), isFalse);
      },
    );

    test('contours come for every grid, the finest first', () async {
      const coarse = (zoom: 6, column: 36, row: 15);
      const world = (zoom: 0, column: 0, row: 0);
      open().want({world, coarse, _fine});
      for (var i = 0; i < 5; i++) {
        await end();
      }
      expect(asked.sublist(3), [
        for (final sheet in [_fine, coarse, world])
          (sheet: sheet, archive: Archive.contours),
      ]);
    });

    test('an interrupted fetch goes on at once, and is no trouble', () async {
      final sheets = open()..want({_fine});
      await end(FetchFailure.interrupted);
      expect(asked, [map, map]);
      expect(sheets.trouble(_fine), isNull);
    });

    test('trouble is over, and how much is here known, once some of a sheet '
        'comes', () async {
      for (final failure in [FetchFailure.noAnswer, FetchFailure.notServed]) {
        final sheets = open()..want({_fine});
        await end(failure);
        expect(sheets.trouble(_fine), failure);
        expect(sheets.mapPercent, isNull);
        now = now.add(const Duration(minutes: 1));
        sheets.want({_fine});
        expect(sheets.mapPercent, isNull);
        changed = Completer();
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
      final sheets = open()..want({_fine});
      for (final seconds in [10, 20, 40, 60, 60]) {
        asked.clear();
        await end(FetchFailure.noAnswer);
        expect(sheets.trouble(beside), FetchFailure.noAnswer);
        now = now.add(Duration(seconds: seconds - 1));
        sheets.want({beside});
        expect(asked, isEmpty);
        now = now.add(const Duration(seconds: 1));
        sheets.want({beside});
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
          fetch: (client, piece, dir, {required onGain}) => fetchArchive(
            client,
            Uri.parse(
              'http://localhost:${server.port}/${sheetPath(piece.sheet)}',
            ),
            piece.archive,
            key: 'key',
            dir: dir,
            onGain: onGain,
          ),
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
      final sheets = open()..want({_fine, beside});
      await end(FetchFailure.notServed);
      expect(asked, [map, besideMap]);
      expect(sheets.trouble(_fine), FetchFailure.notServed);
      expect(sheets.trouble(beside), isNull);
      await end(FetchFailure.notServed);
      asked.clear();
      sheets.want({_fine});
      expect(asked, isEmpty);
      now = now.add(const Duration(minutes: 1));
      sheets.want({_fine});
      expect(asked, [map]);
    });
  });
}
