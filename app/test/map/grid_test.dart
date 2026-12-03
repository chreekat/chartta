import 'package:chartta/map/grid.dart';
import 'package:test/test.dart';

void main() {
  test('three grid squares span the display\'s narrow side', () {
    expect(gridSquare(width: 390, height: 800), 130);
    expect(gridSquare(width: 800, height: 390), 130);
  });

  test('the grid status is the square\'s side in kilometers, or meters '
      'under one', () {
    expect(gridStatus(12.4), '12KM');
    expect(gridStatus(3.74), '3.7KM');
    expect(gridStatus(1), '1.0KM');
    expect(gridStatus(0.853), '850M');
    expect(gridStatus(0.04), '40M');
  });
}
