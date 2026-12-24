import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tasbeh/features/tasbeeh/application/tasbeeh_controller.dart';
import 'package:tasbeh/features/tasbeeh/presentation/screens/tasbeeh_focus_screen.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/tasbeeh/domain/models/tasbeeh_state.dart';
import 'package:tasbeh/features/tasbeeh/domain/models/tasbeeh_phrase.dart';
import 'package:tasbeh/features/tasbeeh/domain/models/tasbeeh_task_context.dart';
import 'package:tasbeh/features/tasbeeh/data/repositories/tasbeeh_appearance_repository.dart';
import '../../domain/bead_style.dart';
import '../../domain/misbaha_geometry.dart';
import '../widgets/misbaha_motion.dart';
import '../painters/misbaha_assets.dart';
import '../painters/misbaha_painter.dart';
import '../widgets/bead_style_sheet.dart';
import '../widgets/dhikr_wheel.dart';
import '../widgets/tasbeeh_icons.dart';
import '../widgets/tasbeeh_theme.dart';

part '../widgets/tasbeeh_counter_hero.dart';

class TasbeehHomeScreen extends StatefulWidget {
  const TasbeehHomeScreen({
    required this.state,
    required this.onIncrement,
    required this.onResetSession,
    this.onDecrement,
    required this.onOpenSettings,
    required this.phrases,
    required this.onSelectDhikr,
    required this.onAddCustomPhrase,
    required this.onOpenStatistics,
    required this.onOpenManualLog,
    required this.focusController,
    required this.hapticEnabled,
    required this.onHapticChanged,
    this.taskContext,
    this.taskProgress,
    this.onBack,
    super.key,
  });

  final TasbeehState state;
  final VoidCallback onIncrement;
  final VoidCallback onResetSession;
  final VoidCallback? onDecrement;
  final VoidCallback onOpenSettings;
  final List<TasbeehPhrase> phrases;
  final ValueChanged<TasbeehPhrase> onSelectDhikr;
  final Future<void> Function(String text) onAddCustomPhrase;
  final VoidCallback onOpenStatistics;
  final VoidCallback onOpenManualLog;
  final TasbeehController focusController;
  final bool hapticEnabled;
  final ValueChanged<bool> onHapticChanged;
  final TasbeehTaskContext? taskContext;
  final int? taskProgress;
  final VoidCallback? onBack;

  @override
  State<TasbeehHomeScreen> createState() => _TasbeehHomeScreenState();
}

typedef _MotionInput = ({
  String id,
  int count,
  int beads,
  int? goal,
  bool done,
});

