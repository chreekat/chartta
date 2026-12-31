import 'dart:convert';

import 'package:chartta/credits/credits.dart';
import 'package:test/test.dart';

const _us = (owner: 'Us', license: 'Free', url: 'us.example');
const _them = (owner: 'Them', license: 'Freer', url: 'them.example');

void main() {
  test('data is credited once, under every use of it, after the app', () {
    final credits = creditsFor({
      'CONTOURS': [_us],
      'ELEVATION': [_us, _them],
    });
    expect(credits.first.use, 'CHARTTA');
    expect(
      [
        for (final (:use, :owner, license: _, url: _) in credits.reversed.take(
          2,
        ))
          (use, owner),
      ],
      [('ELEVATION', 'Them'), ('CONTOURS, ELEVATION', 'Us')],
    );
  });

  test('attributions are read back as they were written', () {
    expect(attributionsIn(jsonDecode(attributionsJson([_us, _them]))), [
      _us,
      _them,
    ]);
  });
}
