import 'dart:convert';

import 'package:mml_crawl/fonts.dart';
import 'package:test/test.dart';

void main() {
  test('collects plain and expression text-font values from every layer', () {
    final style = jsonEncode({
      'layers': [
        {'type': 'line', 'layout': {}},
        {
          'type': 'symbol',
          'layout': {
            'text-font': ['Plain'],
          },
        },
        {
          'type': 'symbol',
          'layout': {
            'text-font': [
              'match',
              ['get', 'teema'],
              'Vedet',
              [
                'literal',
                ['Left'],
              ],
              [
                'literal',
                ['Plain'],
              ],
            ],
          },
        },
        {
          'type': 'symbol',
          'layout': {
            'text-font': [
              'step',
              ['zoom'],
              [
                'literal',
                ['Plain'],
              ],
              6,
              [
                'literal',
                ['Bold'],
              ],
            ],
          },
        },
      ],
    });
    expect(fontStacksInStyle(style), {'Plain', 'Left', 'Bold'});
  });

  test('a stack of several fonts is one comma-joined glyph request', () {
    final style = jsonEncode({
      'layers': [
        {
          'type': 'symbol',
          'layout': {
            'text-font': ['A', 'B'],
          },
        },
      ],
    });
    expect(fontStacksInStyle(style), {'A,B'});
  });
}
