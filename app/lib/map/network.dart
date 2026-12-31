/// What kind of network the phone is on.
library;

import 'package:flutter/services.dart';

import 'sheets.dart';

/// The phone's connection now; metered where the phone cannot say.
Future<Network> phoneNetwork() async {
  try {
    final metered = await const MethodChannel('chartta/network')
        .invokeMethod<bool>('metered');
    return metered == false ? Network.unmetered : Network.metered;
  } on Object {
    // No such channel off Android, or any failure.
    return Network.metered;
  }
}
