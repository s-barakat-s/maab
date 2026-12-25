import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/adhkar_horizon/presentation/widgets/horizon_icons.dart';
import 'package:tasbeh/features/adhkar_horizon/presentation/widgets/horizon_parts.dart';

import 'appearance_controls.dart';
import 'appearance_model.dart';
import 'appearance_palette.dart';
import 'appearance_sky.dart';
import 'appearance_turn.dart';

/// The appearance page: the colour fills the screen with its name.
///
/// Presentation only. It shows [choice], reports what the user picks through
/// [onChanged], and knows nothing about storage or prayer times.
class AppearanceView extends StatefulWidget {
  const AppearanceView({
    super.key,
    required this.choice,
    required this.onChanged,
    this.options = AppearanceOptions.full,
    this.prayer = AppearancePrayer.fajr,
  });

  final AppearanceChoice choice;
  final ValueChanged<AppearanceChoice> onChanged;
  final AppearanceOptions options;

  /// The prayer whose time it is now; used while the colour follows it.
  final AppearancePrayer prayer;

  @override
  State<AppearanceView> createState() => _AppearanceViewState();
}

class _AppearanceViewState extends State<AppearanceView>
    with TickerProviderStateMixin {
  late final _open = AnimationController(
    vsync: this,
    duration: AppearanceMotion.open,
  );
  late final _spring = AnimationController.unbounded(vsync: this)
    ..addListener(_onSpring);
  late final _day = AnimationController(
    vsync: this,
    duration: AppearanceMotion.daybreak,
  );
  late final _pill = AnimationController.unbounded(vsync: this);
  late final _switch = AnimationController(
    vsync: this,
    duration: AppearanceMotion.control,
  );
  late final _prayers = AnimationController(
    vsync: this,
    duration: AppearanceMotion.circles,
  );

  late AppearanceFace _goal = _faceOf(widget);
  late final _turn = ValueNotifier(AppearanceTurn.still(_goal));
  AppearanceFace? _waiting;
  double _pull = 0;

  // One shader for each mode: both are on screen while the day breaks.
  ui.FragmentShader? _nightShader, _dayShader;

  bool _skyReady = false;
  bool _started = false;
  bool _calm = false;

  List<AppearanceMode> get _modes => [
    AppearanceMode.light,
    AppearanceMode.dark,
    if (widget.options.deviceMode) AppearanceMode.device,
  ];

  bool get _following =>
      widget.options.followsPrayer && widget.choice.followsPrayer;

  static AppearanceFace _faceOf(AppearanceView view) {
    if (!view.options.colors) {
      return AppearanceFace.color(AppearanceColor.emerald);
    }
    return view.options.followsPrayer && view.choice.followsPrayer
        ? AppearanceFace.prayer(view.prayer)
        : AppearanceFace.color(view.choice.color);
  }

  @override
  void initState() {
    super.initState();
    unawaited(_prepareSky());
  }

  Future<void> _prepareSky() async {
    await AppearanceSkyShader.load();
    if (!mounted) return;
    setState(() {
      _nightShader = AppearanceSkyShader.create();
      _dayShader = AppearanceSkyShader.create();
      _skyReady = true;
    });
    // Only now, so the plain fallback never flashes before the real sky.
    _run(_open, 1);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _calm = MediaQuery.disableAnimationsOf(context);
    if (_started) {
      _followMode();
      return;
    }
    _started = true;
    _pill.value = _modes.indexOf(widget.choice.mode).toDouble();
    _day.value = _isDark ? 0 : 1;
    _switch.value = _prayers.value = _following ? 1 : 0;
  }

  @override
  void didUpdateWidget(AppearanceView old) {
    super.didUpdateWidget(old);
    _followMode();
    final following = _following ? 1.0 : 0.0;
    _run(_switch, following, curve: Curves.easeInOutCubic);
    _run(_prayers, following);
    final place = _modes.indexOf(widget.choice.mode).toDouble();
    if (widget.choice.mode != old.choice.mode) {
      if (_calm) {
        _pill.value = place;
      } else {
        _pill.animateWith(
          SpringSimulation(AppearanceMotion.hurry, _pill.value, place, 0),
        );
      }
    }
    final face = _faceOf(widget);
    if (face != _goal) _turnTo(face, forward: _isForward(face, old));
  }

  @override
  void dispose() {
    _open.dispose();
    _spring.dispose();
    _day.dispose();
    _pill.dispose();
    _switch.dispose();
    _prayers.dispose();
    _turn.dispose();
    _nightShader?.dispose();
    _dayShader?.dispose();
    super.dispose();
  }

  void _run(
    AnimationController controller,
    double target, {
    Curve curve = Curves.linear,
  }) {
    if (_calm) {
      controller.value = target;
    } else if (controller.value != target || controller.isAnimating) {
      controller.animateTo(target, curve: curve);
    }
  }

  // ---- Light and dark

  bool get _isDark => switch (widget.choice.mode) {
    AppearanceMode.light => false,
    AppearanceMode.dark => true,
    AppearanceMode.device =>
      MediaQuery.platformBrightnessOf(context) == Brightness.dark,
  };

  void _followMode() {
    final target = _isDark ? 0.0 : 1.0;
    if (_day.value == target && !_day.isAnimating) return;
    _run(_day, target, curve: Curves.easeInOut);
  }

  void _pickMode(AppearanceMode mode) {
    if (mode == widget.choice.mode) return;
    HapticFeedback.selectionClick();
    widget.onChanged(widget.choice.copyWith(mode: mode));
  }

  // ---- The turning sky

  /// Later colours, and every new prayer, enter from the left.
  bool _isForward(AppearanceFace face, AppearanceView old) {
    final was = old.options.followsPrayer && old.choice.followsPrayer;
    if (_following) return true;
    if (was) return false;
    return face.slot > _turn.value.settledOnNearest.from.slot;
  }

  void _turnTo(AppearanceFace face, {required bool forward}) {
    _goal = face;
    _waiting = null;
    if (_calm) {
      _spring.stop();
      _turn.value = AppearanceTurn.still(face);
      return;
    }
    final t = _turn.value.settledOnNearest;
    if (t.from == face) {
      _turn.value = t;
      _settle(0);
    } else if (t.to == face) {
      _turn.value = t;
      _settle(t.side);
    } else if (t.progress < .03) {
      _turn.value = AppearanceTurn(t.from, face, 0);
      _settle(forward ? 1 : -1);
    } else {
      // Two skies at most: finish this one quickly, then go on.
      _waiting = face;
      _turn.value = t;
      _settle(0, hurry: true);
    }
  }

  void _settle(double target, {double velocity = 0, bool hurry = false}) {
    final spring = SpringSimulation(
      hurry ? AppearanceMotion.hurry : AppearanceMotion.settle,
      _turn.value.amount,
      target,
      velocity,
      tolerance: const Tolerance(distance: .0008, velocity: .008),
    );
    _spring.animateWith(spring).then((_) => _arrive(target));
  }

  void _onSpring() {
    final t = _turn.value;
    // A turn that springs back must not swing past its own sky.
    var amount = _spring.value;
    if (t.amount != 0 && t.from != t.to && amount * t.amount < 0) amount = 0;
    _turn.value = AppearanceTurn(t.from, t.to, amount);
  }

  void _arrive(double target) {
    final t = _turn.value;
    final face = target == 0 ? t.from : t.to;
    _turn.value = AppearanceTurn.still(face);
    final next = _waiting;
    if (next != null) _turnTo(next, forward: next.slot > face.slot);
  }

  AppearanceFace? _neighbour(AppearanceFace face, double side) {
    if (_following || !widget.options.colors) return null;
    final slot = face.slot + side.toInt();
    if (slot < 0 || slot >= AppearanceColor.values.length) return null;
    return AppearanceFace.color(AppearanceColor.values[slot]);
  }

  void _dragStart(DragStartDetails _) {
    _spring.stop();
    _waiting = null;
    _turn.value = _turn.value.settledOnNearest;
    _pull = _turn.value.amount;
  }

  void _dragUpdate(DragUpdateDetails details, double width) {
    final t = _turn.value;
    final before = _pull;
    _pull += details.delta.dx / (width * AppearanceMotion.dragShare);
    final side = _pull < 0 ? -1.0 : 1.0;
    final sameSide = before != 0 && before.sign == side && t.from != t.to;
    final other = sameSide ? t.to : _neighbour(t.from, side);
    if (other == null) {
      final lean = .20 * (1 - math.exp(-_pull.abs() / .6));
      _turn.value = AppearanceTurn(t.from, t.from, side * lean);
      return;
    }
    _pull = _pull.clamp(-1.0, 1.0);
    _turn.value = AppearanceTurn(t.from, other, _pull);
  }

  void _dragEnd(double velocity, double width) {
    final t = _turn.value;
    final speed = velocity / (width * AppearanceMotion.dragShare);
    final along = velocity * t.side;
    final turns =
        t.from != t.to &&
        (along > AppearanceMotion.flick ||
            t.progress > AppearanceMotion.dragCommit &&
                along > -AppearanceMotion.flick);
    final face = turns ? t.to : t.from;
    if (_calm) {
      _turn.value = AppearanceTurn.still(face);
    } else {
      _settle(turns ? t.side : 0, velocity: speed.clamp(-6.0, 6.0));
    }
    final changed = face != _goal;
    _goal = face;
    if (changed) _report(AppearanceColor.values[face.slot]);
  }

  void _report(AppearanceColor color) {
    HapticFeedback.selectionClick();
    widget.onChanged(widget.choice.copyWith(color: color));
  }

  void _pickColor(AppearanceColor color) {
    if (!_following && color != widget.choice.color) _report(color);
  }

  void _step(int by) {
    final next = widget.choice.color.index + by;
    if (next >= 0 && next < AppearanceColor.values.length) {
      _pickColor(AppearanceColor.values[next]);
    }
  }

  // ---- The page

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        final line = HorizonLine.fit(
          width: width,
          height: box.maxHeight,
          colors: widget.options.colors,
        );
        return AnimatedBuilder(
          animation: _day,
          builder: (context, _) {
            final day = _day.value;
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: day < .5
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark,
              child: ColoredBox(
                color: (day < .5 ? AppearanceTone.night : AppearanceTone.day)
                    .ground,
                child: SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  child: Stack(
                    children: [
                      if (day < 1)
                        _layer(
                          AppearanceTone.night,
                          line,
                          box,
                          active: day < .5,
                        ),
                      if (day > 0)
                        _Daybreak(
                          progress: day,
                          line: line,
                          child: _layer(
                            AppearanceTone.day,
                            line,
                            box,
                            active: day >= .5,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    ),
  );

  Widget _layer(
    AppearanceTone tone,
    HorizonLine line,
    BoxConstraints box, {
    required bool active,
  }) {
    final width = box.maxWidth;
    final padding = MediaQuery.paddingOf(context);
    final options = widget.options;
    final head = padding.top + 54;
    return KeyedSubtree(
      key: ValueKey(tone.dark),
      child: IgnorePointer(
        ignoring: !active,
        child: ExcludeSemantics(
          excluding: !active,
          child: Stack(
            children: [
              if (_skyReady)
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: AppearanceSkyPainter(
                        turn: _turn,
                        open: _open,
                        line: line,
                        tone: tone,
                        shader: tone.dark ? _nightShader : _dayShader,
                        pixels: MediaQuery.devicePixelRatioOf(context),
                      ),
                    ),
                  ),
                ),
              ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: box.maxHeight,
                  minWidth: width,
                ),
                child: Column(
                  children: [
                    SizedBox(
                      height: line.top,
                      child: _sky(tone, line, width, head),
                    ),
                    SizedBox(
                      height: math.max(
                        36,
                        line.drop(width) + (options.colors ? 4 : 28),
                      ),
                    ),
                    if (options.colors) ...[
                      // Five circles in a row, a little smaller on the
                      // narrowest phones.
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: AppearanceCircles(
                          tone: tone,
                          turn: _turn,
                          open: _open,
                          prayers: _prayers,
                          following: _following,
                          onColor: _pickColor,
                        ),
                      ),
                      const SizedBox(height: 28),
                    ],
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: _controls(tone),
                    ),
                    SizedBox(height: padding.bottom + 32),
                  ],
                ),
              ),
              Positioned(
                top: padding.top + 8,
                left: 20,
                right: 20,
                child: _header(tone),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(AppearanceTone tone) => ValueListenableBuilder(
    valueListenable: _turn,
    builder: (context, t, _) {
      final ink = Color.lerp(
        tone.ink(t.from.sky),
        tone.ink(t.to.sky),
        t.blend,
      )!;
      return Row(
        children: [
          HorizonTap(
            onTap: () => Navigator.maybePop(context),
            label: MaterialLocalizations.of(context).backButtonTooltip,
            sink: .07,
            child: Container(
              width: 46,
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: tone.round,
              ),
              child: HorizonIcon(
                HorizonGlyph.back,
                color: ink,
                size: 20,
                stroke: 1.8,
              ),
            ),
          ),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                'المظهر',
                textAlign: TextAlign.center,
                textScaler: MediaQuery.textScalerOf(
                  context,
                ).clamp(maxScaleFactor: 1.4),
                style: TextStyle(
                  fontFamily: AppFonts.thmanyahSerifDisplay,
                  fontWeight: FontWeight.w700,
                  fontSize: 21,
                  height: 1.4,
                  color: ink,
                ),
              ),
            ),
          ),
          const SizedBox(width: 46),
        ],
      );
    },
  );

  Widget _sky(
    AppearanceTone tone,
    HorizonLine line,
    double width,
    double head,
  ) {
    final free = line.top - head;
    final size = math.min(118 * (width / 390).clamp(.8, 1.3), free * .39);
    final center = head + free * .52;
    final options = widget.options;
    final next = _neighbour(_goal, 1);
    final previous = _neighbour(_goal, -1);
    return Semantics(
      container: true,
      label: options.colors ? 'لون التطبيق' : null,
      value: options.colors ? _goal.word : null,
      increasedValue: next?.word,
      decreasedValue: previous?.word,
      onIncrease: next == null ? null : () => _step(1),
      onDecrease: previous == null ? null : () => _step(-1),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onHorizontalDragStart: _dragStart,
        onHorizontalDragUpdate: (d) => _dragUpdate(d, width),
        onHorizontalDragEnd: (d) => _dragEnd(d.primaryVelocity ?? 0, width),
        onHorizontalDragCancel: () {
          if (!_spring.isAnimating && _turn.value.amount != 0) {
            _dragEnd(0, width);
          }
        },
        child: ExcludeSemantics(
          excluding: options.colors,
          child: AnimatedBuilder(
            animation: Listenable.merge([_turn, _open]),
            builder: (context, _) {
              final t = _turn.value;
              final arrive = AppearanceMotion.out.transform(
                const Interval(.24, .83).transform(_open.value),
              );
              Widget word(AppearanceFace face, double angle, double opacity) =>
                  Positioned(
                    left: 0,
                    right: 0,
                    top: center - size * .85 + 16 * (1 - arrive),
                    height: size * 1.7,
                    child: Transform.rotate(
                      angle: angle,
                      origin: Offset(0, line.top + line.radius - center),
                      child: Opacity(
                        opacity: opacity * arrive,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              options.colors
                                  ? face.word
                                  : (tone.dark
                                            ? AppearanceMode.dark
                                            : AppearanceMode.light)
                                        .label,
                              textScaler: TextScaler.noScaling,
                              style: TextStyle(
                                fontFamily: AppFonts.thmanyahSerifDisplay,
                                fontWeight: FontWeight.w700,
                                fontSize: size,
                                height: 1.35,
                                color: tone.ink(face.sky),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  if (t.oldOpacity > 0) word(t.from, t.oldWord, t.oldOpacity),
                  if (t.newOpacity > 0) word(t.to, t.newWord, t.newOpacity),
                  Positioned(
                    left: 24,
                    right: 24,
                    bottom: line.top - (center - size * .66),
                    child: Text(
                      options.colors ? 'لون التطبيق' : 'الوضع',
                      textAlign: TextAlign.center,
                      style: appearanceText(
                        17,
                        color:
                            Color.lerp(
                              tone.ink(t.from.sky),
                              tone.ink(t.to.sky),
                              t.blend,
                            )!.withValues(
                              alpha:
                                  .88 *
                                  const Interval(
                                    .14,
                                    .63,
                                  ).transform(_open.value),
                            ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _controls(AppearanceTone tone) {
    final device = widget.choice.mode == AppearanceMode.device;
    return Column(
      children: [
        if (widget.options.colors)
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 9),
            child: Row(
              children: [
                Text(
                  'الوضع',
                  style: appearanceText(
                    15,
                    color: tone.text,
                    weight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AnimatedOpacity(
                    opacity: device ? 1 : 0,
                    duration: _calm ? Duration.zero : AppearanceMotion.control,
                    child: ExcludeSemantics(
                      excluding: !device,
                      child: Text(
                        tone.dark ? 'جهازك الآن داكن' : 'جهازك الآن فاتح',
                        textAlign: TextAlign.end,
                        style: appearanceText(13.5, color: tone.faint),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: AppearanceModes(
            tone: tone,
            turn: _turn,
            position: _pill,
            modes: _modes,
            selected: widget.choice.mode,
            onMode: _pickMode,
          ),
        ),
        if (widget.options.followsPrayer)
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 20, 28, 0),
            child: AppearanceSwitchRow(
              tone: tone,
              turn: _turn,
              position: _switch,
              label: 'لون التطبيق يتبع الصلاة',
              value: widget.choice.followsPrayer,
              onChanged: (value) {
                HapticFeedback.selectionClick();
                widget.onChanged(widget.choice.copyWith(followsPrayer: value));
              },
            ),
          ),
      ],
    );
  }
}

/// Uncovers the light page from the line of the horizon: upwards into the sky
/// and down over the ground at once. Played backwards, night falls.
class _Daybreak extends StatelessWidget {
  const _Daybreak({
    required this.progress,
    required this.line,
    required this.child,
  });

  final double progress;
  final HorizonLine line;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (progress >= 1) return child;
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (box) {
        const above = 130.0, below = 46.0;
        final r = line.radius;
        final far = math.sqrt(
          box.width * box.width / 4 + (line.top + r) * (line.top + r),
        );
        final up = math.max(0.0, progress * (far - r + above) - above);
        final down = math.max(
          0.0,
          progress * (box.height - line.top + 2 * below) - below,
        );
        final reach = r + up + above;
        final seen = Color.fromRGBO(0, 0, 0, math.min(1, progress * 7));
        double at(double radius) => (radius / reach).clamp(0.0, 1.0);
        return ui.Gradient.radial(
          Offset(box.width / 2, line.top + r),
          reach,
          [const Color(0x00000000), seen, seen, const Color(0x00000000)],
          [at(r - down - below), at(r - down), at(r + up), 1],
        );
      },
      child: child,
    );
  }
}
