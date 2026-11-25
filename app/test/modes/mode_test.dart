import 'package:chartta/modes/mode.dart';
import 'package:test/test.dart';

void main() {
  group('MAP mode soft keys', () {
    test('N-UP is boxed while north is up and unboxed while free', () {
      final up = softKeys(const MapMode(orientation: MapOrientation.northUp));
      final free = softKeys(const MapMode(orientation: MapOrientation.free));
      expect(up.single, const SoftKeySpec('N-UP', active: true));
      expect(free.single, const SoftKeySpec('N-UP', active: false));
    });
  });

  group('pressing N-UP', () {
    test('while free turns north up and faces the map north', () {
      final (mode, effect) = step(
        const MapMode(orientation: MapOrientation.free),
        Action.toggleNorthUp,
      );
      expect(mode, const MapMode(orientation: MapOrientation.northUp));
      expect(effect, Effect.faceNorth);
    });

    test('while north is up frees the orientation and leaves the map', () {
      final (mode, effect) = step(
        const MapMode(orientation: MapOrientation.northUp),
        Action.toggleNorthUp,
      );
      expect(mode, const MapMode(orientation: MapOrientation.free));
      expect(effect, isNull);
    });
  });
}
