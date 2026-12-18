import 'dart:async';

import 'package:flutter/services.dart';

/// Serializes the route-scoped orientation, immersive UI, and screen-awake
/// lifecycle. It does not touch playback or construct any Radio runtime.
final class RadioDisplayModeController {
  static const MethodChannel _channel = MethodChannel('tasbeh/radio_display');

  Future<void> _operations = Future<void>.value();
  int _generation = 0;
  bool _active = false;

  Future<void> enter() => _enqueue(() async {
    final token = ++_generation;
    await SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    if (token != _generation) return;
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (token != _generation) return;
    _active = true;
    await _setNative(immersive: true, keepScreenOn: true);
  });

  Future<void> setForeground(bool foreground) => _enqueue(() async {
    if (!_active) return;
    await _setNative(immersive: foreground, keepScreenOn: foreground);
    if (foreground) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
  });

  Future<void> exit() => _enqueue(() async {
    ++_generation;
    _active = false;
    await _setNative(immersive: false, keepScreenOn: false);
    await SystemChrome.setPreferredOrientations(const []);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  });

  Future<void> _setNative({
    required bool immersive,
    required bool keepScreenOn,
  }) async {
    try {
      await _channel.invokeMethod<void>('setDisplayMode', {
        'immersive': immersive,
        'keepScreenOn': keepScreenOn,
      });
    } on MissingPluginException {
      // Flutter's SystemChrome path remains the functional fallback.
    } on PlatformException {
      // A platform refusal must not prevent route exit or orientation restore.
    }
  }

  Future<void> _enqueue(Future<void> Function() operation) {
    final next = _operations.then((_) => operation());
    _operations = next.catchError((Object _) {});
    return next;
  }
}
