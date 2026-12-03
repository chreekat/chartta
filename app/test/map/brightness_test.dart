import 'package:chartta/map/brightness.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a change is a fraction of the range from the dimmest to full, '
      'and brightness stays within it', () {
    final range = 1 - minBrightness;
    expect(adjustBrightness(0.6, 0.25), closeTo(0.6 + range / 4, 1e-9));
    expect(adjustBrightness(0.95, 0.1), 1);
    expect(adjustBrightness(minBrightness + 0.05, -0.1), minBrightness);
  });
}
