import 'package:chartta/map/fetch.dart';
import 'package:test/test.dart';

final _from = Uri.parse('https://chart.example/v1/pallas/manifest.json');

void main() {
  test('a manifest names both archives, by paths on its own host; what the '
      'app does not know is ignored', () {
    final archives = archivesIn('''
      {
        "released": "2027-01-01",
        "map": {"path": "/v1/o/aa", "sha256": "aa", "size": 3, "zoom": 13},
        "elevation": {"path": "/v1/o/bb", "sha256": "bb", "size": 5}
      }''', from: _from);
    expect(archives, (
      map: (
        url: Uri.parse('https://chart.example/v1/o/aa'),
        sha256: 'aa',
        size: 3,
      ),
      elevation: (
        url: Uri.parse('https://chart.example/v1/o/bb'),
        sha256: 'bb',
        size: 5,
      ),
    ));
  });

  for (final (what, manifest) in [
    ('not JSON', '<html>'),
    ('without an archive', '{"map": {"path": "/a", "sha256": "a", "size": 1}}'),
    (
      'with an archive missing its size',
      '{"map": {"path": "/a", "sha256": "a"}, "elevation": {}}',
    ),
  ]) {
    test('a manifest $what is not understood', () {
      expect(
        () => archivesIn(manifest, from: _from),
        throwsA(FetchFailure.notUnderstood),
      );
    });
  }
}
