import 'package:pipeline/protomaps.dart';
import 'package:test/test.dart';

void main() {
  test('the latest build is the newest key, wherever the list puts it', () {
    expect(
      latestBuild(
        '[{"key": "20261220.pmtiles", "size": 1},'
        ' {"key": "20261221.pmtiles", "size": 2},'
        ' {"key": "20261219.pmtiles", "size": 3}]',
      ),
      Uri.parse('https://build.protomaps.com/20261221.pmtiles'),
    );
  });

  test('a list with no build is refused', () {
    expect(() => latestBuild('[]'), throwsFormatException);
  });
}
