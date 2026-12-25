import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../adhkar_horizon/presentation/widgets/horizon_icons.dart';
import '../domain/qibla_motion.dart';
import '../domain/qibla_reading.dart';
import 'painters/calibration_painter.dart';
import 'painters/kaaba_painter.dart';
import 'painters/qibla_sky_painter.dart';
import 'qibla_style.dart';
import 'widgets/qibla_layout.dart';
import 'widgets/qibla_number.dart';

/// «النور»: the light and the Kaaba walk along the horizon as the user turns,
/// until both stand in the middle.
///
/// UI only. Location, compass and calibration come through [source].
class QiblaScreen extends StatefulWidget {
  const QiblaScreen({required this.source, super.key});

  final QiblaSource source;

  @override
  State<QiblaScreen> createState() => _QiblaScreenState();
}

class _QiblaScreenState extends State<QiblaScreen>
    with SingleTickerProviderStateMixin {
  static const _introSeconds = 1.1;

  final _motion = QiblaMotion();
  final _sky = _Pulse(), _content = _Pulse();
  late final Ticker _ticker = createTicker(_onTick);
  QiblaNumberFace? _number;
  ui.FragmentShader? _shader;
  Duration _last = Duration.zero;
  double _time = 0, _intro = 0;
  bool _reduceMotion = false, _dark = false, _settled = false;
  QiblaStatus? _shownScene;

  @override
  void initState() {
    super.initState();
    _shader = QiblaSkyShader.create();
    if (_shader == null) {
      QiblaSkyShader.load().then((_) {
        if (mounted) setState(() => _shader = QiblaSkyShader.create());
      });
    }
    widget.source.reading.addListener(_wake);
    _ticker.start();
  }

  @override
  void didUpdateWidget(QiblaScreen old) {
    super.didUpdateWidget(old);
    if (old.source != widget.source) {
      old.source.reading.removeListener(_wake);
      widget.source.reading.addListener(_wake);
      _wake();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    final style = QiblaStyle.of(context);
    _dark = style.dark;
    if (_number?.color != style.onSky) {
      _number?.dispose();
      _number = QiblaNumberFace(style.onSky);
    }
    _wake();
  }

  @override
  void dispose() {
    widget.source.reading.removeListener(_wake);
    _ticker.dispose();
    _number?.dispose();
    _shader?.dispose();
    _sky.dispose();
    _content.dispose();
    super.dispose();
  }

  void _wake() => _settled = false;

  void _onTick(Duration elapsed) {
    // After a pause the page continues; it does not leap.
    final dt = math.min(.1, (elapsed - _last).inMicroseconds / 1e6);
    _last = elapsed;
    if (!_reduceMotion) _time += dt;

    final arrivals = _motion.arrivals;
    if (!_settled) {
      _intro = _reduceMotion ? 1 : math.min(1, _intro + dt / _introSeconds);
      _motion.advance(dt, widget.source.reading.value);
      final counting = _number!.advance(
        dt,
        _motion.number,
        snap: _shownScene != _motion.scene,
      );
      _shownScene = _motion.scene;
      _settled = _intro == 1 && !counting && !_motion.moving;
      _content.beat();
    } else if (_motion.scene == QiblaStatus.needsCalibration &&
        !_reduceMotion) {
      _content.beat();
    }
    if (_motion.arrivals != arrivals) HapticFeedback.mediumImpact();
    // The night sky twinkles; the day sky is drawn again only when it changes.
    if (!_settled || (_dark && !_reduceMotion)) _sky.beat();
  }

  @override
  Widget build(BuildContext context) {
    final style = QiblaStyle.of(context);
    final overlay = style.dark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: Material(
        color: style.ground,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final layout = QiblaLayout(
              constraints.biggest,
              MediaQuery.paddingOf(context),
            );
            return Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(
                  child: CustomPaint(
                    painter: QiblaSkyPainter(
                      shader: _shader,
                      motion: _motion,
                      time: () => _time,
                      layout: layout,
                      style: style,
                      pixelRatio: MediaQuery.devicePixelRatioOf(context),
                      repaint: _sky,
                    ),
                  ),
                ),
                _Header(layout: layout, style: style),
                ListenableBuilder(
                  listenable: _content,
                  builder: (context, _) => _scene(context, layout, style),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _scene(BuildContext context, QiblaLayout layout, QiblaStyle style) {
    final reading = widget.source.reading.value;
    final opacity = _motion.sceneOpacity * QiblaMotion.smooth(.25, .80, _intro);
    return switch (_motion.scene) {
      QiblaStatus.ready => _Turning(
        layout: layout,
        style: style,
        motion: _motion,
        reading: reading,
        number: _number!,
        opacity: opacity,
        entrance: 1 - QiblaMotion.smooth(.30, 1, _intro),
        still: _reduceMotion,
      ),
      QiblaStatus.needsCalibration => _Message(
        layout: layout,
        opacity: opacity,
        top: _SkyText('البوصلة تحتاج إلى ضبط', 19, style),
        middle: CustomPaint(
          size: CalibrationPainter.size,
          painter: CalibrationPainter(
            style: style,
            turns: _reduceMotion ? null : _time / 3.4,
          ),
        ),
        bottom: _SkyText('حرّك هاتفك في الهواء على هذا الشكل', 15.5, style),
        ground: _Place(layout: layout, style: style, reading: reading),
      ),
      QiblaStatus.needsLocation => _Message(
        layout: layout,
        opacity: opacity,
        middle: Text(
          'أين أنت الآن؟',
          textAlign: TextAlign.center,
          textScaler: TextScaler.noScaling,
          style: QiblaStyle.serif(58, style.onSky),
        ),
        bottom: _SkyText('نحتاج موقعك لنحدد اتجاه القبلة', 16, style),
        ground: _LocationActions(
          layout: layout,
          style: style,
          source: widget.source,
        ),
      ),
      QiblaStatus.noCompass => _Message(
        layout: layout,
        opacity: opacity,
        top: _SkyText(QiblaReading.directionName(reading.bearing), 19, style),
        middle: Text(
          '${reading.bearing.round()}°',
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.noScaling,
          style: QiblaStyle.number(QiblaNumberFace.smallSize, style.onSky),
        ),
        bottom: _SkyText('هاتفك بلا بوصلة، فالزاوية من الشمال', 15.5, style),
        ground: _Place(layout: layout, style: style, reading: reading),
      ),
    };
  }
}

/// Asks its listeners to draw again.
class _Pulse extends ChangeNotifier {
  void beat() => notifyListeners();
}

/// The compass itself: turning, near, arrived.
class _Turning extends StatelessWidget {
  const _Turning({
    required this.layout,
    required this.style,
    required this.motion,
    required this.reading,
    required this.number,
    required this.opacity,
    required this.entrance,
    required this.still,
  });

  final QiblaLayout layout;
  final QiblaStyle style;
  final QiblaMotion motion;
  final QiblaReading reading;
  final QiblaNumberFace number;

  /// Of the whole scene. [entrance] goes 1 -> 0 while the page opens.
  final double opacity, entrance;
  final bool still;

  @override
  Widget build(BuildContext context) {
    final arrival = motion.arrival;
    final leaving = QiblaMotion.smooth(0, .38, arrival);
    final arrived = QiblaMotion.smooth(.27, .85, arrival);
    final turning = opacity * (1 - leaving);
    final found = opacity * arrived;
    final turn = motion.turnRight ? 'اتجه لليمين' : 'اتجه لليسار';
    final direction = QiblaReading.directionName(reading.bearing);
    return Semantics(
      container: true,
      liveRegion: true,
      label: motion.locked
          ? 'أنت الآن على القبلة'
          : '$turn، ${math.max(10, (motion.number / 10).round() * 10)} درجة',
      child: ExcludeSemantics(
        child: Stack(
          fit: StackFit.expand,
          children: [
            _SkyColumn(
              layout: layout,
              top: _Swap(
                first: _SkyText(turn, 19, style),
                firstOpacity: turning * motion.turnOpacity,
                second: _SkyText(
                  '\u2066${reading.bearing.round()}°\u2069 $direction',
                  19,
                  style,
                ),
                secondOpacity: found,
              ),
              middle: _Swap(
                first: _soften(
                  (still ? 0 : leaving) * 7,
                  1 + (still ? 0 : .10 * leaving),
                  CustomPaint(
                    size: Size(layout.width, QiblaNumberFace.height),
                    painter: QiblaNumberPainter(
                      face: number,
                      number: motion.number,
                      width: number.width,
                      scale: number.scale,
                    ),
                  ),
                ),
                firstOpacity: turning,
                second: _soften(
                  (still ? 0 : 1 - arrived) * 8,
                  still ? 1 : .94 + .06 * arrived,
                  Text(
                    'أمامك',
                    textScaler: TextScaler.noScaling,
                    style: QiblaStyle.serif(96, style.onSky),
                  ),
                ),
                secondOpacity: found,
              ),
              bottom: _Swap(
                first: _Swap(
                  first: _SkyText('حتى يصل النور للمنتصف', 15.5, style),
                  firstOpacity: turning * (1 - motion.near),
                  second: _SkyText('اقتربت، استدر ببطء', 15.5, style),
                  secondOpacity: turning * motion.near,
                ),
                firstOpacity: 1,
                second: _SkyText('أنت الآن على القبلة', 16, style),
                secondOpacity: found,
              ),
            ),
            _middleMark(arrival),
            _Place(
              layout: layout,
              style: style,
              reading: reading,
              opacity: opacity,
            ),
            _kaaba(),
          ],
        ),
      ),
    );
  }

  Widget _soften(double blur, double scale, Widget child) => Transform.scale(
    scale: scale,
    child: ImageFiltered(
      enabled: blur > .1,
      imageFilter: ui.ImageFilter.blur(
        sigmaX: blur,
        sigmaY: blur,
        tileMode: TileMode.decal,
      ),
      child: child,
    ),
  );

  /// Where the light should end up.
  Widget _middleMark(double arrival) => Positioned(
    top: (layout.apex + 40 - 6 * arrival) * layout.unit,
    left: (layout.width / 2 - 1) * layout.unit,
    width: 2 * layout.unit,
    height: 22 * layout.unit,
    child: Opacity(
      opacity: opacity * .5 * (1 - QiblaMotion.smooth(0, .5, arrival)),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: style.text,
          borderRadius: BorderRadius.circular(1),
        ),
      ),
    ),
  );

  Widget _kaaba() {
    final arrived = QiblaMotion.smooth(0, 1, motion.arrival);
    final since = motion.sinceArrival;
    final moving =
        QiblaLayout.movingRadius + 3 * math.exp(-motion.angle.abs() / 14);
    final breath = still
        ? 0.0
        : math.sin(math.min(1, since / .9) * math.pi) * .035 * arrived;
    final radius =
        ui.lerpDouble(moving, QiblaLayout.discRadius, arrived)! * (1 + breath);
    final edge = motion.angle < 0 ? -1 : 1;
    final place = layout.onHorizon(layout.lightX(motion.position));
    final visible = opacity * motion.presence;
    const full = QiblaLayout.discRadius;
    return Positioned(
      left: 0,
      top: 0,
      child: Transform.translate(
        offset:
            Offset(
              place.dx - full + 70 * entrance * edge,
              place.dy - full - 9 * arrived,
            ) *
            layout.unit,
        child: SizedBox.square(
          dimension: full * 2 * layout.unit,
          child: Opacity(
            opacity: visible,
            child: Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [
                if (motion.locked &&
                    !still &&
                    since < QiblaMotion.rippleSeconds)
                  CustomPaint(
                    painter: ArrivalRipplePainter(
                      seconds: since,
                      color: style.discRim,
                      radius: radius * layout.unit,
                    ),
                  ),
                Transform.scale(
                  scale: radius / full,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Opacity(
                        opacity: arrived,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: [style.arrivalGlow],
                          ),
                        ),
                      ),
                      // Drawn once at full size; only its layer moves.
                      RepaintBoundary(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: [style.discShadow],
                          ),
                          child: CustomPaint(painter: KaabaDiscPainter(style)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A scene without a direction: a few calm words, and what to do under them.
class _Message extends StatelessWidget {
  const _Message({
    required this.layout,
    required this.opacity,
    required this.middle,
    required this.bottom,
    required this.ground,
    this.top,
  });

  final QiblaLayout layout;
  final double opacity;
  final Widget? top;
  final Widget middle, bottom, ground;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: opacity < .5,
    child: Opacity(
      opacity: opacity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _SkyColumn(
            layout: layout,
            top: top ?? const SizedBox.shrink(),
            middle: middle,
            bottom: bottom,
          ),
          ground,
        ],
      ),
    ),
  );
}

/// The words over the horizon. Everything gets smaller together only when the
/// sky is too short, such as on a phone on its side.
class _SkyColumn extends StatelessWidget {
  const _SkyColumn({
    required this.layout,
    required this.top,
    required this.middle,
    required this.bottom,
  });

  final QiblaLayout layout;
  final Widget top, middle, bottom;

  @override
  Widget build(BuildContext context) {
    final height = layout.apex - 40 - layout.skyTop - (layout.low ? 8 : 24);
    return Positioned(
      left: 0,
      right: 0,
      top: (layout.skyTop + (layout.low ? 8 : 24)) * layout.unit,
      height: math.max(1, height) * layout.unit,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: layout.width * layout.unit,
          child: FittedBox(
            fit: BoxFit.fitWidth,
            child: SizedBox(
              width: layout.width,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  top,
                  const SizedBox(height: 11),
                  SizedBox(
                    height: QiblaNumberFace.height,
                    child: OverflowBox(
                      minWidth: 0,
                      maxWidth: layout.width,
                      minHeight: 0,
                      maxHeight: 220,
                      child: middle,
                    ),
                  ),
                  const SizedBox(height: 42),
                  bottom,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Two things in the same place, each with its own opacity.
class _Swap extends StatelessWidget {
  const _Swap({
    required this.first,
    required this.firstOpacity,
    required this.second,
    required this.secondOpacity,
  });

  final Widget first, second;
  final double firstOpacity, secondOpacity;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.center,
    clipBehavior: Clip.none,
    children: [
      Opacity(opacity: firstOpacity, child: first),
      Opacity(opacity: secondOpacity, child: second),
    ],
  );
}

class _SkyText extends StatelessWidget {
  const _SkyText(this.text, this.size, this.style);

  final String text;
  final double size;
  final QiblaStyle style;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: QiblaStyle.sans(size, style.onSky.withValues(alpha: .92)),
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.layout, required this.style});

  final QiblaLayout layout;
  final QiblaStyle style;

  @override
  Widget build(BuildContext context) {
    final u = layout.unit, side = QiblaLayout.headerHeight * u;
    return Positioned(
      top: layout.headerTop * u,
      left: 20 * u + layout.padding.left,
      right: 20 * u + layout.padding.right,
      height: math.max(side, 48),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Text(
            'القبلة',
            textScaler: MediaQuery.textScalerOf(
              context,
            ).clamp(maxScaleFactor: 1.5),
            style: QiblaStyle.serif(21 * u, style.onSky),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Semantics(
              button: true,
              label: 'رجوع',
              child: Material(
                color: style.fill,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => Navigator.of(context).maybePop(),
                  child: SizedBox.square(
                    dimension: math.max(side, 44),
                    child: Center(
                      child: HorizonIcon(
                        HorizonGlyph.back,
                        color: style.onSky,
                        size: 20 * u,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// What sits under the horizon, [gap] below its top. It gets smaller only when
/// large text would not fit above the bottom of the screen.
class _Ground extends StatelessWidget {
  const _Ground({
    required this.layout,
    required this.gap,
    required this.width,
    required this.child,
  });

  final QiblaLayout layout;
  final double gap, width;
  final Widget child;

  @override
  Widget build(BuildContext context) => Positioned(
    top: (layout.apex + gap) * layout.unit,
    left: 0,
    right: 0,
    bottom: layout.padding.bottom + 10 * layout.unit,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.topCenter,
      child: SizedBox(width: width, child: child),
    ),
  );
}

/// The city and how far Mecca is.
class _Place extends StatelessWidget {
  const _Place({
    required this.layout,
    required this.style,
    required this.reading,
    this.opacity = 1,
  });

  final QiblaLayout layout;
  final QiblaStyle style;
  final QiblaReading reading;
  final double opacity;

  static String _grouped(int value) => value.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );

  @override
  Widget build(BuildContext context) {
    final u = layout.unit, distance = reading.distanceKm;
    return _Ground(
      layout: layout,
      gap: layout.low ? 68 : 86,
      width: layout.screen.width - 48 * u,
      child: Opacity(
        opacity: opacity,
        child: Column(
          children: [
            Text(
              reading.place,
              textAlign: TextAlign.center,
              style: QiblaStyle.sans(15.5 * u, style.soft),
            ),
            if (distance != null) ...[
              SizedBox(height: 5 * u),
              Text(
                'المسافة إلى مكة ${_grouped(distance)} كم',
                textAlign: TextAlign.center,
                style: QiblaStyle.sans(13.5 * u, style.faint),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LocationActions extends StatelessWidget {
  const _LocationActions({
    required this.layout,
    required this.style,
    required this.source,
  });

  final QiblaLayout layout;
  final QiblaStyle style;
  final QiblaSource source;

  @override
  Widget build(BuildContext context) {
    final u = layout.unit;
    final allow = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30 * u),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: style.primary,
        ),
        boxShadow: style.primaryShadow,
      ),
      child: _Action(
        label: 'السماح بالموقع',
        height: 60 * u,
        style: QiblaStyle.sans(16.5 * u, style.onPrimary, bold: true),
        onTap: source.requestLocation,
      ),
    );
    final choose = _Action(
      label: 'اختيار المدينة يدويًا',
      height: 52 * u,
      style: QiblaStyle.sans(15 * u, style.soft),
      onTap: source.chooseCity,
    );
    return _Ground(
      layout: layout,
      gap: layout.low ? 46 : 68,
      width: math.min(layout.screen.width - 44 * u, 620 * u),
      child: layout.low
          ? Row(
              children: [
                Expanded(child: allow),
                SizedBox(width: 12 * u),
                Expanded(child: choose),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                allow,
                SizedBox(height: 14 * u),
                choose,
              ],
            ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.label,
    required this.height,
    required this.style,
    required this.onTap,
  });

  final String label;
  final double height;
  final TextStyle style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(height / 2),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: math.max(height, 48)),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            child: Text(label, textAlign: TextAlign.center, style: style),
          ),
        ),
      ),
    ),
  );
}
