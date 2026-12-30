import 'dart:async';
import 'dart:io';

import 'package:chartta/advisories/advisories.dart';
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
    final near = _sight(_pallas, 10);
    const beside = (zoom: 9, column: 291, row: 122);
    expect(detailAdvisory(near, {beside: FetchFailure.notServed}), isNull);
    expect(
      detailAdvisory(near, {
        _coarse: FetchFailure.noAnswer,
        _fine: FetchFailure.notServed,
      }),
      Advisory.noDetail,
    );
    expect(
      detailAdvisory(near, {_fine: FetchFailure.noAnswer}),
      Advisory.detailNotReached,
    );
    expect(
      detailAdvisory(_sight(_pallas, 7), {_fine: FetchFailure.notServed}),
      isNull,
    );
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

    test(
      'discarding waits for a sheet on its way, and leaves nothing',
      () async {
        final kept = sheetsDir(dir.path);
        final answer = Completer<void>();
        final sheets = Sheets(
          dir: kept,
          fetch: (sheet, dir) async {
            await answer.future;
            Directory(dir).createSync(recursive: true);
            File('test/map/osm.pmtiles')
                .copySync(p.join(dir, archiveNames.map));
          },
          onChange: () {},
        )..want({_fine}, DateTime.now());
        final discarded = sheets.discard();
        answer.complete();
        await discarded;
        expect(Directory(kept).existsSync(), isFalse);
      },
    );

    test('a sheet is fetched once, asked for again only after a while when it '
        'failed, and found again when the app next opens', () async {
      final asked = <Sheet>[];
      var answer = Completer<void>();
      var changed = Completer<void>();
      Sheets open() => Sheets(
        dir: dir.path,
        fetch: (sheet, dir) async {
          asked.add(sheet);
          await answer.future;
          Directory(dir).createSync(recursive: true);
          File('test/map/osm.pmtiles').copySync(p.join(dir, archiveNames.map));
        },
        onChange: () => changed.complete(),
      );
      final sheets = open();
      final now = DateTime.now();
      sheets
        ..want({_fine}, now)
        ..want({_fine}, now);
      expect(asked, [_fine]);

      answer.completeError(FetchFailure.noAnswer);
      await changed.future;
      expect(sheets.failures, {_fine: FetchFailure.noAnswer});
      sheets.want({_fine}, now);
      expect(asked, hasLength(1));

      answer = Completer()..complete();
      changed = Completer();
      sheets.want({_fine}, now.add(const Duration(minutes: 1)));
      await changed.future;
      expect(asked, hasLength(2));
      expect(sheets.failures, isEmpty);
      expect(sheets.held, {_fine: MapKind.vector});

      changed = Completer();
      final reopened = open();
      await reopened.open();
      expect(reopened.held, sheets.held);
    });
  });
}
