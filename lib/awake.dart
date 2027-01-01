import 'dart:async';

import 'package:flutter/services.dart';

const _screen = MethodChannel('party_battle/screen');
final _holders = Set<Object>.identity();

/// Keeps the screen on while at least one [holder] still needs it.
void keepAwake(Object holder, bool needed) {
  final before = _holders.isNotEmpty;
  if (needed) {
    _holders.add(holder);
  } else {
    _holders.remove(holder);
  }
  if (before != _holders.isNotEmpty) unawaited(_apply(!before));
}

Future<void> _apply(bool on) async {
  try {
    await _screen.invokeMethod<void>('keepOn', on);
  } catch (_) {
    // The screen follows the system timeout where the channel is unavailable.
  }
}
