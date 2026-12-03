import 'dart:developer';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// The file, in the app's external files directory, that holds the debug
/// build's VM service address for `run-hot.sh` to reattach by.
const serviceNoteFile = 'vm-service';

/// In a debug build, writes this process's VM service address to
/// [serviceNoteFile]; nothing in a release build.
Future<void> noteService() async {
  if (!kDebugMode) return;
  final uri = (await Service.getInfo()).serverUri;
  final dir = await getExternalStorageDirectory();
  if (uri == null || dir == null) return;
  await File(p.join(dir.path, serviceNoteFile)).writeAsString('$uri');
}
