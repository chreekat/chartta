import 'dart:io';
import 'dart:typed_data';

import 'package:chartta/ui/label_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test("label text's ascent and descent are Chartta Mono's", () {
    final font = ByteData.sublistView(
      File('vendor/fonts/CharttaMono-Bold.ttf').readAsBytesSync(),
    );
    int table(String tag) {
      final count = font.getUint16(4);
      for (var i = 0; i < count; i++) {
        final record = 12 + 16 * i;
        final name = String.fromCharCodes([
          for (var j = 0; j < 4; j++) font.getUint8(record + j),
        ]);
        if (name == tag) return font.getUint32(record + 8);
      }
      throw StateError('no $tag table');
    }

    final unitsPerEm = font.getUint16(table('head') + 18);
    final hhea = table('hhea');
    expect(font.getInt16(hhea + 4) / unitsPerEm, labelAscent);
    expect(-font.getInt16(hhea + 6) / unitsPerEm, labelDescent);
  });
}
