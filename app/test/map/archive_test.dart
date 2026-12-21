import 'package:chartta/map/archive.dart';
import 'package:test/test.dart';

void main() {
  test('an archive of images is a raster map', () async {
    expect(
      await mapKindOf('test/elevation/taivaskero.pmtiles'),
      MapKind.raster,
    );
  });

  test('an archive of vector tiles is a vector map', () async {
    // See README.md beside the archive.
    expect(await mapKindOf('test/map/osm.pmtiles'), MapKind.vector);
  });

  test('a missing archive is no map', () async {
    expect(await mapKindOf('test/map/none.pmtiles'), isNull);
  });
}
