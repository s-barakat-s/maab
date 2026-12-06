import 'dart:async';

import 'package:tasbeh/features/quran/audio/application/quran_repeat_state.dart';

final class TimerQuranResponseDelay implements QuranResponseDelay {
  Timer? _timer;
  Completer<bool>? _completion;
  Duration _remaining = Duration.zero;
  DateTime? _lastTick;
  void Function(Duration remaining)? _onRemaining;

  @override
  Future<bool> wait(
    Duration duration, {
    required void Function(Duration remaining) onRemaining,
  }) {
    cancel();
    _remaining = duration;
    _onRemaining = onRemaining;
    _completion = Completer<bool>();
    onRemaining(duration);
    _start();
    return _completion!.future;
  }

  void _start() {
    if (_remaining <= Duration.zero) {
      _finish(true);
      return;
    }
    _lastTick = DateTime.now();
    _timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      final now = DateTime.now();
      final elapsed = now.difference(_lastTick!);
      _lastTick = now;
      _remaining -= elapsed;
      if (_remaining <= Duration.zero) {
        _remaining = Duration.zero;
        _onRemaining?.call(Duration.zero);
        _finish(true);
      } else {
        _onRemaining?.call(_remaining);
      }
    });
  }

  @override
  void pause() {
    _timer?.cancel();
    _timer = null;
    final lastTick = _lastTick;
    if (lastTick != null) {
      _remaining -= DateTime.now().difference(lastTick);
      if (_remaining < Duration.zero) _remaining = Duration.zero;
      _onRemaining?.call(_remaining);
    }
    _lastTick = null;
  }

  @override
  void resume() {
    if (_timer != null || _completion == null || _completion!.isCompleted) {
      return;
    }
    _start();
  }

  @override
  void cancel() => _finish(false);

  void _finish(bool completed) {
    _timer?.cancel();
    _timer = null;
    _lastTick = null;
    final completion = _completion;
    _completion = null;
    _onRemaining = null;
    if (completion != null && !completion.isCompleted) {
      completion.complete(completed);
    }
  }
}
