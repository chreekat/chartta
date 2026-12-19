import 'dart:typed_data';

import 'package:chartta/elevation/elevation.dart';
import 'package:chartta/geo/geo.dart';
import 'package:test/test.dart';

void main() {
  test('a Terrarium pixel is red*256 + green + blue/256 - 32768 meters', () {
    expect(terrariumMeters(128, 0, 0), 0);
    expect(terrariumMeters(131, 42, 0), 810);
    expect(terrariumMeters(127, 255, 128), -0.5);
  });

  group('tilePoint', () {
    test('Pallas (68.0 N, 24.1 E) is in z14 column 9288 row 3920 '
        '(checked against MML)', () {
      final point = tilePoint(const Place(lat: 68.0, lon: 24.1), 14);
      expect((point.column, point.row), (9288, 3920));
      expect(point.x, inInclusiveRange(0, 1));
      expect(point.y, inInclusiveRange(0, 1));
    });

    test('the equator at Greenwich is the corner of four tiles', () {
      expect(tilePoint(const Place(lat: 0, lon: 0), 1), (
        column: 1,
        row: 1,
        x: 0.0,
        y: 0.0,
      ));
    });
  });

  group('heightAt', () {
    // Two rows of two: 0 and 10 in the north, 20 and 30 in the south.
    final tile = (size: 2, meters: Float32List.fromList([0, 10, 20, 30]));

    test('is a pixel\'s own height at its middle', () {
      expect(heightAt(tile, 0.25, 0.25), 0);
      expect(heightAt(tile, 0.75, 0.25), 10);
      expect(heightAt(tile, 0.25, 0.75), 20);
    });

    test('is the mean of the four pixels where they meet', () {
      expect(heightAt(tile, 0.5, 0.5), 15);
    });

    test('runs evenly from one pixel\'s middle to the next', () {
      expect(heightAt(tile, 0.375, 0.25), 2.5);
    });

    test('keeps the edge\'s heights out to the edge', () {
      expect(heightAt(tile, 0, 0), 0);
      expect(heightAt(tile, 1, 1), 30);
    });
  });

  group('elevationsAt', () {
    // See README.md beside the archive.
    const archive = 'test/elevation/taivaskero.pmtiles';
    const summit = Place(lat: 68.07494, lon: 24.05362);

    test('reads Taivaskero\'s summit, 809 m on the map, within a meter '
        'and a half', () async {
      final elevations = await elevationsAt(archive, [summit]);
      expect(elevations[summit], closeTo(809, 1.5));
    });

    test('has no elevation for a place the archive has no tile for', () async {
      const helsinki = Place(lat: 60.17, lon: 24.94);
      expect(await elevationsAt(archive, [summit, helsinki]), {
        summit: anything,
      });
    });

    test('has no elevations without an archive', () async {
      expect(await elevationsAt('test/elevation/none.pmtiles', [summit]), {});
    });
  });
}
