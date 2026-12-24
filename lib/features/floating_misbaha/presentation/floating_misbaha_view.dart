import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../tasbeeh/domain/bead_style.dart';
import '../../tasbeeh/domain/misbaha_geometry.dart';
import '../../tasbeeh/presentation/painters/misbaha_assets.dart';
import '../../tasbeeh/presentation/widgets/tasbeeh_theme.dart';
import '../domain/floating_motion.dart';
import 'floating_misbaha_controller.dart';
import 'floating_misbaha_painter.dart';

/// The floating misbaha: the whole content of the system overlay window.
///
/// It fills the window it is given, draws nothing outside itself, and asks for
/// another window size through [onWindow] whenever its mode changes.
class FloatingMisbaha extends StatefulWidget {
  const FloatingMisbaha({
    super.key,
    required this.count,
    required this.target,
    required this.phrases,
    this.phrase = 0,
    required this.dark,
    this.style = BeadStyle.emerald,
    this.side = FloatingSide.right,
    this.scale = 1,
    this.handleOpacity = .6,
    this.restAfter = const Duration(seconds: 5),
    this.vibration = true,
    required this.onCount,
    required this.onReset,
    required this.onUndo,
    required this.onPhrase,
    required this.onOpenApp,
    required this.onClose,
    required this.onWindow,
    this.windowPosition,
    this.onController,
    this.manual = false,
    this.onDragEnd,
  });

  final int count, target, phrase;
  final List<String> phrases;
  final bool dark;
  final BeadStyle style;

  /// The screen edge the window is docked to.
  final FloatingSide side;

  /// "حجم السبحة العائمة".
  final double scale;

  /// "شفافية المقبض", while resting.
  final double handleOpacity;

  /// Zero = never goes back to the edge by itself.
  final Duration restAfter;
  final bool vibration;

  final ValueChanged<int> onCount, onReset, onUndo, onPhrase;
  final VoidCallback onOpenApp, onClose;

  /// Resize the system window, keeping [FloatingWindow.anchor] where it is on
  /// the screen. Return how far down (+) or up (-) it had to be pushed.
  final Future<double> Function(FloatingWindow window) onWindow;

  /// Where the system window is now. Needed when the system drags the window
  /// itself: the finger then never moves inside it, and a drag would count.
  final Future<Offset> Function()? windowPosition;

  final ValueChanged<FloatingMisbahaController>? onController;
  final bool manual;
  final VoidCallback? onDragEnd;

  @override
  State<FloatingMisbaha> createState() => _FloatingMisbahaState();
}

enum _Hit { none, body, phrase, reset, openApp, collapse, close }

