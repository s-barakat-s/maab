import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../adhkar_strand/data/mushaf_fonts.dart';
import '../../domain/adhkar_page_data.dart';
import '../../domain/arabic_text.dart';
import '../../domain/horizon_light.dart';
import '../../domain/horizon_motion.dart';
import '../../domain/horizon_scene.dart';
import '../../domain/horizon_reader_source.dart';
import '../controllers/horizon_controller.dart';
import '../painters/horizon_painter.dart';
import '../widgets/dua_card.dart';
import '../widgets/horizon_icons.dart';
import '../widgets/horizon_metrics.dart';
import '../widgets/horizon_parts.dart';
import '../widgets/horizon_theme.dart';
import '../widgets/wird_items.dart';
import 'duas_panel.dart';
import 'wird_editor_panel.dart';

/// The adhkar tab: four wirds under one horizon, the person's own wird, and
/// Hisn al-Muslim. The customise page and Hisn al-Muslim live inside it,
/// because they grow out of it.
class AdhkarHorizonPage extends StatefulWidget {
  const AdhkarHorizonPage({
    super.key,
    required this.dark,
    required this.progress,
    required this.onStart,
    required this.onStartCustom,
    required this.onSaveCustom,
    required this.duas,
    required this.sections,
    required this.onFavourite,
    this.initial,
    this.customs = const [],
    this.severalCustoms = false,
    this.onDeleteCustom,
    this.suggestions = const [],
    this.library = const [],
    this.favourites = const [],
    this.onShare,
    this.onListen,
    this.onCustomise,
    this.onNavBar,
    this.onReaderSource,
    this.navBarHeight = 96,
    this.duasTitle = 'حصن المسلم',
    this.duasSubtitle = 'أدعية وأذكار لكل موقف في يومك',
  });

  /// Usually `Theme.of(context).brightness == Brightness.dark`.
  final bool dark;

  /// Which of the four opens first. Null: by the time of day.
  final BasicWird? initial;
  final Map<BasicWird, WirdProgress> progress;

  /// Open the reader. The words of the page step aside until the future ends,
  /// so return the future of `Navigator.push`.
  final Future<void> Function(BasicWird wird) onStart;
  final Future<void> Function(CustomWird wird) onStartCustom;

  final List<CustomWird> customs;

  /// The approved design has one custom wird. True adds a "ورد جديد" card
  /// after the saved ones.
  final bool severalCustoms;

  /// `id` is null for a new wird: save it, then pass it back in [customs].
  final ValueChanged<CustomWird> onSaveCustom;
  final ValueChanged<CustomWird>? onDeleteCustom;

  /// Quick names on the customise page, and everything that can be picked.
  final List<DhikrChoice> suggestions, library;

  final List<DuaSection> sections;
  final List<Dua> duas;

  /// Ids of the favourite duas, the latest last.
  final List<String> favourites;
  final void Function(Dua dua, bool favourite) onFavourite;
  final ValueChanged<Dua>? onShare;

  /// The two round buttons. Null hides them.
  final ValueChanged<BasicWird>? onListen, onCustomise;

  /// Hide the app's navigation bar while one of the inner pages is open.
  final ValueChanged<bool>? onNavBar;
  final ValueChanged<HorizonReaderSource>? onReaderSource;

  /// Its height with its margin, without the safe area.
  final double navBarHeight;
  final String duasTitle, duasSubtitle;

  @override
  State<AdhkarHorizonPage> createState() => _AdhkarHorizonPageState();
}

const _createId = '+';

