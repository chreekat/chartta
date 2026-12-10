import 'package:chartta/routes/closing.dart';
import 'package:test/test.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 10, 12);
  DateTime at(int seconds) => t0.add(Duration(seconds: seconds));

  /// [closing] after a distance each second from [from], for [seconds],
  /// closing at [kmh], and heading to [destination].
  Closing walk(
    Closing closing, {
    required int from,
    required int seconds,
    required double startKm,
    required double kmh,
    int destination = 1,
  }) {
    var c = closing;
    for (var s = 0; s < seconds; s++) {
      c = closingAfter(c, destination, at(from + s), startKm - kmh * s / 3600);
    }
    return c;
  }

  test('the closing speed is how fast the distance to the destination '
      'shrinks, over the last few minutes', () {
    final c = walk(const Closing(), from: 0, seconds: 120, startKm: 5, kmh: 4);
    expect(closingSpeed(c), closeTo(4, 1e-6));
  });

  test('a closing speed needs 15 s of distances', () {
    final short = walk(
      const Closing(),
      from: 0,
      seconds: 10,
      startKm: 5,
      kmh: 4,
    );
    expect(closingSpeed(short), isNull);
    final enough = walk(
      short,
      from: 10,
      seconds: 10,
      startKm: 5 - 4 * 10 / 3600,
      kmh: 4,
    );
    expect(closingSpeed(enough), closeTo(4, 1e-6));
    expect(closingSpeed(const Closing()), isNull);
  });

  test('only the last five minutes count', () {
    final slow = walk(
      const Closing(),
      from: 0,
      seconds: 600,
      startKm: 5,
      kmh: 2,
    );
    final fast = walk(
      slow,
      from: 600,
      seconds: 300,
      startKm: 5 - 2 * 600 / 3600,
      kmh: 5,
    );
    expect(closingSpeed(fast), closeTo(5, 0.05));
  });

  test('jitter averages out', () {
    var c = const Closing();
    for (var s = 0; s < 300; s++) {
      // 10 m of jitter, alternating.
      final jitter = s.isEven ? 0.01 : -0.01;
      c = closingAfter(c, 1, at(s), 5 - 4 * s / 3600 + jitter);
    }
    expect(closingSpeed(c), closeTo(4, 0.1));
  });

  test('a new destination starts the distances over, keeping the last '
      'closing speed until they span a minute', () {
    final c = walk(const Closing(), from: 0, seconds: 120, startKm: 5, kmh: 4);
    final next = closingAfter(c, 2, at(120), 3);
    expect(next.destination, 2);
    expect(closingSpeed(next), closeTo(4, 1e-6));
    final settled = walk(
      next,
      from: 120,
      seconds: 120,
      startKm: 3,
      kmh: 2,
      destination: 2,
    );
    expect(closingSpeed(settled), closeTo(2, 1e-6));
  });

  test('ETE is the distance at the closing speed, none when barely '
      'closing, moving away, or more than ten hours off', () {
    expect(ete(2, 4), const Duration(minutes: 30));
    expect(ete(2, null), isNull);
    expect(ete(2, 0.4), isNull);
    expect(ete(2, -3), isNull);
    expect(ete(50, 4), isNull);
  });

  test('ETE reads as HH:MM from five minutes on, M:SS under five', () {
    expect(eteText(const Duration(hours: 1, minutes: 5, seconds: 40)), '01:05');
    expect(eteText(const Duration(minutes: 5)), '00:05');
    expect(eteText(const Duration(minutes: 4, seconds: 59)), '4:59');
    expect(eteText(const Duration(seconds: 7)), '0:07');
  });
}
