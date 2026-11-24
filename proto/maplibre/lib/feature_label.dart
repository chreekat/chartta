import 'package:maplibre/maplibre.dart';

/// MML's name properties, in the order the style's labels prefer them.
const _nameKeys = [
  'nimi_fin',
  'nimi_swe',
  'nimi_sme',
  'nimi_sms',
  'nimi_smn',
  'nimi_suomi',
  'nimi_ruotsi',
];

/// Properties that classify a feature when it has no name.
const _kindKeys = ['laji', 'kohdeluokka', 'luokka', 'teema', 'alaryhma'];

/// `SOURCE-LAYER NAME` for the topmost feature, or `-` for none.
String featureLabel(List<RenderedFeature> features) {
  if (features.isEmpty) return '-';
  final top = features.first;
  final layer = top.sourceLayer ?? top.layerId ?? '?';
  final name =
      _first(top.properties, _nameKeys) ??
      _first(top.properties, _kindKeys) ??
      '';
  return '$layer $name'.trim().toUpperCase();
}

String? _first(Map<String, Object?> properties, List<String> keys) {
  for (final key in keys) {
    final value = properties[key];
    if (value != null && '$value'.isNotEmpty) return '$value';
  }
  return null;
}
