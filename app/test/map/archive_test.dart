import 'package:chartta/map/archive.dart';
import 'package:test/test.dart';

void main() {
  test('an archive of images is a raster map', () async {
    expect(await mapTilesIn('test/elevation/taivaskero.pmtiles'), (
      kind: MapKind.raster,
      minZoom: 12,
      maxZoom: 12,
    ));
  });

  test('an archive of vector tiles is a vector map', () async {
    // See README.md beside the archive.
    expect(await mapTilesIn('test/map/osm.pmtiles'), (
      kind: MapKind.vector,
      minZoom: 0,
      maxZoom: 1,
    ));
  });

  test('a missing archive is no map', () async {
    expect(await mapTilesIn('test/map/none.pmtiles'), isNull);
  });
}
