import 'dart:convert';

/// The list of Protomaps' daily builds of its OpenStreetMap basemap.
final buildsUrl = Uri.https('build-metadata.protomaps.dev', '/builds.json');

/// The newest build that the builds list [json] names.
Uri latestBuild(String json) {
  final keys = [
    for (final build in jsonDecode(json) as List<Object?>)
      if (build case {'key': final String key} when key.endsWith('.pmtiles'))
        key,
  ];
  if (keys.isEmpty) throw FormatException('no build in the list', json);
  // A key is the build's date, yyyymmdd.pmtiles.
  keys.sort();
  return Uri.https('build.protomaps.com', '/${keys.last}');
}
