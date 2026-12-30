import 'dart:io';

import 'package:chartta/map/glyphs.dart';
import 'package:chartta/map/style.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every range has a file, as MapLibre draws nothing of a tile that '
      'needs one without', () async {
    final dir = Directory.systemTemp.createTempSync('glyphs');
    addTearDown(() => dir.deleteSync(recursive: true));
    await installGlyphs(dir.path);
    final font = Directory(p.join(dir.path, labelFont));
    expect(font.listSync(), hasLength(256));
    expect(File(p.join(font.path, '65280-65535.pbf')).existsSync(), isTrue);
  });

  test('every bundled glyph range lands under the label font\'s '
      'directory', () async {
    final dir = Directory.systemTemp.createTempSync('glyphs');
    addTearDown(() => dir.deleteSync(recursive: true));
    await installGlyphs(dir.path);
    for (final range in glyphRanges) {
      final file = File(p.join(dir.path, labelFont, '$range.pbf'));
      expect(
        file.readAsBytesSync(),
        File('assets/glyphs/$labelFont/$range.pbf').readAsBytesSync(),
      );
    }
  });
}
