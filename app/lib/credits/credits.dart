/// Whose the app is, and the data and lettering it shows, and under which
/// licenses. Pure Dart.
library;

import 'dart:convert';

/// A work in the app: what the app takes from it, whose it is, and its
/// license, with where to read more.
typedef Credit = ({String use, String owner, String license, String url});

/// What the app itself is made of.
const List<Credit> _appCredits = [
  (
    use: 'CHARTTA',
    owner: '© 2026 Bryan Richter.',
    license: 'GNU Affero General Public License 3.0',
    url: 'github.com/chreekat/chartta',
  ),
  (
    use: 'MAP LETTERING',
    owner: 'Noto Sans, © 2022 The Noto Project Authors.',
    license: 'SIL Open Font License 1.1',
    url: 'scripts.sil.org/OFL',
  ),
];

/// Whose the data of an archive is, and its license, with where to read more,
/// as the service that sent the archive says.
typedef Attribution = ({String owner, String license, String url});

/// The attributions in [json], a list of objects; what is not one the app
/// knows how to show is ignored.
List<Attribution> attributionsIn(Object? json) => [
  if (json is List)
    for (final entry in json)
      if (entry case {
        'owner': final String owner,
        'license': final String license,
        'url': final String url,
      })
        (owner: owner, license: license, url: url),
];

/// [attributions] as [attributionsIn] reads them, once decoded.
String attributionsJson(List<Attribution> attributions) => jsonEncode([
  for (final (:owner, :license, :url) in attributions)
    {'owner': owner, 'license': license, 'url': url},
]);

/// Every credit due: the app's own, then each attribution of the data on the
/// phone once, under all the uses it is there for.
List<Credit> creditsFor(Map<String, Iterable<Attribution>> byUse) {
  final uses = <Attribution, Set<String>>{};
  for (final MapEntry(key: use, value: attributions) in byUse.entries) {
    for (final attribution in attributions) {
      (uses[attribution] ??= {}).add(use);
    }
  }
  return [
    ..._appCredits,
    for (final MapEntry(key: (:owner, :license, :url), value: uses)
        in uses.entries)
      (use: uses.join(', '), owner: owner, license: license, url: url),
  ];
}