class _AdhkarHorizonPageState extends State<AdhkarHorizonPage>
    with TickerProviderStateMixin {
  static final _basics = [for (final b in BasicWird.values) b.name];
  static final _planets = [
    for (final b in BasicWird.values) b.planet,
    'custom',
  ];

  late final HorizonController c;
  final _scroll = ScrollController();
  final _editorKey = GlobalKey<WirdEditorPanelState>();
  final _duasKey = GlobalKey<DuasPanelState>();
  final _shaders = <ui.FragmentShader>[];

  /// Slow time for the breathing of the light.
  final _time = ValueNotifier<double>(0);
  Timer? _breath;
  final _watch = Stopwatch()..start();

  HorizonStage? _stage;
  HorizonMetrics? _metrics;
  WirdItemView? _view;
  bool _navBar = true, _searchDuas = false;

  /// Saved a moment ago, until it comes back in [AdhkarHorizonPage.customs].
  CustomWird? _pending;

  HorizonTheme get t => HorizonTheme.of(dark: widget.dark);

  @override
  void initState() {
    super.initState();
    final first = (widget.initial ?? BasicWird.at(DateTime.now())).name;
    c = HorizonController(
      vsync: this,
      page: PageState(
        basics: [first, ..._basics.where((x) => x != first)],
        open: first,
      ),
    );
    c.onScroll = (s) {
      if (_scroll.hasClients) _scroll.jumpTo(math.max(0, s));
    };
    c.addListener(_onMotion);
    MushafFonts.load().then((_) {
      if (mounted) setState(() {});
    });
    HorizonShader.load().then((_) {
      if (!mounted || !HorizonShader.ready) return;
      setState(
        () =>
            _shaders.addAll([HorizonShader.create()!, HorizonShader.create()!]),
      );
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    c.reduceMotion = MediaQuery.disableAnimationsOf(context);
    for (final e in _planets) {
      precacheImage(
        Planet.asset(e, dark: widget.dark),
        context,
        onError: (_, _) {},
      );
    }
    _breathe(TickerMode.valuesOf(context).enabled && !c.reduceMotion);
  }

  /// 24 quiet frames a second, only while the tab is on the screen.
  void _breathe(bool on) {
    if (!on) {
      _breath?.cancel();
      _breath = null;
      return;
    }
    _breath ??= Timer.periodic(const Duration(milliseconds: 42), (_) {
      if (!c.moving) _time.value = _watch.elapsedMicroseconds / 1e6;
    });
  }

  @override
  void didUpdateWidget(AdhkarHorizonPage old) {
    super.didUpdateWidget(old);
    if (identical(old.customs, widget.customs)) return;
    final had = {for (final w in old.customs) w.id};
    final has = [for (final w in widget.customs) w.id];
    final saving = _pending != null && _pending!.id == null;
    _pending = null;
    // A new wird came back with its id, or the open one was deleted.
    final added = saving
        ? has.where((id) => !had.contains(id)).firstOrNull
        : null;
    if (added == null && _ids.contains(c.open)) return;
    final next = added ?? (widget.customs.isEmpty ? _createId : _basics.first);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _stage == null) return;
      _show(next);
    });
    c.replace(
      PageState(
        basics: added == null && next != _createId ? _basics : c.page.basics,
        open: next,
        scroll: c.page.scroll,
      ),
    );
  }

  @override
  void dispose() {
    _breath?.cancel();
    _time.dispose();
    _scroll.dispose();
    for (final s in _shaders) {
      s.dispose();
    }
    c
      ..removeListener(_onMotion)
      ..dispose();
    super.dispose();
  }

  void _onMotion() {
    _time.value = _watch.elapsedMicroseconds / 1e6;
    final show =
        !c.leavingForReader &&
        (c.panel == HorizonPanel.none || (!c.entering && c.openness < .6));
    if (show != _navBar) {
      _navBar = show;
      widget.onNavBar?.call(show);
    }
  }

  // --- entries --------------------------------------------------------------
  List<String> get _customIds => [
    for (final w in widget.customs) w.id!,
    if (widget.customs.isEmpty || widget.severalCustoms) _createId,
  ];
  List<String> get _ids => [..._basics, ..._customIds];

  CustomWird? _custom(String id) {
    if (_pending != null && (_pending!.id ?? _createId) == id) return _pending;
    return widget.customs.where((w) => w.id == id).firstOrNull;
  }

  WirdEntry _entry(String id) {
    final basic = BasicWird.values.where((b) => b.name == id).firstOrNull;
    if (basic != null) {
      final p = widget.progress[basic] ?? const WirdProgress();
      return WirdEntry(
        id: id,
        title: basic.title,
        planet: basic.planet,
        basic: true,
        done: p.done,
        count: p.done
            ? 'تم اليوم'
            : p.started
            ? '${p.read}/${p.total}'
            : ArabicText.adhkar(p.total),
        progress: p.done
            ? 'أتممتها اليوم'
            : p.started
            ? 'قرأت ${p.read} من ${p.total}'
            : ArabicText.adhkar(p.total),
        action: p.started ? 'أكمل الورد' : 'ابدأ الورد',
        onStart: () => _start(() => widget.onStart(basic)),
        onListen: widget.onListen == null
            ? null
            : () => widget.onListen!(basic),
        onCustomise: widget.onCustomise == null
            ? null
            : () => widget.onCustomise!(basic),
      );
    }
    final w = _custom(id);
    if (w == null) {
      final another = widget.customs.isNotEmpty;
      return WirdEntry(
        id: id,
        title: another ? 'ورد جديد' : 'ورد خاص بك',
        planet: 'custom',
        basic: false,
        create: true,
        count: 'خصّصه بأذكارك وعددها',
        progress: 'خصّصه بأذكارك وعددها',
        action: 'خصّص وردك',
        onStart: () => c.enter(HorizonPanel.editor),
      );
    }
    final p = w.progress;
    final words = p.done
        ? 'أتممته اليوم'
        : p.started
        ? 'قرأت ${p.read} من ${p.total}'
        : ArabicText.adhkar(w.adhkar.length);
    return WirdEntry(
      id: id,
      title: w.name,
      planet: 'custom',
      basic: false,
      done: p.done,
      count: words,
      progress: words,
      action: p.started ? 'أكمل الورد' : 'ابدأ الورد',
      onStart: () => _start(() => widget.onStartCustom(w)),
      onEdit: () => c.enter(HorizonPanel.editor),
    );
  }

  Future<void> _start(Future<void> Function() open) async {
    HapticFeedback.lightImpact();
    final metrics = _metrics;
    final stage = _stage;
    final box = context.findRenderObject();
    if (!c.reduceMotion &&
        metrics != null &&
        stage != null &&
        box is RenderBox) {
      final frames = _frames(stage, HorizonLights.of(dark: widget.dark));
      final frame = frames.reduce((a, b) => a.opacity >= b.opacity ? a : b);
      widget.onReaderSource?.call(
        HorizonReaderSource(
          frame: frame,
          designSize: metrics.size,
          viewport: box.localToGlobal(Offset.zero) & box.size,
          dark: widget.dark,
          time: _time.value + 4,
        ),
      );
    }
    c.stepAside(away: true);
    try {
      await open();
    } finally {
      if (mounted) c.stepAside(away: false);
    }
  }

  void _choose(String id) {
    if (c.busy || id == c.open) return;
    HapticFeedback.selectionClick();
    final stage = _stage!;
    c.choose(
      stage.opened(id),
      scroll: _scroll.hasClients ? _scroll.offset : 0,
      walk: stage.isBasic(id) && stage.isBasic(c.open),
    );
  }

  /// Shows [id] opened, without a transition.
  void _show(String id) {
    final p = _stage!.opened(id);
    c.replace(p);
    // The page may be longer now: scroll after it was laid out.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) {
        _scroll.jumpTo(p.scroll.clamp(0, _scroll.position.maxScrollExtent));
      }
    });
  }

  void _saveCustom(CustomWird w) {
    setState(() => _pending = w);
    c.leave();
    widget.onSaveCustom(w);
  }

  void _openDuas({bool search = false}) {
    _searchDuas = search;
    c.enter(HorizonPanel.duas);
  }

  void _back() {
    if (!c.entering) return;
    switch (c.panel) {
      case HorizonPanel.editor:
        _editorKey.currentState?.back();
      case HorizonPanel.duas:
        _duasKey.currentState?.back();
      case HorizonPanel.none:
    }
  }

  // --- picture ----------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        type: MaterialType.transparency,
        child: ListenableBuilder(
          listenable: c,
          builder: (context, child) => PopScope(
            canPop:
                !TickerMode.valuesOf(context).enabled ||
                c.panel == HorizonPanel.none,
            onPopInvokedWithResult: (popped, _) {
              if (!popped && TickerMode.valuesOf(context).enabled) _back();
            },
            child: child!,
          ),
          child: LayoutBuilder(
            builder: (context, box) {
              // Designed at 390 wide; the whole page scales with the phone. The
              // keyboard must not change the scale, so the screen decides.
              final k = math.min(
                media.size.width / 390,
                media.size.height / 800,
              );
              final m = HorizonMetrics(
                Size(box.maxWidth / k, box.maxHeight / k),
                top: media.padding.top / k,
                bottom:
                    math.max(media.viewPadding.bottom, media.padding.bottom) /
                    k,
                keyboard: media.viewInsets.bottom / k,
              );
              return MediaQuery.withNoTextScaling(
                child: DefaultTextStyle(
                  style: t.sans(15),
                  child: ClipRect(
                    // IndexedStack supplies loose constraints. Without a tight
                    // viewport FittedBox keeps the 390-unit design size on
                    // wider phones, leaving an uncovered strip beside it.
                    child: SizedBox.expand(
                      child: FittedBox(
                        fit: BoxFit.fill,
                        child: SizedBox.fromSize(
                          size: m.size,
                          child: _page(m, media.devicePixelRatio * k),
                        ),
                      ),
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

  Widget _page(HorizonMetrics m, double pixels) {
    _metrics = m;
    final lights = HorizonLights.of(dark: widget.dark);
    final nav = widget.navBarHeight + m.bottom;
    final stage = _stage = HorizonStage(
      basics: _basics,
      customs: _customIds,
      lights: {
        BasicWird.morning.name: lights.morning,
        BasicWird.evening.name: lights.evening,
        BasicWird.afterPrayer.name: lights.afterPrayer,
        BasicWird.sleep.name: lights.sleep,
        for (final id in _customIds) id: lights.custom,
      },
      width: m.width,
      height: m.height,
      bottom: nav + 68,
      dark: widget.dark,
    );
    if (_view == null || _view!.theme != t || _view!.width != m.width) {
      _view = WirdItemView(theme: t, width: m.width);
    }
    return Stack(
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: AnimatedBuilder(
              animation: Listenable.merge([c, _scroll, _time]),
              builder: (context, _) => CustomPaint(
                painter: HorizonPainter(
                  frames: _frames(stage, lights),
                  shaders: _shaders,
                  day: widget.dark ? 0 : 1,
                  time: _time.value + 4,
                  pixels: pixels,
                ),
              ),
            ),
          ),
        ),
        AnimatedBuilder(
          animation: Listenable.merge([c, _scroll]),
          builder: (context, _) => _content(stage, lights, m, nav),
        ),
      ],
    );
  }

  HorizonScene _scene(HorizonStage stage) {
    final next = c.next;
    if (next == null) {
      return stage.rest(
        c.page.scrolled(_scroll.hasClients ? _scroll.offset : c.page.scroll),
      );
    }
    return c.walking
        ? stage.walk(c.page, next, c.elapsed)
        : stage.place(c.page, next, c.elapsed);
  }

  /// How far the line has risen into the header of the inner page.
  double _risen() => switch (c.panel) {
    HorizonPanel.duas => Horizon.spring(c.openness * Horizon.duasIn, 1.12),
    _ => Horizon.spring(c.openness * Horizon.editorIn, 1.1),
  };

  List<HorizonFrame> _frames(HorizonStage stage, HorizonLights lights) {
    final scene = _scene(stage), u = c.openness;
    if (u <= 0) return scene.frames;
    final to = c.panel == HorizonPanel.duas ? lights.duas : lights.custom;
    return [stage.rise(scene.line, stage.lights[c.open]!, to, u, _risen())];
  }

  /// Colour of the words on the sky: 1 dark on a pale sky, 0 light on a deep one.
  double _softness(HorizonStage stage, HorizonLights lights) {
    var s = stage.lights[c.page.open]!.soft;
    if (c.next case final next?) {
      s = Horizon.lerp(
        s,
        stage.lights[next.open]!.soft,
        Horizon.smooth(.2, 1, c.elapsed),
      );
    }
    if (c.panel == HorizonPanel.none) return s;
    final to = c.panel == HorizonPanel.duas
        ? lights.duas.soft
        : lights.custom.soft;
    return Horizon.lerp(s, to, Horizon.smooth(.2, .8, c.openness));
  }

  Widget _content(
    HorizonStage stage,
    HorizonLights lights,
    HorizonMetrics m,
    double nav,
  ) {
    final u = c.openness,
        inner = c.panel == HorizonPanel.duas
            ? Horizon.duasIn
            : Horizon.editorIn;
    final x = u * inner;
    final away = u <= 0
        ? 1.0
        : 1 - Horizon.clamp01(x / (c.entering ? .3 : .55));
    final presence = away * c.presence;
    final scene = _scene(stage);
    final soft = _softness(stage, lights);
    final height = c.next == null
        ? stage.layout(c.page).height
        : math.max(stage.layout(c.page).height, stage.layout(c.next!).height);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value:
          (widget.dark || soft < .5
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark)
              .copyWith(statusBarColor: const Color(0x00000000)),
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              ignoring: u > 0,
              child: ExcludeSemantics(
                excluding: u > 0,
                child: ScrollConfiguration(
                  behavior: const ScrollBehavior().copyWith(
                    overscroll: false,
                    scrollbars: false,
                  ),
                  child: SingleChildScrollView(
                    controller: _scroll,
                    physics: c.moving
                        ? const NeverScrollableScrollPhysics()
                        : const ClampingScrollPhysics(),
                    child: SizedBox(
                      height: math.max(height, m.height),
                      child: _Pinned(
                        scroll: _scroll,
                        height: m.height,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            ..._pieces(stage, scene, m, presence, soft, nav),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (c.panel == HorizonPanel.editor)
            Positioned.fill(child: _editor(scene, m)),
          if (c.panel == HorizonPanel.duas)
            Positioned.fill(child: _duas(scene, m)),
        ],
      ),
    );
  }

  List<Widget> _pieces(
    HorizonStage stage,
    HorizonScene scene,
    HorizonMetrics m,
    double presence,
    double soft,
    double nav,
  ) {
    final onCard = c.panel == HorizonPanel.duas && c.openness > 0;
    final header = _entry(scene.header);
    final entries = [for (final id in _ids) _entry(id)];
    // The open name leaves with the title of the customise page.
    final named = c.panel == HorizonPanel.editor && c.openness > 0
        ? c.open
        : null;
    return [
      if (scene.titleY > -40)
        Positioned(
          key: const ValueKey('title'),
          right: 18,
          top: scene.titleY,
          child: Opacity(
            opacity: presence,
            child: Semantics(
              header: true,
              child: Text('الأذكار', style: t.serif(24, color: t.onSky(soft))),
            ),
          ),
        ),
      for (final e in entries)
        if (scene.items[e.id] case final look?)
          ..._view!.build(
            e,
            e.id == named
                ? ItemLook(
                    look.y,
                    look.open,
                    name: 0,
                    progress: look.progress,
                    actions: look.actions,
                    planet: 0,
                    count: 0,
                  )
                : look,
            height: m.height,
            presence: presence,
            onOpen: () => _choose(e.id),
            action: e.basic && scene.label != null
                ? _entry(scene.label!).action
                : null,
            actionOpacity: _sameWord(scene) ? 1 : scene.labelOpacity,
          ),
      Positioned(
        key: const ValueKey('duas'),
        left: 28,
        right: 28,
        top: scene.duasY,
        height: Horizon.duasCard,
        child: Faded(onCard ? 0 : presence, child: _duasCard()),
      ),
      if (scene.headerOpacity > .002)
        Positioned(
          key: const ValueKey('header'),
          left: 24,
          right: 24,
          top: 104,
          height: 50,
          child: Faded(
            scene.headerOpacity * presence,
            child: Transform.translate(
              offset: Offset(0, 10 * (1 - scene.headerOpacity)),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      header.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.serif(23),
                    ),
                  ),
                  const SizedBox(width: 12),
                  PrimaryButton(
                    theme: t,
                    label: header.action,
                    height: 40,
                    size: 14,
                    onTap: header.onStart ?? () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      // The page goes quiet under the navigation bar.
      Positioned(
        key: const ValueKey('fade'),
        left: 0,
        right: 0,
        bottom: 0,
        child: Opacity(
          opacity: presence,
          child: EdgeFade(color: t.ground, height: nav + 40, solid: .62),
        ),
      ),
    ];
  }

  bool _sameWord(HorizonScene scene) =>
      scene.label == null ||
      c.next == null ||
      _entry(c.page.open).action == _entry(c.next!.open).action;

  Widget _duasCard() => HorizonTap(
    onTap: _openDuas,
    sink: .012,
    label: widget.duasTitle,
    child: DuasCardGround(
      theme: t,
      child: Stack(
        children: [
          Positioned(
            right: 20,
            top: 18,
            child: Text(widget.duasTitle, style: t.serif(22, height: 1.4)),
          ),
          Positioned(
            right: 20,
            top: 52,
            child: Text(
              widget.duasSubtitle,
              style: t.sans(13.5, color: t.soft),
            ),
          ),
          Positioned(
            left: 14,
            right: 14,
            bottom: 14,
            height: 50,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _openDuas(search: true),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                decoration: BoxDecoration(
                  color: t.field,
                  borderRadius: BorderRadius.circular(25),
                ),
                child: Row(
                  children: [
                    HorizonIcon(
                      HorizonGlyph.search,
                      color: t.soft,
                      size: 19,
                      stroke: 1.9,
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(
                        'ابحث عن ذكر أو موقف',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.sans(14.5, color: t.soft),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _editor(HorizonScene scene, HorizonMetrics m) {
    final wird = c.entering ? _custom(c.open) : (_custom(c.open) ?? _pending);
    final look = scene.items[c.open]!;
    final title = _entry(c.open).title;
    return WirdEditorPanel(
      key: _editorKey,
      c: c,
      theme: t,
      metrics: m,
      wird: wird,
      pageTitle: title,
      pageTitleY: math.max(121, look.y + Horizon.sky + 81 + look.shift),
      pageTitleScale: _view!.openScale(title),
      suggestions: widget.suggestions,
      library: widget.library,
      onSave: _saveCustom,
      onDelete: wird == null || widget.onDeleteCustom == null
          ? null
          : () {
              c.leave();
              widget.onDeleteCustom!(wird);
            },
      onLeave: c.leave,
    );
  }

  Widget _duas(HorizonScene scene, HorizonMetrics m) => DuasPanel(
    key: _duasKey,
    c: c,
    theme: t,
    metrics: m,
    title: widget.duasTitle,
    subtitle: widget.duasSubtitle,
    cardY: scene.duasY,
    sections: widget.sections,
    duas: widget.duas,
    favourites: widget.favourites,
    basics: [for (final id in _basics) _entry(id)],
    searchFirst: _searchDuas,
    onFavourite: widget.onFavourite,
    onShare: widget.onShare,
    onBasic: (id) {
      _show(id);
      c.leave();
    },
    onLeave: c.leave,
  );
}

/// Keeps its child still while the list around it scrolls: the page decides
/// itself where everything is for each offset.
class _Pinned extends StatelessWidget {
  const _Pinned({
    required this.scroll,
    required this.height,
    required this.child,
  });

  final ScrollController scroll;
  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: Transform.translate(
      offset: Offset(0, scroll.hasClients ? scroll.offset : 0),
      child: SizedBox(height: height, width: double.infinity, child: child),
    ),
  );
}
