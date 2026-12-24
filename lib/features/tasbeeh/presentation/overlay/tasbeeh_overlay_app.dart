import 'dart:async';
import 'dart:math';
import 'floating_window_layout.dart';

import 'package:flutter/material.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/tasbeeh/application/tasbeeh_overlay_layout_controller.dart';
import 'package:tasbeh/features/tasbeeh/application/tasbeeh_overlay_messenger.dart';
import 'package:tasbeh/features/tasbeeh/application/tasbeeh_recording_service.dart';
import 'package:tasbeh/features/tasbeeh/data/repositories/tasbeeh_repository.dart';
import 'package:tasbeh/features/tasbeeh/domain/models/tasbeeh_settings.dart';
import 'package:tasbeh/features/tasbeeh/domain/models/tasbeeh_state.dart';
import 'package:tasbeh/features/tasbeeh/domain/models/tasbeeh_daily_record.dart';
import 'package:tasbeh/features/floating_misbaha/floating_misbaha.dart';
import 'package:tasbeh/features/tasbeeh/domain/bead_style.dart';
import 'package:tasbeh/features/tasbeeh/domain/models/tasbeeh_phrase.dart';
import 'package:tasbeh/features/tasbeeh/application/tasbeeh_counter_logic.dart';
import 'package:tasbeh/features/tasbeeh/data/repositories/tasbeeh_appearance_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';

class TasbeehOverlayApp extends StatelessWidget {
  const TasbeehOverlayApp({super.key});

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: ThemeData(fontFamily: AppFonts.primary),
      child: const Directionality(
        textDirection: TextDirection.ltr,
        child: Material(
          type: MaterialType.transparency,
          color: Colors.transparent,
          child: _TasbeehOverlayStateHost(),
        ),
      ),
    );
  }
}

class _TasbeehOverlayStateHost extends StatefulWidget {
  const _TasbeehOverlayStateHost();

  @override
  State<_TasbeehOverlayStateHost> createState() =>
      _TasbeehOverlayStateHostState();
}

class _TasbeehOverlayStateHostState extends State<_TasbeehOverlayStateHost> {
  final _storage = TasbeehRepository();
  late final _recording = TasbeehRecordingService(repository: _storage);
  final _appearance = TasbeehAppearanceRepository();
  TasbeehState _state = TasbeehState.initial();
  TasbeehSettings _settings = TasbeehSettings.initial();
  List<TasbeehPhrase> _phrases = TasbeehPhrase.defaultPhrases;
  StreamSubscription<TasbeehStateMessage>? _mainAppStateSubscription;
  StreamSubscription<TasbeehSettingsMessage>? _mainAppSettingsSubscription;
  Future<void> _recordingQueue = Future.value();
  int _revision = 0, _localOpSeq = 0;
  late final _operationPrefix =
      'overlay-${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 32)}';
  FloatingWindow _window = FloatingWindow.rest;
  double? _beadY;
  bool _ready = false, _dark = false;
  Size _screen = Size.zero;
  double _pixelRatio = 1;
  double get _scale =>
      FloatingWindowLayout.fitScale(_settings.sizeScale, _screen);

  int? _resetCount;
  String? _resetPhrase;

  @override
  void initState() {
    super.initState();
    _load();
    _mainAppStateSubscription = TasbeehOverlayMessenger.stateMessages.listen(
      _incomingState,
    );
    _mainAppSettingsSubscription = TasbeehOverlayMessenger.settingsMessages
        .listen(_incomingSettings);
  }

  @override
  void dispose() {
    _mainAppStateSubscription?.cancel();
    _mainAppSettingsSubscription?.cancel();
    unawaited(TasbeehOverlayLayoutController.disableGestureExclusion());
    super.dispose();
  }