class _FloatingMisbahaState extends State<FloatingMisbaha>
    with SingleTickerProviderStateMixin {
  static const _buttons = [_Hit.reset, _Hit.openApp, _Hit.collapse, _Hit.close];
  static const _slop = 10.0, _longPress = Duration(milliseconds: 380);

  late final FloatingMisbahaController _c = FloatingMisbahaController(
    vsync: this,
    count: widget.count,
    target: widget.target,
    phrase: widget.phrase,
    restAfter: widget.restAfter,
    vibration: widget.vibration,
    onCount: (n) => widget.onCount(n),
    onReset: (n) => widget.onReset(n),
    onUndo: (n) => widget.onUndo(n),
    onWindow: (w) async =>
        await widget.onWindow(w * widget.scale) / widget.scale,
    manual: widget.manual,
  );
  MisbahaAssets? _assets;
  Size _size = Size.zero;

  @override
  void initState() {
    super.initState();
    MisbahaAssets.load().then((a) {
      if (!mounted) return;
      setState(() => _assets = a);
      widget.onController?.call(_c);
    });
  }

  @override
  void didUpdateWidget(FloatingMisbaha old) {
    super.didUpdateWidget(old);
    _c
      ..restAfter = widget.restAfter
      ..vibration = widget.vibration;
    // Only real changes from outside: an answer that arrives late must not pull
    // the count back while the user is tapping.
    _c.sync(
      count: widget.count != old.count ? widget.count : null,
      target: widget.target != old.target ? widget.target : null,
      phrase: widget.phrase != old.phrase ? widget.phrase : null,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _c.reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  }

  @override
  void dispose() {
    _hold?.cancel();
    _c.dispose();
    super.dispose();
  }

  // --- layout -------------------------------------------------------------
  /// Centre of the bead or of the disc inside the window.
  Offset _center() {
    final window = FloatingWindow.fromHeight(_size.height);
    final inset = Misbaha.lerp(
      Misbaha.lerp(
        FloatingMotion.restInset,
        FloatingMotion.countInset,
        _c.wake,
      ),
      FloatingMotion.openInset,
      _c.open,
    );
    final opened = window.height == FloatingWindow.open.height;
    return Offset(
      widget.side == FloatingSide.right ? _size.width - inset : inset,
      window.anchor - (opened ? _c.shift * (1 - _c.open) : 0),
    );
  }

  /// Buttons appear where they stay, they do not travel with the disc.
  Rect _button(int i) {
    const s = FloatingMotion.buttonSize, inset = FloatingMotion.openInset;
    final o = Offset(
      widget.side == FloatingSide.right ? _size.width - inset : inset,
      FloatingWindow.fromHeight(_size.height).anchor,
    );
    return Rect.fromCenter(
      center:
          o +
          Offset(
            (1.5 - i) * FloatingMotion.buttonStep,
            FloatingMotion.buttonDrop,
          ),
      width: s,
      height: s,
    );
  }

  Rect _phraseRect(Offset o) => Rect.fromCenter(
    center: o + const Offset(0, FloatingMotion.phraseDrop),
    width: 114,
    height: 34,
  );

  _Hit _hit(Offset p) {
    final o = _center();
    if (_c.mode != FloatingMode.open) return _Hit.body;
    for (var i = 0; i < _buttons.length; i++) {
      if (_button(i).inflate(4).contains(p)) return _buttons[i];
    }
    if (widget.phrases.length > 1 && _phraseRect(o).contains(p)) {
      return _Hit.phrase;
    }
    return (p - o).distance <= FloatingMotion.disc ? _Hit.body : _Hit.none;
  }

  // --- finger -------------------------------------------------------------
  Timer? _hold;
  bool _openedByHold = false;
  int? _pointer;
  int _touch = 0;
  Offset _downAt = Offset.zero;
  Future<Offset>? _windowAt;
  _Hit _target = _Hit.none;
  bool _spent = false;

  void _down(PointerDownEvent e) {
    if (_pointer != null) return;
    _pointer = e.pointer;
    _downAt = e.localPosition;
    _target = _hit(e.localPosition / widget.scale);
    _spent = _target == _Hit.none;
    if (_spent) return;
    _openedByHold = false;
    _windowAt = widget.windowPosition?.call();
    final touch = ++_touch;
    if (_target == _Hit.body) {
      _c.hold(true);
      _hold = Timer(_longPress, () async {
        if (_c.mode == FloatingMode.open ||
            await _dragged() ||
            !mounted ||
            touch != _touch) {
          return;
        }
        if (_pointer == null || _spent) return;
        _spent = true;
        _openedByHold = true;
        if (widget.vibration) HapticFeedback.mediumImpact();
        _c.hold(false);
        _c.go(FloatingMode.open);
      });
    }
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer == _pointer && (e.localPosition - _downAt).distance > _slop) {
      _cancel();
    }
  }

  Future<void> _up(PointerUpEvent e) async {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _hold?.cancel();
    _c.hold(false);
    if (_spent) {
      if (!_openedByHold && await _dragged()) widget.onDragEnd?.call();
      return;
    }
    final target = _target;
    if (await _dragged()) {
      widget.onDragEnd?.call();
      return;
    }
    if (!mounted) return;
    _act(target);
  }

  void _cancel() {
    _spent = true;
    _hold?.cancel();
    _c.hold(false);
  }

  Future<bool> _dragged() async {
    final before = _windowAt, now = widget.windowPosition;
    if (before == null || now == null) return false;
    return (await now() - await before).distance > 6;
  }

  void _act(_Hit target) {
    switch (target) {
      case _Hit.body:
        _c.mode == FloatingMode.rest ? _c.go(FloatingMode.count) : _c.tap();
      case _Hit.phrase:
        final next = (_c.phrase + 1) % widget.phrases.length;
        _c.showPhrase(next);
        widget.onPhrase(next);
      case _Hit.reset:
        _c.reset();
      case _Hit.openApp:
        widget.onOpenApp();
      case _Hit.collapse:
        _c.go(FloatingMode.count);
      case _Hit.close:
        widget.onClose();
      case _Hit.none:
        break;
    }
  }

  // --- drawing ------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    final assets = _assets;
    if (assets == null) return const SizedBox.expand();
    final theme = TasbeehTheme.of(dark: widget.dark);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: (e) {
          if (e.pointer != _pointer) return;
          _pointer = null;
          _cancel();
        },
        child: LayoutBuilder(
          builder: (context, box) {
            final k = widget.scale;
            _size = box.biggest / k;
            return ClipRect(
              child: OverflowBox(
                alignment: Alignment.topLeft,
                minWidth: _size.width,
                maxWidth: _size.width,
                minHeight: _size.height,
                maxHeight: _size.height,
                child: Transform.scale(
                  scale: k,
                  alignment: Alignment.topLeft,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: FloatingMisbahaPainter(
                              c: _c,
                              assets: assets,
                              style: widget.style,
                              dark: widget.dark,
                              center: _center,
                              handleOpacity: widget.handleOpacity,
                            ),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: ListenableBuilder(
                          listenable: _c,
                          builder: (context, _) =>
                              _c.mode == FloatingMode.open || _c.open > .01
                              ? _opened(theme)
                              : Semantics(
                                  button: true,
                                  label: _c.mode == FloatingMode.rest
                                      ? 'السبحة العائمة'
                                      : 'سبّح',
                                  value: '${_c.count}',
                                  onTap: () => _act(_Hit.body),
                                  onLongPress: () => _c.go(FloatingMode.open),
                                  child: const SizedBox.expand(),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _opened(TasbeehTheme theme) {
    final o = _center(), open = _c.open;
    final text = Misbaha.easeInOut(.45, .95, open);
    final line = _phraseRect(o);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fromRect(
          rect: Rect.fromCenter(
            center: o + const Offset(0, 10),
            width: 110,
            height: 20,
          ),
          child: Opacity(
            opacity: text,
            child: Center(
              child: Text.rich(
                TextSpan(
                  text: widget.target > 0 ? 'من ' : 'بدون هدف',
                  children: [
                    if (widget.target > 0)
                      TextSpan(
                        text: '${widget.target}',
                        style: theme.number(13, color: theme.textSoft),
                      ),
                  ],
                ),
                style: theme.sans(12.5, color: theme.textSoft, height: 1.2),
              ),
            ),
          ),
        ),
        Positioned.fromRect(
          rect: line,
          child: Opacity(
            opacity: text,
            child: Semantics(
              button: widget.phrases.length > 1,
              label: 'الذكر، انقر لتغييره',
              onTap: () => _act(_Hit.phrase),
              child: ClipRect(child: _phrase(theme)),
            ),
          ),
        ),
        for (var i = 0; i < _buttons.length; i++) _buttonAt(i, open, theme),
      ],
    );
  }

  Widget _phrase(TasbeehTheme theme) {
    final t = _c.phraseIn;
    Widget one(int index, double dy, double opacity) => Positioned.fill(
      child: Transform.translate(
        offset: Offset(0, dy),
        child: Opacity(
          opacity: Misbaha.clamp01(opacity),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.phrases[index % widget.phrases.length],
                  style: theme.serif(15, height: 1.6),
                ),
                if (widget.phrases.length > 1)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 4, top: 2),
                    child: CustomPaint(
                      size: const Size.square(13),
                      painter: _Glyph(_Mark.down, theme.textFaint, 2.6),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    return Stack(
      children: [
        if (t < 1) one(_c.oldPhrase, -18 * t, 1 - 1.6 * t),
        one(_c.phrase, 18 * (1 - t), 1.6 * t - .6 + (t >= 1 ? 1 : 0)),
      ],
    );
  }

  Widget _buttonAt(int i, double open, TasbeehTheme theme) {
    final t = Misbaha.easeOut(.42 + .08 * i, .80 + .06 * i, open);
    final outward = widget.side == FloatingSide.right;
    final (mark, label) = switch (_buttons[i]) {
      _Hit.reset =>
        _c.canUndo
            ? (_Mark.undo, 'تراجع عن التصفير')
            : (_Mark.reset, 'تصفير العداد'),
      _Hit.openApp => (_Mark.app, 'افتح التطبيق'),
      _Hit.collapse => (outward ? _Mark.right : _Mark.left, 'تصغير'),
      _ => (_Mark.close, 'إيقاف السبحة العائمة'),
    };
    return Positioned.fromRect(
      rect: _button(i),
      child: Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, -18 * (1 - t)),
          child: Transform.scale(
            scale: .7 + .3 * t,
            child: Semantics(
              button: true,
              label: label,
              onTap: () => _act(_buttons[i]),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.dark
                      ? const Color(0xFF0E2821)
                      : const Color(0xFFFFFEFA),
                  border: Border.all(
                    color: widget.dark
                        ? const Color(0x1FFFFFFF)
                        : const Color(0x1412342A),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: widget.dark
                          ? const Color(0x59000000)
                          : const Color(0x3312342A),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Center(
                  child: CustomPaint(
                    size: const Size.square(19),
                    painter: _Glyph(mark, theme.text, 1.9),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _Mark { reset, undo, app, left, right, down, close }

/// Line icons on a 24 x 24 grid, in the same hand as the misbaha pages.
class _Glyph extends CustomPainter {
  const _Glyph(this.mark, this.color, this.stroke);

  final _Mark mark;
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final p = Path();
    void line(List<double> v) {
      p.moveTo(v[0], v[1]);
      for (var i = 2; i < v.length; i += 2) {
        p.lineTo(v[i], v[i + 1]);
      }
    }

    switch (mark) {
      case _Mark.reset:
        p.moveTo(4, 9);
        p.arcToPoint(
          const Offset(3.7, 14),
          radius: const Radius.circular(8),
          largeArc: true,
        );
        line([4, 4, 4, 9, 9, 9]);
      case _Mark.undo:
        line([9, 5, 4, 10, 9, 15]);
        p.moveTo(4, 10);
        p.lineTo(14, 10);
        p.arcTo(
          const Rect.fromLTWH(9, 10, 10, 10),
          -math.pi / 2,
          math.pi,
          false,
        );
        p.lineTo(11, 20);
      case _Mark.app:
        line([4, 9, 4, 4, 9, 4]);
        line([15, 4, 20, 4, 20, 9]);
        line([20, 15, 20, 20, 15, 20]);
        line([9, 20, 4, 20, 4, 15]);
      case _Mark.left:
        line([15, 5, 8, 12, 15, 19]);
      case _Mark.right:
        line([9, 5, 16, 12, 9, 19]);
      case _Mark.down:
        line([6, 9, 12, 15, 18, 9]);
      case _Mark.close:
        line([6, 6, 18, 18]);
        line([18, 6, 6, 18]);
    }
    canvas.drawPath(
      p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_Glyph old) =>
      old.mark != mark || old.color != color || old.stroke != stroke;
}
