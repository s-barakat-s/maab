import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:tasbeh/features/quran/domain/personal/quran_personal_models.dart';

import 'khatmah_controls.dart';
import 'khatmah_desk.dart';
import 'khatmah_juz.dart';
import 'khatmah_names.dart';
import 'khatmah_plan.dart';
import 'khatmah_sheet.dart';
import 'khatmah_sky.dart';
import 'khatmah_style.dart';

/// The three grounds of the page. Logging and the juz board open over [page].
enum _Root { plan, page, complete }

/// The khatmah: one horizon that is the plan, the progress and the ending.
class KhatmahPage extends StatefulWidget {
  const KhatmahPage({
    required this.desk,
    this.initial,
    this.activation = 0,
    super.key,
  });

  final KhatmahDesk desk;

  /// What is already known, so nothing flashes while the page opens.
  final KhatmahData? initial;

  /// A changed value asks for exactly one silent reload.
  final int activation;

  @override
  State<KhatmahPage> createState() => _KhatmahPageState();
}

class _KhatmahPageState extends State<KhatmahPage>
    with TickerProviderStateMixin, KhatmahShader {
  static const _pages = KhatmahMushaf.pages;

  late final _light = _controller(1300);
  late final _turn = _controller(900)..value = 1;
  late final _log = _controller(460);
  late final _open = _controller(620);
  late final _held = _controller(180);

  /// Pages read, as the bead shows them.
  late final _read = AnimationController.unbounded(vsync: this);
  late final _follow = createTicker(_chase);
  Duration _chased = Duration.zero;
  double _target = 0;
  double _grab = 0;

  _Root _root = _Root.plan, _from = _Root.plan;
  QuranKhatmah? _active;
  List<QuranKhatmah> _history = const [];
  QuranReadingPosition? _position;
  bool _ready = false, _failed = false, _still = false, _busy = false;
  int _daily = 20;

  /// What was just saved: the words stay as they were while they leave.
  int? _saved;

  /// Days the khatmah that was finished on this page took.
  int _took = 1;

  /// Pages read beyond the first gap, by juz.
  List<int> _beyond = const [];
  Future<void> _writes = Future.value();

  AnimationController _controller(int ms) => AnimationController(
    vsync: this,
    duration: Duration(milliseconds: ms),
  );

  bool get _logging => _log.value > 0;
  int get _upTo => _active?.readUpTo ?? 0;
  int get _logged => _target.round().clamp(0, _pages);

  @override
  void initState() {
    super.initState();
    loadShader();
    unawaited(
      KhatmahNames.load().then((_) {
        if (mounted) setState(() {});
      }),
    );
    if (widget.initial case final data?) {
      _take(data);
      _arrive();
    }
    unawaited(_reload());
  }

  @override
  void didUpdateWidget(KhatmahPage old) {
    super.didUpdateWidget(old);
    if (old.activation != widget.activation) unawaited(_reload());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void dispose() {
    _follow.dispose();
    for (final c in [_light, _turn, _log, _open, _held, _read]) {
      c.dispose();
    }
    super.dispose();
  }

  // ----------------------------------------------------------------- data

  void _take(KhatmahData data) {
    final (active, history, position) = data;
    _active = active;
    _history = history;
    _position = position;
    _ready = true;
    _failed = false;
    _count();
    if (_root != _Root.complete) {
      _root = active == null ? _Root.plan : _Root.page;
    }
  }

  void _count() {
    final active = _active;
    if (active == null) {
      _beyond = const [];
      return;
    }
    final list = List.filled(KhatmahMushaf.juzCount + 1, 0);
    for (final page in active.completedPages) {
      if (page > active.readUpTo) list[KhatmahMushaf.juzOfPage(page)]++;
    }
    _beyond = list;
  }

  /// The sky lights up and the line runs to where the reader is.
  void _arrive() {
    _from = _root;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_still) {
        _light.value = 1;
        _read.value = _upTo.toDouble();
      } else {
        unawaited(_light.forward());
        unawaited(
          _read.animateTo(
            _upTo.toDouble(),
            duration: const Duration(milliseconds: 1500),
            curve: const Interval(.12, 1, curve: Curves.easeInOutCubic),
          ),
        );
      }
    });
  }

  Future<void> _reload() async {
    try {
      final data = await widget.desk.load();
      if (!mounted) return;
      final first = !_ready;
      final before = _root;
      setState(() => _take(data));
      if (first) {
        _arrive();
      } else if (before != _root) {
        final next = _root;
        _root = before;
        _go(next);
      } else if (!_logging) {
        _settle(_upTo.toDouble());
      }
    } on Object {
      if (mounted && !_ready) setState(() => _failed = true);
    }
  }

  // --------------------------------------------------------------- moving

  void _run(AnimationController c, double to) {
    if (_still) {
      c.value = to;
    } else {
      unawaited(to > c.value ? c.forward() : c.reverse());
    }
  }

  void _go(_Root next) {
    if (next == _root) return;
    setState(() {
      _from = _root;
      _root = next;
    });
    _turn.value = 0;
    _run(_turn, 1);
    if (_open.value > 0) _run(_open, 0);
    if (next == _Root.plan) {
      // The line fades as it is; only then does it go back to its beginning.
      unawaited(
        (_still ? Future<void>.value() : _turn.forward()).whenComplete(() {
          if (mounted && _root == _Root.plan) _read.value = _target = 0;
        }),
      );
    } else {
      _settle(next == _Root.complete ? _pages.toDouble() : _upTo.toDouble());
    }
  }

  /// The bead travels to [to] on its own.
  void _settle(double to) {
    _follow.stop();
    _target = to;
    if (_still) {
      _read.value = to;
      return;
    }
    final far = (to - _read.value).abs();
    if (far < .001) return;
    unawaited(
      _read.animateTo(
        to,
        duration: Duration(
          milliseconds: (420 + far * 6).clamp(420, 1300).round(),
        ),
        curve: Curves.easeInOutCubic,
      ),
    );
  }

  /// The bead runs after the finger or the buttons.
  void _reach(double to) {
    final before = _logged;
    _target = to.clamp(0, _pages).toDouble();
    if (_logged != before) unawaited(HapticFeedback.selectionClick());
    if (_still) {
      _read.value = _target;
      return;
    }
    if (_follow.isActive) return;
    _read.stop();
    _chased = Duration.zero;
    unawaited(_follow.start());
  }

  void _chase(Duration now) {
    final step = (now - _chased).inMicroseconds / 1e6;
    _chased = now;
    final left = _target - _read.value;
    if (left.abs() < .02) {
      _read.value = _target;
      _follow.stop();
    } else {
      _read.value += left * (1 - math.exp(-step * 24));
    }
  }

  void _startLogging() {
    if (_active == null || _logging) return;
    _saved = null;
    final last = _position?.pageNumber ?? 0;
    final goal = _active!.dailyGoalPages ?? 1;
    // Where the reader was left, when it is a likely answer.
    final guess = last > _upTo && last - _upTo <= math.max(60, goal * 2)
        ? last
        : _upTo + math.max(1, goal);
    _run(_log, 1);
    _settle(math.min(guess, _pages).toDouble());
  }

  void _stopLogging() {
    _run(_log, 0);
    _settle(_upTo.toDouble());
  }

  void _setOpen(bool open, [double speed = 0]) {
    if (_still) {
      _open.value = open ? 1 : 0;
      return;
    }
    unawaited(
      _open.animateWith(
        SpringSimulation(
          SpringDescription.withDampingRatio(mass: 1, stiffness: 150, ratio: 1),
          _open.value,
          open ? 1 : 0,
          speed,
          snapToEnd: true,
        ),
      ),
    );
  }

  // -------------------------------------------------------------- choices

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _start() async {
    if (_busy) return;
    _busy = true;
    try {
      await widget.desk.create(_daily);
      final data = await widget.desk.load();
      if (!mounted) return;
      _active = data.$1;
      _history = data.$2;
      _count();
      _read.value = 0;
      _go(_active == null ? _Root.plan : _Root.page);
    } on Object {
      _say('تعذر بدء الختمة');
    } finally {
      _busy = false;
    }
  }

  void _save() {
    final active = _active;
    if (active == null) return;
    final to = _logged, from = _upTo;
    if (to == from) return;
    final pages = {...active.completedPages};
    final marks = [
      if (to > from)
        for (var p = from + 1; p <= to; p++)
          if (pages.add(p)) (p, true),
      if (to < from)
        for (var p = to + 1; p <= from; p++)
          if (pages.remove(p)) (p, false),
    ];
    unawaited(HapticFeedback.mediumImpact());
    _saved = to - from;
    setState(() => _active = active.withPages(pages));
    _count();
    _run(_log, 0);
    if (pages.length == _pages) {
      _took = khatmahDays(active);
      _go(_Root.complete);
    } else {
      _settle(_upTo.toDouble());
    }
    // The page has already moved on; the store takes the pages one by one.
    _writes = _writes.then((_) async {
      try {
        for (final (page, read) in marks) {
          await widget.desk.mark(active.id, page, read);
        }
      } on Object {
        _say('تعذر حفظ القراءة');
      }
      if (mounted && !_logging) await _reload();
    });
  }

  Future<void> _continue([int? page]) async {
    await _writes;
    await widget.desk.openPage(page ?? math.min(_upTo + 1, _pages));
    if (mounted) await _reload();
  }

  Future<void> _menu() async {
    final choice = await showKhatmahMenu(
      context,
      active: _root == _Root.page ? _active : null,
      history: _history,
      position: _position,
    );
    if (!mounted) return;
    switch (choice) {
      case KhatmahMenuChoice.lastRead:
        await _continue(_position!.pageNumber);
      case KhatmahMenuChoice.delete:
        final id = _active?.id;
        if (id == null || !await confirmKhatmahDeletion(context)) return;
        try {
          await _writes;
          await widget.desk.delete(id);
        } on Object {
          _say('تعذر حذف الختمة');
        }
        if (mounted) await _reload();
      case null:
        break;
    }
  }

  void _back() {
    if (_logging) {
      _stopLogging();
    } else if (_open.value > 0) {
      _setOpen(false);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  // --------------------------------------------------------------- layout

  @override
  Widget build(BuildContext context) {
    final style = KhatmahStyle.of(context);
    final overlay = style.dark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: AnimatedBuilder(
        animation: Listenable.merge([_log, _open]),
        builder: (context, child) => PopScope(
          canPop: !_logging && _open.value == 0,
          onPopInvokedWithResult: (popped, _) {
            if (!popped) _back();
          },
          child: child!,
        ),
        child: Scaffold(
          backgroundColor: style.ground,
          body: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.25,
            child: LayoutBuilder(
              builder: (context, box) {
                final m = _Metrics(box.biggest, MediaQuery.paddingOf(context));
                return _failed ? _failure(style, m) : _stage(style, m);
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _failure(KhatmahStyle style, _Metrics m) => Stack(
    children: [
      Center(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'تعذر تحميل بيانات الختمة',
                textAlign: TextAlign.center,
                style: style.serif(22),
              ),
              const SizedBox(height: 24),
              KhatmahButton(
                label: 'إعادة المحاولة',
                unit: 1,
                onTap: () => unawaited(_reload()),
              ),
            ],
          ),
        ),
      ),
      _header(style, m),
    ],
  );

  double _apexOf(_Root root, _Metrics m) =>
      root == _Root.plan ? m.planApex : m.pageApex;

  double get _turned => Curves.easeInOutCubic.transform(_turn.value);

  double _apex(_Metrics m) => ui.lerpDouble(
    ui.lerpDouble(_apexOf(_from, m), _apexOf(_root, m), _turned),
    m.boardApex,
    _open.value,
  )!;

  KhatmahScene _scene(_Metrics m) {
    double arc(_Root root) => root == _Root.plan ? 0 : 1;
    return KhatmahScene(
      apex: _apex(m),
      unit: m.u,
      read: (_read.value / _pages).clamp(0, 1),
      arc: _ready ? ui.lerpDouble(arc(_from), arc(_root), _turned)! : 0,
      rest: ui.lerpDouble(
        _from == _Root.page ? 0 : 1,
        _root == _Root.page ? 0 : 1,
        _turned,
      )!,
      light: Curves.easeOutCubic.transform(_light.value),
      held: Curves.easeOut.transform(_held.value),
    );
  }

  /// How present a ground is while one turns into another.
  double _presence(_Root root) {
    if (_from == _root) return root == _root ? _light.value : 0;
    final t = _turn.value;
    if (root == _root) return ((t - .45) / .55).clamp(0, 1);
    if (root == _from) return (1 - t / .4).clamp(0, 1);
    return 0;
  }

  Widget _stage(KhatmahStyle style, _Metrics m) => Stack(
    fit: StackFit.expand,
    children: [
      RepaintBoundary(
        child: CustomPaint(
          painter: KhatmahSkyPainter(
            scene: () => _scene(m),
            style: style,
            shader: shader,
            pixels: MediaQuery.devicePixelRatioOf(context),
            repaint: Listenable.merge([_light, _turn, _open, _read, _held]),
          ),
        ),
      ),
      if (_ready)
        AnimatedBuilder(
          animation: Listenable.merge([_light, _turn, _log, _open, _read]),
          builder: (context, _) => Stack(
            children: [
              if (_presence(_Root.plan) > 0) _plan(style, m),
              if (_presence(_Root.page) > 0) _page(style, m),
              if (_presence(_Root.complete) > 0) _complete(style, m),
            ],
          ),
        ),
      _header(style, m),
    ],
  );

  /// One centred line of the design.
  Widget _line(
    double top,
    double height,
    Widget child, {
    double opacity = 1,
    double? left,
    double? right,
    Alignment alignment = Alignment.center,
    required _Metrics m,
  }) => Positioned(
    left: left ?? m.edge,
    right: right ?? m.edge,
    top: top,
    height: height * m.u,
    child: IgnorePointer(
      ignoring: opacity < .5,
      child: ExcludeSemantics(
        excluding: opacity < .5,
        child: Opacity(
          opacity: opacity.clamp(0, 1),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: alignment,
            child: child,
          ),
        ),
      ),
    ),
  );

  Widget _wide(
    double top,
    double height,
    Widget child, {
    required _Metrics m,
    double opacity = 1,
    bool active = true,
  }) => Positioned(
    left: m.edge,
    right: m.edge,
    top: top,
    height: height * m.u,
    child: IgnorePointer(
      ignoring: !active || opacity < .5,
      child: ExcludeSemantics(
        excluding: !active || opacity < .5,
        child: Opacity(opacity: opacity.clamp(0, 1), child: child),
      ),
    ),
  );

  // ----------------------------------------------------------------- plan

  Widget _plan(KhatmahStyle style, _Metrics m) {
    final o = _presence(_Root.plan);
    final u = m.u, apex = _apex(m), r = m.under(m.planApex, 472);
    final today = DateTime.now();
    final pace = KhatmahPace(
      remainingPages: _pages,
      dailyPages: _daily,
      today: today,
    );
    final over = m.over(m.planApex, 266);
    double up(double design) => apex - (372 - design) * u * over;
    return Stack(
      children: [
        _line(
          up(132),
          26,
          Text(
            'ستختم يوم',
            style: style.sans(17 * u, color: style.sky.withValues(alpha: .9)),
          ),
          opacity: o,
          m: m,
        ),
        _line(
          up(158),
          138 * over,
          Text(
            '${pace.finish.day}',
            textScaler: TextScaler.noScaling,
            style: style.number(138 * u, color: style.sky).copyWith(height: 1),
          ),
          opacity: o,
          m: m,
        ),
        _line(
          up(296),
          52 * over,
          Text(
            KhatmahWords.monthOf(pace.finish, today),
            style: style.serif(36 * u, color: style.sky),
          ),
          opacity: o,
          m: m,
        ),
        _line(
          apex + 36 * r * u,
          72 * r,
          Text(
            '$_daily',
            textScaler: TextScaler.noScaling,
            style: style.number(64 * u),
          ),
          opacity: o,
          m: m,
        ),
        _line(
          apex + 110 * r * u,
          26 * r,
          Text(
            _daily == 1 ? 'صفحة واحدة في اليوم' : '${_noun(_daily)} في اليوم',
            style: style.sans(15.5 * u, color: style.soft),
          ),
          opacity: o,
          m: m,
        ),
        Positioned(
          left: 0,
          right: 0,
          top: apex + 156 * r * u,
          height: 92 * u,
          child: IgnorePointer(
            ignoring: o < .5,
            child: Opacity(
              opacity: o,
              child: KhatmahRuler(
                value: _daily,
                unit: u,
                onChanged: (value) => setState(() => _daily = value),
              ),
            ),
          ),
        ),
        _line(
          apex + 266 * r * u,
          26 * r,
          Text(
            '${KhatmahWords.pages(_pages)} في '
            '${KhatmahWords.daysAfterPreposition(pace.days)}',
            style: style.sans(14.5 * u, color: style.soft),
          ),
          opacity: o,
          m: m,
        ),
        _wide(
          m.bottom - 58 * u - 28 * u * r,
          58,
          KhatmahButton(
            label: 'ابدأ',
            unit: u,
            onTap: () => unawaited(_start()),
          ),
          opacity: o,
          active: _root == _Root.plan,
          m: m,
        ),
      ],
    );
  }

  /// «صفحات» or «صفحة», as the number above it asks.
  static String _noun(int count) {
    if (count == 2) return 'صفحتان';
    final tail = count % 100;
    return tail >= 3 && tail <= 10 ? 'صفحات' : 'صفحة';
  }

  // ----------------------------------------------------------------- page

  double _fill(int juz) {
    final part = KhatmahMushaf.juzFill(juz, _read.value);
    if (_beyond.isEmpty || _beyond[juz] == 0) return part;
    return math.min(1, part + _beyond[juz] / KhatmahMushaf.juzLength(juz));
  }

  void _dragOpen(DragUpdateDetails d, _Metrics m) =>
      _open.value -= d.primaryDelta! / (m.pageApex - m.boardApex);

  void _releaseOpen(DragEndDetails d, _Metrics m) {
    final speed = -d.primaryVelocity! / (m.pageApex - m.boardApex);
    _setOpen((_open.value + speed * .18) > .5, speed);
  }

  Widget _page(KhatmahStyle style, _Metrics m) {
    final present = _presence(_Root.page);
    final u = m.u, apex = _apex(m), r = m.under(m.pageApex, 392);
    final open = _open.value, log = Curves.easeInOut.transform(_log.value);
    final over = m.over(m.pageApex, 346);
    double up(double design) => apex - (452 - design) * u * over;
    final face = present * (1 - open * 2.4).clamp(0.0, 1.0);
    final board = present * ((open - .55) / .45).clamp(0.0, 1.0);
    final asked = face * (1 - log * 2).clamp(0.0, 1.0);
    final logging = face * (log * 2 - 1).clamp(0.0, 1.0);

    final page = (_read.value + 1 - log).round().clamp(1, _pages);
    final surah = KhatmahNames.surah(KhatmahMushaf.surahOfPage(page));
    final juz = KhatmahMushaf.juzOfPage(page);
    final change = _saved ?? _logged - _upTo;
    final today = DateTime.now();
    final active = _active;
    final pace = active == null ? null : KhatmahPace.of(active, today);
    final finish = pace?.finish ?? active?.targetDate;
    final layout = KhatmahJuzLayout(
      strip: Rect.fromLTWH(
        m.size.width / 2 - 159 * u,
        m.pageApex + 292 * r * u,
        318 * u,
        10 * u,
      ),
      board: m.board,
      unit: u,
    );
    final buttonTop = ui.lerpDouble(
      apex + 148 * r * u,
      m.boardButton,
      // Past the strip before the strip starts to grow.
      Curves.easeInOut.transform((open / .5).clamp(0, 1)),
    )!;
    final still = _root == _Root.page;
    final pulls = still && !_logging;

    // The whole page listens for the upward pull.
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      excludeFromSemantics: true,
      onVerticalDragStart: pulls ? (_) => _open.stop() : null,
      onVerticalDragUpdate: pulls ? (d) => _dragOpen(d, m) : null,
      onVerticalDragEnd: pulls ? (d) => _releaseOpen(d, m) : null,
      onVerticalDragCancel: pulls ? () => _setOpen(_open.value > .5) : null,
      child: Stack(
        children: [
          for (final (text, opacity) in [
            ('وصلت إلى صفحة', asked * (1 - open * 6).clamp(0.0, 1.0)),
            ('قرأت حتى صفحة', logging),
          ])
            if (opacity > 0)
              _line(
                up(136),
                28,
                Text(
                  text,
                  style: style.sans(
                    17 * u,
                    color: style.sky.withValues(alpha: .9),
                  ),
                ),
                opacity: opacity,
                m: m,
              ),
          _line(
            up(168),
            168 * over,
            Text(
              '$page',
              textScaler: TextScaler.noScaling,
              style: style
                  .number(168 * u, color: style.sky)
                  .copyWith(height: 1),
            ),
            opacity: face,
            m: m,
          ),
          if (asked > 0)
            _line(
              up(356),
              30,
              Text(
                'من $_pages',
                style: style.sans(
                  16 * u,
                  color: style.sky.withValues(alpha: .9),
                ),
              ),
              opacity: asked,
              m: m,
            ),
          if (logging > 0) ..._steps(style, m, up(346), logging, change),
          _line(
            apex + 32 * r * u,
            56 * r,
            Text(surah, style: style.serif(38 * u)),
            opacity: face,
            m: m,
          ),
          for (final (text, opacity) in [
            (
              finish == null
                  ? 'باقي ${KhatmahWords.pages(active?.remainingPages ?? 0)}'
                  : 'تختم في ${KhatmahWords.date(finish, today)}',
              asked,
            ),
            ('حرّك النقطة على الأفق', logging),
          ])
            if (opacity > 0)
              _line(
                apex + 94 * r * u,
                26 * r,
                Text(text, style: style.sans(15.5 * u, color: style.soft)),
                opacity: opacity,
                m: m,
              ),
          _line(
            m.boardTitle,
            60 * m.boardScale,
            Text.rich(
              TextSpan(
                style: style.serif(42 * u),
                children: [
                  const TextSpan(text: 'الجزء '),
                  TextSpan(text: '$juz', style: style.number(40 * u)),
                ],
              ),
            ),
            alignment: Alignment.centerRight,
            opacity: board,
            m: m,
          ),
          _line(
            m.boardTitle,
            60 * m.boardScale,
            Text(
              'من ${KhatmahMushaf.juzCount}',
              style: style.sans(15 * u, color: style.soft),
            ),
            alignment: Alignment.centerLeft,
            opacity: board,
            m: m,
          ),
          _juzs(style, m, layout, present, juz),
          _line(
            ui.lerpDouble(
              m.pageApex + 310 * r * u,
              m.boardButton - 34 * u,
              open,
            )!,
            24,
            Text(
              open < .5
                  ? 'الجزء $juz من ${KhatmahMushaf.juzCount}'
                  : 'باقي ${KhatmahWords.pages(math.max(1, KhatmahMushaf.juzEnd(juz) - _upTo))}'
                        ' ويكتمل الجزء',
              style: style.sans(
                (open < .5 ? 13.5 : 15) * u,
                color: open < .5 ? style.faint : style.soft,
              ),
            ),
            opacity: present * (open * 2 - 1).abs(),
            m: m,
          ),
          _wide(
            buttonTop,
            58,
            KhatmahButton(
              unit: u,
              label: log > .5
                  ? change < 0
                        ? 'عدّل القراءة'
                        : 'سجّل القراءة'
                  : open > .5 && surah.isNotEmpty
                  ? 'أكمل من $surah'
                  : 'أكمل القراءة',
              onTap: log > .5
                  ? change == 0
                        ? null
                        : _save
                  : () => unawaited(_continue()),
            ),
            opacity: present,
            active: still && (_log.value == 0 || _log.value == 1),
            m: m,
          ),
          _line(
            apex + 214 * r * u,
            44 * math.max(r, .8),
            TextButton(
              onPressed: _startLogging,
              style: TextButton.styleFrom(
                shape: const StadiumBorder(),
                foregroundColor: style.accent,
                padding: EdgeInsets.symmetric(horizontal: 22 * u),
              ),
              child: Text(
                'سجّل ما قرأته',
                style: style.sans(15.5 * u, bold: true),
              ),
            ),
            opacity: asked,
            m: m,
          ),
          if (still && log > .5) _grip(m),
        ],
      ),
    );
  }

  List<Widget> _steps(
    KhatmahStyle style,
    _Metrics m,
    double top,
    double opacity,
    int change,
  ) {
    final u = m.u;
    Widget step(String label, KhatmahGlyph glyph, int by, double x) =>
        Positioned(
          left: m.size.width / 2 + x * u - 24 * u,
          top: top,
          child: IgnorePointer(
            ignoring: opacity < .5,
            child: Opacity(
              opacity: opacity,
              child: KhatmahStep(
                label: label,
                glyph: glyph,
                size: 48 * u,
                onStep: () => _reach(_logged + by.toDouble()),
              ),
            ),
          ),
        );
    final words = change == 0
        ? 'لا جديد'
        : change > 0
        ? KhatmahWords.pages(change)
        : 'أقل بـ${KhatmahWords.pagesAfterPreposition(-change)}';
    return [
      step('صفحة أقل', KhatmahGlyph.minus, -1, -84),
      step('صفحة أكثر', KhatmahGlyph.plus, 1, 84),
      Positioned(
        left: m.size.width / 2 - 56 * u,
        width: 112 * u,
        top: top + 10 * u,
        height: 28 * u,
        child: Opacity(
          opacity: opacity,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              words,
              style: style.sans(16 * u, bold: true, color: style.sky),
            ),
          ),
        ),
      ),
    ];
  }

  /// The bead under the finger, anywhere along the line.
  Widget _grip(_Metrics m) {
    final width = m.size.width;
    void start(double x) {
      final bead = _scene(m).bead(width).dx;
      _grab = (bead - x).abs() < 48 * m.u ? bead - x : 0;
      _run(_held, 1);
    }

    void move(double x) => _reach(_scene(m).readAt(x + _grab, width) * _pages);
    void end() {
      _run(_held, 0);
      _reach(_logged.toDouble());
    }

    return Positioned(
      left: 0,
      right: 0,
      top: m.pageApex - 34 * m.u,
      height: 108 * m.u,
      child: Semantics(
        slider: true,
        label: 'قرأت حتى صفحة',
        value: '$_logged',
        increasedValue: '${math.min(_logged + 1, _pages)}',
        decreasedValue: '${math.max(_logged - 1, 0)}',
        onIncrease: () => _reach(_logged + 1.0),
        onDecrease: () => _reach(_logged - 1.0),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onHorizontalDragDown: (d) => start(d.localPosition.dx),
          onHorizontalDragUpdate: (d) => move(d.localPosition.dx),
          onHorizontalDragEnd: (_) => end(),
          onHorizontalDragCancel: () => _run(_held, 0),
          onTapUp: (d) {
            _grab = 0;
            move(d.localPosition.dx);
            end();
          },
        ),
      ),
    );
  }

  Widget _juzs(
    KhatmahStyle style,
    _Metrics m,
    KhatmahJuzLayout layout,
    double present,
    int juz,
  ) {
    final painter = KhatmahJuzPainter(
      layout: layout,
      style: style,
      open: () =>
          Curves.easeInOut.transform(((_open.value - .26) / .74).clamp(0, 1)),
      fill: _fill,
      current: () => juz,
    );
    final picture = Positioned.fill(
      child: IgnorePointer(
        child: Opacity(
          opacity: present,
          child: CustomPaint(painter: painter),
        ),
      ),
    );
    final area = _open.value > .5
        ? layout.board
        : layout.strip.inflate(18 * m.u);
    return Stack(
      children: [
        picture,
        Positioned.fromRect(
          rect: area,
          child: Semantics(
            button: true,
            label: 'الأجزاء: الجزء $juz من ${KhatmahMushaf.juzCount}',
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              excludeFromSemantics: true,
              onTapUp: _root != _Root.page || _logging
                  ? null
                  : (d) {
                      if (_open.value < .5) return _setOpen(true);
                      final hit = layout.at(d.localPosition + area.topLeft);
                      if (hit != null) unawaited(_continue(_pageOf(hit)));
                    },
            ),
          ),
        ),
      ],
    );
  }

  /// A juz opens on its first page that is still to be read.
  int _pageOf(int juz) {
    final from = KhatmahMushaf.juzStart(juz), to = KhatmahMushaf.juzEnd(juz);
    final read = _active?.completedPages ?? const <int>{};
    for (var page = from; page <= to; page++) {
      if (!read.contains(page)) return page;
    }
    return from;
  }

  // ------------------------------------------------------------- complete

  Widget _complete(KhatmahStyle style, _Metrics m) {
    final o = _presence(_Root.complete);
    final u = m.u, apex = _apex(m), r = m.under(m.pageApex, 392);
    final over = m.over(m.pageApex, 346);
    double up(double design) => apex - (452 - design) * u * over;
    return Stack(
      children: [
        _line(
          up(200),
          94,
          Text('تقبّل الله منك', style: style.serif(62 * u, color: style.sky)),
          opacity: o,
          m: m,
        ),
        _line(
          up(304),
          28,
          Text(
            'ختمت القرآن في ${KhatmahWords.daysAfterPreposition(_took)}',
            style: style.sans(17 * u, color: style.sky.withValues(alpha: .9)),
          ),
          opacity: o,
          m: m,
        ),
        _line(
          apex + 48 * r * u,
          62 * r,
          Text(
            '$_pages',
            textScaler: TextScaler.noScaling,
            style: style.number(52 * u),
          ),
          opacity: o,
          m: m,
        ),
        _line(
          apex + 116 * r * u,
          26 * r,
          Text(
            'صفحة، ثلاثون جزءًا',
            style: style.sans(15.5 * u, color: style.soft),
          ),
          opacity: o,
          m: m,
        ),
        _wide(
          apex + 188 * r * u,
          58,
          KhatmahButton(
            label: 'ابدأ ختمة جديدة',
            unit: u,
            onTap: () {
              _active = null;
              _go(_Root.plan);
            },
          ),
          opacity: o,
          active: _root == _Root.complete,
          m: m,
        ),
      ],
    );
  }

  // --------------------------------------------------------------- header

  Widget _header(KhatmahStyle style, _Metrics m) => Positioned(
    top: m.header,
    left: m.edge - 2 * m.u,
    right: m.edge - 2 * m.u,
    height: 46 * m.u,
    child: AnimatedBuilder(
      animation: Listenable.merge([_log, _turn]),
      builder: (context, _) {
        final logging = _log.value > .5;
        final title = logging
            ? 'سجّل قراءتك'
            : _root == _Root.plan && _ready
            ? 'خطة الختمة'
            : 'الختمة';
        final size = 46 * m.u;
        Widget swap(Object key, Widget child) => AnimatedSwitcher(
          duration: Duration(milliseconds: _still ? 0 : 240),
          child: KeyedSubtree(key: ValueKey(key), child: child),
        );
        final hasMenu =
            _ready && !logging && (_active != null || _history.isNotEmpty);
        return Row(
          children: [
            KhatmahRound(
              label: logging ? 'إلغاء' : 'رجوع',
              size: size,
              onTap: _back,
              child: swap(
                logging,
                KhatmahIcon(
                  logging ? KhatmahGlyph.close : KhatmahGlyph.back,
                  color: style.sky,
                  size: 20 * m.u,
                ),
              ),
            ),
            Expanded(
              child: swap(
                title,
                Semantics(
                  header: true,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      title,
                      style: style.serif(21 * m.u, color: style.sky),
                    ),
                  ),
                ),
              ),
            ),
            IgnorePointer(
              ignoring: !hasMenu,
              child: ExcludeSemantics(
                excluding: !hasMenu,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 200),
                  opacity: hasMenu ? 1 : 0,
                  child: KhatmahRound(
                    label: 'ختماتي',
                    size: size,
                    onTap: () => unawaited(_menu()),
                    child: KhatmahIcon(
                      KhatmahGlyph.menu,
                      color: style.sky,
                      size: 20 * m.u,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// The design is 390 by 844. Everything keeps its proportion on other screens
/// and only the air between things gives way.
@immutable
class _Metrics {
  _Metrics(this.size, EdgeInsets padding)
    : u = math.max(.5, math.min(size.width / 390, size.height / 740)),
      _top = padding.top,
      bottom = size.height - math.max(padding.bottom - 6, 0);

  final Size size;

  /// Logical pixels per design unit.
  final double u;
  final double _top, bottom;

  late final double edge = math.max(22 * u, (size.width - 480 * u) / 2);
  late final double header = math.max(_top + 8 * u, 18 * u);
  late final double headerEnd = header + 46 * u;
  late final double pageApex = bottom * .5355;
  late final double planApex = bottom * .44;
  late final double boardApex = math.max(headerEnd + 26 * u, bottom * .1635);

  /// How much of the design's height is there under [apex], at most all.
  double under(double apex, double design) =>
      math.min(1.12, (bottom - apex) / (design * u));

  double over(double apex, double design) =>
      math.min(1, (apex - headerEnd - 6 * u) / ((design - 14) * u));

  late final double boardScale = math.min(1, bottom / (844 * u));
  late final double boardTitle = boardApex + 34 * u * boardScale;
  late final double boardButton = bottom - (58 + 30 * boardScale) * u;
  late final Rect board = () {
    final top = boardTitle + 70 * u * boardScale;
    final tile = math.min(61 * u, (boardButton - 46 * u - top - 50 * u) / 6);
    final width = math.min(346 * u, size.width - 2 * edge);
    return Rect.fromLTWH(
      (size.width - width) / 2,
      top,
      width,
      tile * 6 + 50 * u,
    );
  }();
}