  Future<void> _load() async {
    final metrics = await TasbeehOverlayLayoutController.screenGeometry();
    final state = await _storage.load();
    final settings = await _storage.loadSettings();
    final revision = await _storage.loadRevision();
    final phrases = await _storage.loadPhrases();
    await _appearance.initialize();
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _screen = metrics.size;
      _pixelRatio = metrics.pixelRatio;
      _state = state;
      _settings = settings;
      _revision = revision;
      _phrases = phrases;
      _dark = prefs.getBool('app_dark_theme') ?? false;
      _window = FloatingWindow.rest * _scale;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _onWindow(_window);
      if (mounted) setState(() => _ready = true);
    });
  }

  Future<void> _refreshAppearance() async {
    await _appearance.reload();
    final preferences = await SharedPreferences.getInstance();
    final dark = preferences.getBool('app_dark_theme') ?? false;
    if (mounted) setState(() => _dark = dark);
  }

  Future<void> _incomingState(TasbeehStateMessage message) async {
    if (message.source != TasbeehOverlayMessenger.sourceApp ||
        message.revision <= _revision) {
      return;
    }
    _revision = message.revision;
    await _refreshAppearance();
    // Optimistic taps remain visible until their queued confirmations settle.
    if (!mounted) return;
    setState(() => _state = message.state);
  }

  Future<void> _incomingSettings(TasbeehSettingsMessage message) async {
    if (message.source != TasbeehOverlayMessenger.sourceApp) return;
    await _storage.saveSettings(message.settings);
    await _refreshAppearance();
    final oldScale = _scale;
    if (!mounted) return;
    setState(() => _settings = message.settings);
    await _onWindow(
      FloatingWindow(
            _window.width / oldScale,
            _window.height / oldScale,
            _window.anchor / oldScale,
          ) *
          _scale,
    );
  }

  Future<void> _increment() async {
    final nextState = _recording.nextState(_state);
    _localOpSeq += 1;
    final operationSequence = _localOpSeq;
    final opId = '$_operationPrefix-$operationSequence';
    setState(() => _state = nextState);

    // The display is optimistic. Durable acceptance is serialized below and
    // uses the same opId for transport and any local fallback.
    _recordingQueue = _recordingQueue
        .then((_) async {
          try {
            final reply = await TasbeehOverlayMessenger.sendIncrementOperation(
              opId,
            );
            if (reply != null && reply.accepted && reply.state != null) {
              _adoptAcceptedState(
                reply.state!,
                reply.revision,
                sequence: operationSequence,
              );
              return;
            }
          } catch (error) {
            debugPrint(
              'Overlay: main authority unavailable (opId=$opId): $error',
            );
          }

          // The main engine is absent/unreachable. Commit the same idempotent
          // operation locally so a lost reply cannot create a different mutation.
          final result = await _recording.recordIncrementOperation(
            operationId: opId,
            source: TasbeehActivitySource.overlay,
          );
          _adoptAcceptedState(
            result.state,
            result.revision,
            sequence: operationSequence,
          );
        })
        .catchError((Object error) {
          debugPrint('Overlay: queued increment failed (opId=$opId): $error');
        });
  }

  void _adoptAcceptedState(
    TasbeehState state,
    int revision, {
    required int sequence,
  }) {
    if (revision < _revision) return;
    _revision = revision;
    if (!mounted || sequence != _localOpSeq) return;
    setState(() => _state = state);
    unawaited(_refreshAppearance());
  }

  Future<void> _sessionAction(
    String action, {
    TasbeehPhrase? phrase,
    int? restoreCount,
  }) async {
    final phraseId = phrase?.id ?? _state.selectedDhikrId;
    final opId = '$_operationPrefix-${++_localOpSeq}';
    final sequence = _localOpSeq;
    if (action == 'reset') {
      _resetCount = _state.currentCount;
      _resetPhrase = phraseId;
      setState(() => _state = TasbeehCounterLogic.resetSession(_state));
    } else if (action == 'restore' &&
        _resetPhrase == phraseId &&
        _resetCount != null) {
      restoreCount = _resetCount;
      setState(
        () => _state = _state.copyWith(
          currentCount: restoreCount,
          sessionCounts: {..._state.sessionCounts, phraseId: restoreCount!},
        ),
      );
    } else if (action == 'phrase' && phrase != null) {
      setState(
        () => _state = TasbeehCounterLogic.selectDhikr(
          _state,
          id: phrase.id,
          text: phrase.text,
        ),
      );
      _resetCount = null;
      _resetPhrase = null;
    }
    final restored = restoreCount;
    _recordingQueue = _recordingQueue
        .then((_) async {
          TasbeehOperationReply? reply;
          try {
            reply = await TasbeehOverlayMessenger.sendIncrementOperation(
              opId,
              action: action,
              phraseId: phraseId,
              phraseText: phrase?.text,
              restoreCount: restored,
            );
          } catch (error) {
            debugPrint('Overlay session bridge unavailable: $error');
          }
          if (reply != null && reply.accepted && reply.state != null) {
            _adoptAcceptedState(
              reply.state!,
              reply.revision,
              sequence: sequence,
            );
            return;
          }
          final result = await _recording.recordOverlaySessionOperation(
            operationId: opId,
            action: action,
            phraseId: phraseId,
            phraseText: phrase?.text,
            restoreCount: restored,
          );
          _adoptAcceptedState(
            result.state,
            result.revision,
            sequence: sequence,
          );
        })
        .catchError((Object error) {
          debugPrint('Overlay session action failed: $error');
        });
  }

  Future<Offset> _position() async {
    final p = await FlutterOverlayWindow.getOverlayPosition();
    return Offset(p.x, p.y);
  }

  Future<double> _onWindow(FloatingWindow window) async {
    await _refreshAppearance();
    if (!mounted) return 0;
    final ratio = _pixelRatio;
    final screen = _screen;
    final position = await _position();
    _beadY ??= position.dy + _window.anchor;
    final layout = FloatingWindowLayout(
      window: window,
      screen: screen,
      pixelRatio: ratio,
      beadY: _beadY!,
      left: _settings.floatingSide == TasbeehSettings.sideLeft,
      opened: (window.height / _scale - FloatingWindow.open.height).abs() < .01,
    );
    final success = await TasbeehOverlayLayoutController.updateLayout(
      width: layout.width,
      height: layout.height,
      x: layout.x,
      y: layout.y,
      enableDrag: true,
      alignment: 'topLeft',
    );
    if (!success) throw StateError('Native floating window resize failed');
    if (!mounted) return 0;
    setState(() => _window = window);
    return layout.shift;
  }

  Future<void> _dragEnd() async {
    await Future<void>.delayed(const Duration(milliseconds: 550));
    if (!mounted) return;
    final position = await _position();
    if (!mounted) return;
    final width = _screen.width;
    final side = position.dx + _window.width / 2 < width / 2
        ? TasbeehSettings.sideLeft
        : TasbeehSettings.sideRight;
    _beadY = position.dy + _window.anchor;
    final settings = _settings.copyWith(floatingSide: side);
    await _storage.saveSettings(settings);
    if (!mounted) return;
    setState(() => _settings = settings);
    await _onWindow(_window);
    await TasbeehOverlayMessenger.sendSettingsUpdate(
      settings,
      source: TasbeehOverlayMessenger.sourceOverlay,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const SizedBox.expand();
    final goal =
        _appearance.goalFor(_state.selectedDhikrId) ??
        (_state.continuousSession ? 0 : _state.targetCount ?? 0);
    final count = goal > 0 && _state.currentCount > 0
        ? ((_state.currentCount - 1) % goal) + 1
        : _state.currentCount;
    final index = _phrases.indexWhere((p) => p.id == _state.selectedDhikrId);
    final saved = _appearance.style;
    return SizedBox.expand(
      child: FloatingMisbaha(
        count: count,
        target: goal,
        phrases: [for (final phrase in _phrases) phrase.text],
        phrase: index < 0 ? 0 : index,
        dark: _dark,
        style: saved == TasbeehBeadStyle.lapis
            ? BeadStyle.sapphire
            : BeadStyle.values.byName(saved.name),
        side: _settings.floatingSide == TasbeehSettings.sideLeft
            ? FloatingSide.left
            : FloatingSide.right,
        scale: _scale,
        handleOpacity: _settings.collapsedHandleOpacity,
        restAfter: _settings.autoCollapseEnabled
            ? Duration(seconds: _settings.autoCollapseSeconds)
            : Duration.zero,
        vibration: _settings.hapticFeedbackEnabled,
        windowPosition: _position,
        onWindow: _onWindow,
        onDragEnd: () => unawaited(_dragEnd()),
        onCount: (_) => unawaited(_increment()),
        onReset: (_) => unawaited(_sessionAction('reset')),
        onUndo: (_) => unawaited(_sessionAction('restore')),
        onPhrase: (i) =>
            unawaited(_sessionAction('phrase', phrase: _phrases[i])),
        onOpenApp: () => const MethodChannel(
          'x-slayer/overlay_channel',
        ).invokeMethod<void>('openMainApp'),
        onClose: () => FlutterOverlayWindow.closeOverlay(),
      ),
    );
  }
}
