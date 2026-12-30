import 'package:flutter/material.dart';

import '../map/fetch.dart';
import '../modes/mode.dart';
import 'soft_key.dart';

/// The display while the phone has no map: why, and a key that loads one.
class NoMap extends StatefulWidget {
  const NoMap({required this.path, required this.load, super.key});

  /// Where the map's archive would be.
  final String path;

  /// Loads the map, telling how many bytes of how many are there. Throws a
  /// [FetchFailure].
  final Future<void> Function(void Function(int bytes, int of) onProgress) load;

  @override
  State<NoMap> createState() => _NoMapState();
}

/// Where loading the map stands.
sealed class _Load {
  const _Load();
}

final class _Idle extends _Load {
  const _Idle();
}

final class _Loading extends _Load {
  const _Loading({required this.bytes, required this.of});

  final int bytes;

  /// Zero until known.
  final int of;
}

final class _Failed extends _Load {
  const _Failed(this.failure);

  final FetchFailure failure;
}

class _NoMapState extends State<NoMap> {
  _Load _load = const _Idle();

  Future<void> _onLoad() async {
    if (_load is _Loading) return;
    setState(() => _load = const _Loading(bytes: 0, of: 0));
    try {
      await widget.load((bytes, of) {
        if (mounted) setState(() => _load = _Loading(bytes: bytes, of: of));
      });
      if (mounted) setState(() => _load = const _Idle());
    } on FetchFailure catch (failure) {
      if (mounted) setState(() => _load = _Failed(failure));
    }
  }

  static String _megabytes(int bytes) => (bytes / 1e6).toStringAsFixed(1);

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('NO MAP AT ${widget.path}', textAlign: TextAlign.center),
        SoftKey(
          label: 'LOAD',
          display: switch (_load) {
            _Loading() => KeyDisplay.inverse,
            _Idle() || _Failed() => KeyDisplay.plain,
          },
          alignment: Alignment.center,
          onPressed: _onLoad,
        ),
        Text(switch (_load) {
          _Idle() || _Loading(of: 0) => '',
          _Loading(:final bytes, :final of) =>
            '${_megabytes(bytes)} / ${_megabytes(of)} MB',
          _Failed(:final failure) => failureText(failure),
        }),
      ],
    ),
  );
}
