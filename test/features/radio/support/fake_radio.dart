import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A radio without a network: it answers the audio plugins the way a phone
/// does, so the real playback code runs in tests.
class FakeRadio {
  /// How long a station takes to start.
  Duration connecting = const Duration(milliseconds: 700);

  /// The next stations fail instead of starting.
  bool offline = false;

  final played = <String>[];
  final _events = <String, MockStreamHandlerEventSink>{};

  TestDefaultBinaryMessenger get _messenger =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void install() {
    for (final name in const [
      'com.ryanheise.audio_session',
      'com.ryanheise.android_audio_manager',
      'com.ryanheise.audio_service.handler.methods',
      'tasbeh/radio_network',
    ]) {
      _messenger.setMockMethodCallHandler(MethodChannel(name), (_) async {
        return null;
      });
    }
    // The notification keeps its artwork in a cache folder.
    _messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => Directory.systemTemp.path,
    );
    _messenger.setMockMethodCallHandler(
      const MethodChannel('com.ryanheise.audio_service.client.methods'),
      (_) async => <String, Object?>{},
    );
    _messenger.setMockMethodCallHandler(
      const MethodChannel('com.ryanheise.just_audio.methods'),
      (call) async {
        if (call.method == 'init') {
          _player((call.arguments as Map<Object?, Object?>)['id']! as String);
          return null;
        }
        return <String, Object?>{};
      },
    );
  }

  void _player(String id) {
    _messenger
      ..setMockStreamHandler(
        EventChannel('com.ryanheise.just_audio.events.$id'),
        MockStreamHandler.inline(
          onListen: (_, sink) {
            _events[id] = sink;
          },
          onCancel: (_) {
            _events.remove(id);
          },
        ),
      )
      ..setMockStreamHandler(
        EventChannel('com.ryanheise.just_audio.data.$id'),
        MockStreamHandler.inline(onListen: (_, _) {}),
      )
      ..setMockMethodCallHandler(
        MethodChannel('com.ryanheise.just_audio.methods.$id'),
        (call) => _answer(id, call),
      );
  }

  Future<Map<String, Object?>> _answer(String id, MethodCall call) async {
    if (call.method == 'load') {
      played.add('$call'.split('uri: ').last.split(',').first);
      _say(id, 1);
      await Future<void>.delayed(connecting);
      if (offline) throw PlatformException(code: '0', message: 'offline');
      _say(id, 3);
      return {'duration': null};
    }
    return {};
  }

  /// 0 idle, 1 loading, 2 buffering, 3 ready, 4 completed.
  void _say(String id, int state) => _events[id]?.success({
    'processingState': state,
    'updateTime': DateTime.now().millisecondsSinceEpoch,
    'updatePosition': 0,
    'bufferedPosition': 0,
    'duration': null,
    'icyMetadata': null,
    'currentIndex': 0,
    'androidAudioSessionId': null,
  });

  /// The network drops while a station plays.
  void drop() {
    offline = true;
    for (final id in _events.keys.toList()) {
      _say(id, 4);
    }
  }
}
