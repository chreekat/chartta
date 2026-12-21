import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import 'style.dart';

/// The Unicode ranges of [labelFont] the app bundles: Basic Latin and
/// Latin-1, Latin Extended-A and B, and general punctuation.
const glyphRanges = ['0-255', '256-511', '8192-8447'];

/// Copies the bundled glyphs of [labelFont] under [dir], where [osmStyle]
/// reads them. A character outside [glyphRanges] is not drawn.
Future<void> installGlyphs(String dir) async {
  final font = Directory(p.join(dir, labelFont))..createSync(recursive: true);
  for (final range in glyphRanges) {
    final data = await rootBundle.load('assets/glyphs/$labelFont/$range.pbf');
    File(p.join(font.path, '$range.pbf')).writeAsBytesSync(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
  }
}
