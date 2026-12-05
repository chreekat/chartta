import 'package:chartta/ui/hue.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a change is a fraction of the whole wheel, wrapping around', () {
    expect(adjustHue(120, 0.25), closeTo(210, 1e-9));
    expect(adjustHue(350, 0.1), closeTo(26, 1e-9));
    expect(adjustHue(10, -0.1), closeTo(334, 1e-9));
  });

  test('the chrome starts MPD green and keeps its saturation and lightness '
      'at every hue', () {
    expect(chromeInk(initialHue), mpdGreen);
    final green = HSLColor.fromColor(mpdGreen);
    final red = HSLColor.fromColor(chromeInk(0));
    expect(red.hue, closeTo(0, 1));
    expect(red.saturation, closeTo(green.saturation, 0.01));
    expect(red.lightness, closeTo(green.lightness, 0.01));
  });
}
