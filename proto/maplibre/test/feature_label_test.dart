import 'package:chartta_tb_maplibre/feature_label.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre/maplibre.dart';

void main() {
  test('no feature is a dash', () {
    expect(featureLabel([]), '-');
  });

  test(
    'the top feature shows its source layer and Finnish name, uppercased',
    () {
      expect(
        featureLabel([
          const RenderedFeature(
            id: 1,
            sourceLayer: 'nimisto',
            layerId: 'nimisto-maasto-vedet',
            properties: {'nimi_fin': 'Pallastunturi', 'nimi_swe': 'x'},
          ),
          const RenderedFeature(
            id: 2,
            sourceLayer: 'maasto_alue',
            properties: {},
          ),
        ]),
        'NIMISTO PALLASTUNTURI',
      );
    },
  );

  test(
    'a nameless feature falls back to its kind, then to the layer alone',
    () {
      expect(
        featureLabel([
          const RenderedFeature(
            id: 1,
            sourceLayer: 'rakennus',
            properties: {'kohdeluokka': 42210},
          ),
        ]),
        'RAKENNUS 42210',
      );
      expect(
        featureLabel([
          const RenderedFeature(id: 1, sourceLayer: 'korkeus', properties: {}),
        ]),
        'KORKEUS',
      );
    },
  );
}
