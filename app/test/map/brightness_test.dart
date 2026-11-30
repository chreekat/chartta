import 'package:chartta/map/brightness.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('brightness stays between its dimmest and full', () {
    expect(adjustBrightness(0.7, 0.1), closeTo(0.8, 1e-9));
    expect(adjustBrightness(0.95, 0.1), 1);
    expect(adjustBrightness(minBrightness + 0.05, -0.1), minBrightness);
  });
}