class _TasbeehHomeScreenState extends State<TasbeehHomeScreen>
    with TickerProviderStateMixin {
  MisbahaAssets? _assets;
  late final MisbahaMotion _motion;
  int _draftTarget = 33;
  BeadStyle get _style => _appearance.style == TasbeehBeadStyle.lapis
      ? BeadStyle.sapphire
      : BeadStyle.values.byName(_appearance.style.name);
  double get _position => _completed
      ? _appearance.beadCount.toDouble()
      : MisbahaMotion.position(_liveState.currentCount, _appearance.beadCount);
  // Immutable input snapshot for distinguishing taps, overlay updates,
  // preference changes and duplicate notifications after persistence.
  _MotionInput get _input => (
    id: _liveState.selectedDhikrId,
    count: _liveState.currentCount,
    beads: _appearance.beadCount,
    goal: _goal,
    done: _completed,
  );
  late _MotionInput _previous;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion.reduceMotion = MediaQuery.disableAnimationsOf(context);
  }

  void _syncMotion() {
    final old = _previous;
    final next = _input;
    _previous = next;
    _motion.vibration = _liveHaptic;
    _motion.rippleEnabled = widget.focusController.settings.tapAnimationEnabled;
    if (!_motion.customizing && _motion.style != _style) {
      _motion.previewStyle(_style);
    }
    if (old == next) return;
    if (old.id != next.id ||
        old.beads != next.beads ||
        old.goal != next.goal ||
        old.done) {
      _motion.settle(_position, next.done);
    } else if (next.done || next.count > old.count) {
      _motion.normalize(next.beads);
      if (next.done) {
        _motion.complete(next.beads, next.count);
      } else if (_position == 0) {
        _motion.passTerminal(next.beads);
      } else {
        _motion.advance(_position, last: false);
      }
    } else {
      _motion.normalize(next.beads);
      if (old.count % next.beads == 0 && next.count == old.count - 1) {
        _motion.undoTerminal(next.beads);
      } else {
        _motion.rewind(_position);
      }
    }
  }

  final _appearance = TasbeehAppearanceRepository.instance;
  late final AnimationController _chrome = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 480),
    reverseDuration: const Duration(milliseconds: 320),
  );
  bool _focusActive = false;
  bool _actionPending = false;
  bool _repeatTaskCycle = false;
  TasbeehState get _liveState => widget.focusController.state;
  List<TasbeehPhrase> get _livePhrases => widget.focusController.phrases;
  bool get _liveHaptic => widget.focusController.settings.hapticFeedbackEnabled;
  bool get _isLinkedPhrase =>
      widget.taskContext?.phraseId == _liveState.selectedDhikrId;
  int? get _goal =>
      (_isLinkedPhrase ? widget.taskContext?.targetCount : null) ??
      _appearance.goalFor(_liveState.selectedDhikrId);
  int get _goalProgress => !_isLinkedPhrase || _repeatTaskCycle
      ? _liveState.currentCount
      : widget.taskProgress ?? widget.taskContext!.initialProgress;
  bool get _completed => _goal != null && _goalProgress >= _goal!;

  @override
  void initState() {
    super.initState();
    _previous = _input;
    _motion = MisbahaMotion(this, _style, _position, _completed);
    _syncMotion();
    _assets = MisbahaAssets.loaded;
    if (_assets == null) {
      MisbahaAssets.load().then((assets) {
        if (mounted) setState(() => _assets = assets);
      });
    }
    widget.focusController.addListener(_onTasbeehChanged);
    _appearance.addListener(_onTasbeehChanged);
    unawaited(_appearance.initialize());
    unawaited(widget.focusController.enableContinuousCounting());
  }

  void _onTasbeehChanged() {
    if (!mounted) return;
    setState(() {});
    _syncMotion();
    if (_completed && _focusActive) unawaited(_exitFocusMode());
  }

  @override
  void didUpdateWidget(covariant TasbeehHomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusController != widget.focusController) {
      oldWidget.focusController.removeListener(_onTasbeehChanged);
      widget.focusController.addListener(_onTasbeehChanged);
      unawaited(widget.focusController.enableContinuousCounting());
    }
    _syncMotion();
    if (_completed && _focusActive) unawaited(_exitFocusMode());
  }

  @override
  void dispose() {
    widget.focusController.removeListener(_onTasbeehChanged);
    _appearance.removeListener(_onTasbeehChanged);
    _motion.dispose();
    _chrome.dispose();
    super.dispose();
  }

  void _count() {
    if (!_motion.canCount) return;
    if (_focusActive || _completed || _actionPending) return;
    if (_liveHaptic) {
      unawaited(
        _goal == _goalProgress + 1
            ? HapticFeedback.heavyImpact()
            : HapticFeedback.lightImpact(),
      );
    }
    widget.onIncrement();
  }

  Future<void> _openFocusMode() async {
    if (_focusActive || _completed) return;
    setState(() => _focusActive = true);
    if (MediaQuery.disableAnimationsOf(context)) {
      _chrome.value = 1;
    } else {
      await _chrome.forward();
    }
  }

  Future<void> _exitFocusMode() async {
    if (!mounted || !_focusActive) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _chrome.value = 0;
    } else {
      await _chrome.reverse();
    }
    if (mounted) setState(() => _focusActive = false);
  }

  void _selectRelative(int offset) {
    if (_actionPending || _livePhrases.isEmpty) return;
    final index = _livePhrases.indexWhere(
      (p) => p.id == _liveState.selectedDhikrId,
    );
    widget.onSelectDhikr(_livePhrases[(index + offset) % _livePhrases.length]);
  }

  Future<void> _again() async {
    if (_actionPending) return;
    setState(() => _actionPending = true);
    try {
      // Resets only the visible phrase session. Recorded activity is retained.
      _repeatTaskCycle = true;
      await widget.focusController.resetSession();
    } finally {
      if (mounted) setState(() => _actionPending = false);
    }
  }

  Future<void> _chooseGoal() async {
    var goalText = _goal?.toString() ?? '';
    final result = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('هدف التسبيح'),
        content: TextFormField(
          initialValue: goalText,
          onChanged: (value) => goalText = value,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(
            labelText: 'عدد التكرارات',
            helperText: 'الهدف مستقل عن عدد الحبات',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, 0),
            child: const Text('بدون هدف'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              final value = int.tryParse(goalText);
              if (value != null && value > 0) Navigator.pop(context, value);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    // The route may still be finishing its reverse animation.
    if (result != null) {
      await _appearance.setGoal(
        _liveState.selectedDhikrId,
        result == 0 ? null : result,
      );
    }
  }

  Future<void> _more() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: const Icon(Icons.today_outlined),
              title: Text(
                'تسبيحات اليوم ${ArabicNumerals.integer(_liveState.dailyTotal)}',
              ),
            ),
            if (widget.onDecrement != null)
              ListTile(
                leading: const Icon(Icons.undo),
                title: const Text('تراجع'),
                onTap: () {
                  Navigator.pop(sheet);
                  widget.onDecrement!();
                },
              ),
            ListTile(
              leading: const Icon(Icons.spa_outlined),
              title: const Text('وضع التركيز'),
              onTap: () {
                Navigator.pop(sheet);
                _openFocusMode();
              },
            ),
            ListTile(
              leading: const Icon(Icons.list_rounded),
              title: const Text('اختيار الذكر'),
              onTap: () {
                Navigator.pop(sheet);
                _showDhikrSelector(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('تسجيل من سبحة خارجية'),
              onTap: () {
                Navigator.pop(sheet);
                widget.onOpenManualLog();
              },
            ),
            ListTile(
              leading: const Icon(Icons.picture_in_picture_alt),
              title: const Text('السبحة العائمة'),
              onTap: () {
                Navigator.pop(sheet);
                widget.onOpenSettings();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _collapsing(String name, Widget child) => AnimatedBuilder(
    animation: _chrome,
    child: child,
    builder: (context, child) => ClipRect(
      child: Align(
        key: ValueKey(name),
        heightFactor: 1 - _chrome.value,
        child: IgnorePointer(
          ignoring: _focusActive,
          child: Opacity(opacity: 1 - _chrome.value, child: child),
        ),
      ),
    ),
  );

  void _back() {
    if (_motion.customizing) {
      _motion.closeStyles(save: false);
    } else if (widget.onBack != null) {
      widget.onBack!();
    } else {
      Navigator.maybePop(context);
    }
  }

  void _openStyles() {
    _draftTarget = _appearance.beadCount;
    _motion.openStyles();
  }

  void _saveStyle() {
    final style = _motion.style;
    _motion.closeStyles(save: true);
    unawaited(
      _appearance.setAppearance(
        style == BeadStyle.sapphire
            ? TasbeehBeadStyle.lapis
            : TasbeehBeadStyle.values.byName(style.name),
        _draftTarget,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => TasbeehFocusBehavior(
    controller: widget.focusController,
    active: _focusActive && !_completed,
    onExit: _exitFocusMode,
    child: Scaffold(
      body: SafeArea(
        top: false,
        bottom: false,
        // Tight constraints let FittedBox scale up beyond the 390-point design.
        child: SizedBox.expand(child: _page(context)),
      ),
    ),
  );

  Widget _page(BuildContext context) {
    final controller = _motion;
    final theme = TasbeehTheme.of(
      dark: Theme.of(context).brightness == Brightness.dark,
    );
    final safe = MediaQuery.paddingOf(context);
    return ListenableBuilder(
      listenable: controller,
      // System back closes the bead sheet first, then leaves the page as usual.
      builder: (context, child) => PopScope(
        canPop: !controller.customizing,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _motion.closeStyles(save: false);
        },
        child: child!,
      ),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTextStyle(
          style: theme.sans(15),
          child: LayoutBuilder(
            builder: (context, box) {
              // Design space: at least 390 x 800, scaled uniformly to the device.
              final k = math.min(box.maxWidth / 390, box.maxHeight / 800);
              final stage = Size(box.maxWidth / k, box.maxHeight / k);
              return MediaQuery.withNoTextScaling(
                child: FittedBox(
                  fit: BoxFit.fill,
                  child: SizedBox.fromSize(
                    size: stage,
                    child: AnimatedBuilder(
                      animation: Listenable.merge([controller, _chrome]),
                      builder: (context, _) =>
                          _stage(theme, stage, safe.top / k, safe.bottom / k),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _stage(
    TasbeehTheme theme,
    Size size,
    double safeTop,
    double safeBottom,
  ) {
    final c = _motion;
    final phrases = _livePhrases;
    final index = phrases.indexWhere((p) => p.id == _liveState.selectedDhikrId);
    final beads = _appearance.beadCount;
    final t = c.revealTime;
    final done = t != null;
    final zoom = t == null ? 0.0 : RevealTimeline.zoom(t);
    final sheet = c.sheet;
    final show = c.stageOpacity;

    // Extra height on tall phones is shared above and below the middle.
    final shift = (size.height - 844) / 2;
    final dx = (size.width - 390) / 2;
    final sheetHeight = BeadStyleSheet.height + math.max(0, safeBottom - 34);

    final counting =
        (t == null ? 1.0 : RevealTimeline.uiOpacity(t)) * (1 - sheet) * show;
    final number =
        (t == null ? 1.0 : RevealTimeline.numberOpacity(t)) *
        (1 - sheet) *
        show;
    final message = t == null ? 0.0 : RevealTimeline.message(t) * show;
    final buttons = t == null ? 0.0 : RevealTimeline.buttons(t) * show;

    // The arc rises above the sheet while choosing beads.
    final arcY = Misbaha.lerp(
      Misbaha.arcCenterY + shift,
      size.height - sheetHeight + 88,
      sheet,
    );
    final fullY = Misbaha.fullCenterY + shift;

    final frame = c.solve(
      count: beads,

      zoom: zoom,
      hang: c.hang,
      reveal: t == null ? 0 : RevealTimeline.lowerHalf(t),
      arcCenterY: arcY,
      fullCenterY: fullY,
    );

    final assets = _assets;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      key: const ValueKey('tasbeeh-counter-tap-area'),
      onTapUp: (d) {
        c.rippleAt = d.localPosition;
        _count();
      },
      onHorizontalDragCancel: c.cancelDrag,
      onHorizontalDragStart: (_) => c.dragStart(),
      onHorizontalDragUpdate: (d) => c.dragUpdate(d.delta.dx),
      onHorizontalDragEnd: (d) =>
          c.dragEnd(_count, fling: (d.primaryVelocity ?? 0) < -250),
      child: Semantics(
        label: '${_liveState.selectedDhikrText}، ${_liveState.currentCount}',
        child: Stack(
          key: const ValueKey('tasbeeh-strand'),
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _BackgroundPainter(
                  theme: theme,
                  from: c.previousStyle,
                  to: c.style,
                  blend: c.styleBlend,
                  center: Misbaha.lerp(
                    Misbaha.lerp(560 + shift, fullY - 8, zoom),
                    arcY - 122,
                    sheet,
                  ),
                ),
              ),
            ),
            if (assets != null)
              Positioned.fill(
                child: Opacity(
                  opacity: show,
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: MisbahaPainter(
                        frame: frame,
                        assets: assets,
                        dark: theme.dark,
                        style: c.style,
                        previousStyle: c.previousStyle,
                        styleBlend: c.styleBlend,
                        sweep: t == null ? null : RevealTimeline.sweep(t),
                        sweepStrength: t == null
                            ? 0
                            : RevealTimeline.sweepStrength(t),
                        dx: dx,
                      ),
                    ),
                  ),
                ),
              ),
            if (c.ripple case final double p?)
              Positioned(
                left:
                    (c.rippleAt ?? Offset(size.width / 2, 612 + shift)).dx - 35,
                top:
                    (c.rippleAt ?? Offset(size.width / 2, 612 + shift)).dy - 35,
                child: IgnorePointer(
                  child: Transform.scale(
                    scale: .5 + 1.1 * p,
                    child: Container(
                      width: 70,
                      height: 70,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: theme.text.withAlpha(
                          (.16 * (1 - p) * 255).round(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

            // --- counting -----------------------------------------------------
            _Fade(
              opacity: counting,
              top:
                  112 +
                  shift * .6 -
                  18 * (t == null ? 0 : 1 - RevealTimeline.uiOpacity(t)),
              child: DhikrWheel(
                items: [for (final phrase in phrases) phrase.text],
                index: index < 0 ? 0 : index,
                onChanged: (i) {
                  if (i != index && !_completed) {
                    widget.onSelectDhikr(phrases[i]);
                  }
                },
                theme: theme,
              ),
            ),
            _Fade(
              opacity: number,
              top: 478 + shift,

              child: Column(
                children: [
                  Transform.translate(
                    offset: const Offset(
                      0,
                      10,
                    ), // Keep the counter aligned within its line box.
                    child: Transform.scale(
                      scale: c.numberScale,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${_liveState.currentCount}',
                          key: const ValueKey('tasbeeh-focus-count'),
                          style: theme.number(
                            124 + 28 * _chrome.value,
                            spacing: -5,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  GestureDetector(
                    key: const ValueKey('tasbeeh-goal'),
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.taskContext == null && !done
                        ? _chooseGoal
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      child: Text(
                        _goal == null
                            ? 'بدون هدف · تحديد هدف'
                            : _isLinkedPhrase
                            ? 'هدف الورد $_goalProgress / $_goal'
                            : 'من $_goal',
                        style: theme.sans(15.5, color: theme.textSoft),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            _Fade(
              opacity: counting * (1 - _chrome.value),
              top: 668 + shift,
              passThrough: true,
              child: Text(
                'انقر في أي مكان، أو اسحب الحبة',
                textAlign: TextAlign.center,
                style: theme.sans(13.5, color: theme.textFaint),
              ),
            ),
            _Fade(
              opacity: counting * (1 - _chrome.value),
              bottom:
                  math.max(42, safeBottom + 8) -
                  18 * (t == null ? 0 : 1 - RevealTimeline.uiOpacity(t)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _RoundButton(
                      theme,
                      TasbeehGlyph.reset,
                      'ابدأ من الأول',
                      widget.onResetSession,
                      size: 54,
                    ),
                    _StyleButton(theme, c.style, _openStyles),
                    _RoundButton(
                      theme,
                      TasbeehGlyph.vibration,
                      'الاهتزاز',
                      () => widget.onHapticChanged(!_liveHaptic),
                      size: 54,
                      active: _liveHaptic,
                    ),
                  ],
                ),
              ),
            ),

            // --- completion ------------------------------------------------------
            if (done)
              _Fade(
                opacity: message,
                top: fullY - 74 + 14 * (1 - message),
                passThrough: true,
                child: Column(
                  children: [
                    Text('تقبّل الله منك', style: theme.serif(34)),
                    const SizedBox(height: 6),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '$_goal',
                            style: theme.number(15.5, color: theme.textSoft),
                          ),
                          const TextSpan(text: ' مرة'),
                        ],
                      ),
                      style: theme.sans(
                        15.5,
                        color: theme.textSoft,
                        height: 1.7,
                      ),
                    ),
                    Text(
                      _liveState.selectedDhikrText,
                      style: theme.devotional(
                        _liveState.selectedDhikrText,
                        15.5,
                        color: theme.textSoft,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            if (done)
              _Fade(
                opacity: buttons,
                bottom: math.max(42, safeBottom + 8) - 20 * (1 - buttons),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    children: [
                      TasbeehButton(
                        key: const ValueKey('tasbeeh-completion-next'),
                        theme: theme,
                        label: 'الذكر التالي',
                        onTap: () =>
                            c.startAgain(whenHidden: () => _selectRelative(1)),
                      ),
                      const SizedBox(height: 4),
                      Semantics(
                        button: true,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          key: const ValueKey('tasbeeh-completion-again'),
                          onTap: () => c.startAgain(whenHidden: _again),
                          child: SizedBox(
                            height: 46,
                            child: Center(
                              child: Text(
                                'مرة أخرى',
                                style: theme.sans(
                                  15,
                                  bold: true,
                                  color: theme.textSoft,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // --- top bar -----------------------------------------------------------
            Positioned(
              top: math.max(52, safeTop + 6),
              left: 18,
              right: 18,
              child: _collapsing(
                'tasbeeh-top-chrome',
                SizedBox(
                  height: 44,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Opacity(
                        opacity: sheet,
                        child: Text('شكل السبحة', style: theme.serif(20)),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _RoundButton(
                            theme,
                            TasbeehGlyph.back,
                            'رجوع',
                            _back,
                            stroke: 2,
                            icon: 19,
                          ),
                          const Spacer(),
                          if (sheet == 0 && !done)
                            IconButton(
                              tooltip: 'وضع التركيز',
                              color: theme.text,
                              onPressed: _openFocusMode,
                              icon: const Icon(Icons.spa_outlined, size: 20),
                            ),
                          if (sheet == 0)
                            IconButton(
                              tooltip: 'المزيد',
                              color: theme.text,
                              onPressed: _more,
                              icon: const Icon(Icons.more_horiz),
                            ),
                          Opacity(
                            opacity: 1 - sheet,
                            child: IgnorePointer(
                              ignoring: sheet > .5,
                              child: _RoundButton(
                                theme,
                                TasbeehGlyph.chart,
                                'الإحصائيات',
                                widget.onOpenStatistics,
                                icon: 19,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // --- sheet ---------------------------------------------------------------
            if (sheet > 0 && !done)
              Positioned(
                left: 0,
                right: 0,
                bottom: -(sheetHeight + 40) * (1 - sheet),
                height: sheetHeight,
                child: GestureDetector(
                  onTap: () {}, // taps on the sheet never count
                  child: BeadStyleSheet(
                    theme: theme,
                    style: c.style,
                    target: _draftTarget,
                    onStyle: c.previewStyle,
                    onTarget: (n) => setState(() => _draftTarget = n),
                    onSave: _saveStyle,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _showDhikrSelector(BuildContext context) async {
    final selected = await showModalBottomSheet<TasbeehPhrase>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final colors = sheetContext.appColors;
        return Container(
          decoration: BoxDecoration(
            color: colors.surfaceElevated,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: EdgeInsets.fromLTRB(
            20,
            18,
            20,
            MediaQuery.viewInsetsOf(sheetContext).bottom + 24,
          ),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.border.withValues(alpha: .6),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'اختر الذكر للتسبيح',
                  style: Theme.of(sheetContext).textTheme.titleLarge?.copyWith(
                    fontFamily: AppFonts.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final phrase in _livePhrases)
                        Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          decoration: BoxDecoration(
                            color: phrase.id == _liveState.selectedDhikrId
                                ? colors.primaryContainer.withValues(alpha: .5)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: ListTile(
                            minTileHeight: 48,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            title: Text(
                              phrase.text,
                              style: TextStyle(
                                fontFamily: AppFonts.primary,
                                fontSize: 17,
                                fontWeight:
                                    phrase.id == _liveState.selectedDhikrId
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: phrase.id == _liveState.selectedDhikrId
                                    ? colors.primary
                                    : colors.textPrimary,
                              ),
                            ),
                            trailing: phrase.id == _liveState.selectedDhikrId
                                ? Icon(
                                    Icons.check_circle_rounded,
                                    color: colors.primary,
                                  )
                                : null,
                            onTap: () => Navigator.pop(sheetContext, phrase),
                          ),
                        ),
                      const SizedBox(height: 4),
                      ListTile(
                        minTileHeight: 48,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        leading: Icon(
                          Icons.add_circle_outline_rounded,
                          color: colors.primary,
                        ),
                        title: Text(
                          'إضافة ذكر مخصص',
                          style: TextStyle(
                            color: colors.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        onTap: () async {
                          Navigator.pop(sheetContext);
                          await _showCustomPhraseDialog(context);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (selected != null) widget.onSelectDhikr(selected);
  }

  Future<void> _showCustomPhraseDialog(BuildContext context) async {
    final controller = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('إضافة ذكر مخصص'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textDirection: TextDirection.rtl,
          decoration: const InputDecoration(
            labelText: 'نص الذكر',
            hintText: 'مثال: أستغفر الله وأتوب إليه',
          ),
          onSubmitted: (value) => Navigator.pop(dialogContext, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (text != null && text.isNotEmpty) await widget.onAddCustomPhrase(text);
  }
}
