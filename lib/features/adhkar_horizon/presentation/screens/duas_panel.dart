import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/adhkar_page_data.dart';
import '../../domain/arabic_text.dart';
import '../../domain/horizon_motion.dart';
import '../controllers/horizon_controller.dart';
import '../widgets/dua_card.dart';
import '../widgets/horizon_icons.dart';
import '../widgets/horizon_metrics.dart';
import '../widgets/horizon_parts.dart';
import '../widgets/horizon_theme.dart';
import '../widgets/wird_items.dart';

/// حصن المسلم: every other dhikr and dua, by section or by search.
class DuasPanel extends StatefulWidget {
  const DuasPanel({
    super.key,
    required this.c,
    required this.theme,
    required this.metrics,
    required this.title,
    required this.subtitle,
    required this.cardY,
    required this.sections,
    required this.duas,
    required this.favourites,
    required this.basics,
    required this.searchFirst,
    required this.onFavourite,
    required this.onShare,
    required this.onBasic,
    required this.onLeave,
  });

  final HorizonController c;
  final HorizonTheme theme;
  final HorizonMetrics metrics;
  final String title, subtitle;

  /// Top of the card on the page this panel grows out of.
  final double cardY;
  final List<DuaSection> sections;
  final List<Dua> duas;

  /// Ids, the latest last.
  final List<String> favourites;

  /// Searching for one of these leads back to its own wird.
  final List<WirdEntry> basics;

  /// The person tapped the search field of the card.
  final bool searchFirst;
  final void Function(Dua dua, bool favourite) onFavourite;
  final ValueChanged<Dua>? onShare;
  final ValueChanged<String> onBasic;
  final VoidCallback onLeave;

  @override
  State<DuasPanel> createState() => DuasPanelState();
}

const _all = 'الكل', _kept = 'المفضلة';

class DuasPanelState extends State<DuasPanel> {
  final _query = TextEditingController();
  final _focus = FocusNode();
  final _chips = ScrollController();
  final _list = ScrollController();
  final _chipKeys = <String, GlobalKey>{};
  final _counts = <String, int>{};

  /// The chosen section, and the one in the list: the old list fades first.
  String _chip = _all, _section = _all;
  String? _open;

  /// When the list last changed; the first time it comes with the page.
  double? _changedAt;

  /// The favourites as they were when their section was opened, so that one
  /// that is taken out by mistake can be put back.
  List<String> _keptThen = const [];

  late List<(Dua, String)> _index = _indexed();
  Map<String, String> get _planets => {
    for (final s in widget.sections) s.name: s.planet,
  };

  List<(Dua, String)> _indexed() => [
    for (final d in widget.duas)
      (d, ArabicText.plain('${d.title} ${d.section} ${d.text}')),
  ];

  HorizonController get c => widget.c;

  /// What the list was searched for. It outlives the field on the way out.
  String _words = '';
  bool get _searching => _words.trim().isNotEmpty;

  /// The old list is fading out.
  bool _out = false;
  double _outAt = 0;
  int _swaps = 0;

  /// Room for the sections (0) or for the number of results (1).
  bool _narrow = false;
  double _narrowAt = -10, _narrowFrom = 0;
  double get _narrowed => Horizon.lerp(
    _narrowFrom,
    _narrow ? 1 : 0,
    c.reduceMotion ? 1 : Horizon.spring(c.now - _narrowAt, .4),
  );

  @override
  void initState() {
    super.initState();
    _focus.addListener(_settle);
    if (widget.searchFirst) {
      Future<void>.delayed(const Duration(milliseconds: 900), () {
        if (mounted && c.entering) _focus.requestFocus();
      });
    }
  }

  @override
  void didUpdateWidget(DuasPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.duas, widget.duas)) _index = _indexed();
  }

  @override
  void dispose() {
    _query.dispose();
    _focus.dispose();
    _chips.dispose();
    _list.dispose();
    super.dispose();
  }

  /// The sections make room while the person searches.
  void _settle() {
    if (!mounted || !c.entering) return;
    final narrow = _focus.hasFocus || _query.text.trim().isNotEmpty;
    if (narrow == _narrow) return;
    setState(() {
      _narrowFrom = _narrowed;
      _narrow = narrow;
      _narrowAt = c.now;
    });
    c.run(.5);
  }

  void back() {
    if (_query.text.isNotEmpty || _focus.hasFocus) {
      _focus.unfocus();
      _query.clear();
      _onQuery('');
    } else {
      leave();
    }
  }

  void leave() {
    widget.onLeave();
    _query.clear();
    _focus.unfocus();
  }

  void _onQuery(String q) {
    _settle();
    if (_out || q.trim().isEmpty != _words.trim().isEmpty) {
      _swap(() => _words = _query.text);
    } else {
      // Every further letter only narrows the same list.
      if (_list.hasClients) _list.jumpTo(0);
      setState(() {
        _words = q;
        _open = null;
      });
    }
  }

  void _swap(VoidCallback apply) {
    final turn = ++_swaps;
    if (c.reduceMotion) {
      apply();
      return _relist();
    }
    setState(() {
      if (!_out) _outAt = c.now;
      _out = true;
    });
    c.run(.2);
    Future<void>.delayed(const Duration(milliseconds: 150), () {
      if (!mounted || turn != _swaps) return;
      _out = false;
      apply();
      _relist();
    });
  }

  void _relist() {
    if (_list.hasClients) _list.jumpTo(0);
    setState(() {
      _open = null;
      _changedAt = c.now;
    });
    c.run(Horizon.list + .3);
  }

  void _choose(String section) {
    if (section == _chip) return;
    HapticFeedback.selectionClick();
    _chip = section;
    _swap(() {
      _section = section;
      if (section == _kept) _keptThen = widget.favourites.reversed.toList();
    });
    final chip = _chipKeys[section]?.currentContext;
    if (chip != null) {
      Scrollable.ensureVisible(
        chip,
        alignment: .5,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    }
  }

  List<Dua> _shown() {
    if (_searching) {
      final q = ArabicText.plain(_words);
      final hits = [
        for (final (d, text) in _index)
          if (ArabicText.matches(text, q)) d,
      ];
      // A match in the title comes first.
      bool named(Dua d) => ArabicText.matches(ArabicText.plain(d.title), q);
      return [...hits.where(named), ...hits.where((d) => !named(d))];
    }
    if (_section == _all) return widget.duas;
    if (_section == _kept) {
      final by = {for (final d in widget.duas) d.id: d};
      return [for (final id in _keptThen) ?by[id]];
    }
    return [
      for (final d in widget.duas)
        if (d.section == _section) d,
    ];
  }

  List<WirdEntry> _basicHits() {
    if (!_searching) return const [];
    final q = ArabicText.plain(_words);
    return [
      for (final b in widget.basics)
        if (ArabicText.matches(ArabicText.plain(b.title), q)) b,
    ];
  }

  @override
  Widget build(BuildContext context) =>
      AnimatedBuilder(animation: c, builder: _build);

  Widget _build(BuildContext context, Widget? _) {
    final t = widget.theme, m = widget.metrics;
    final u = c.openness, x = u * Horizon.duasIn, e = Horizon.spring(x, 1.12);
    final y0 = widget.cardY;
    double mix(double a, double b) => Horizon.lerp(a, b, e);
    final fieldY = mix(y0 + 100, 160), shift = fieldY - 160;
    final narrow = _narrowed;
    final leaving = !c.entering;

    // The title grows out of the card and walks to the middle.
    final titleStyle = t.serif(24, height: 1.5);
    final titleWidth = _titleWidth ??= _measure(widget.title, titleStyle);
    final titleX = mix(m.width - 48 - titleWidth * .917 / 2, m.width / 2);
    final titleY = mix(y0 + 33, 121);

    final duas = _shown(), basics = _basicHits();
    final top = Horizon.lerp(286, 266, narrow);
    final going = _out ? 1 - Horizon.clamp01((c.now - _outAt) / .15) : 1.0;
    double seen(int i) => going * _arrived(i, u, x, leaving);

    Widget item(BuildContext context, int i) {
      final a = seen(math.min(i, 7));
      final Widget card;
      if (i < basics.length) {
        card = _BasicHit(
          theme: t,
          entry: basics[i],
          query: _words,
          onTap: () {
            widget.onBasic(basics[i].id);
            _query.clear();
            _focus.unfocus();
          },
        );
      } else {
        final d = duas[i - basics.length];
        card = DuaCard(
          key: ValueKey(d.id),
          theme: t,
          dua: d,
          planet: d.planet ?? _planets[d.section] ?? 'prayer',
          open: _open == d.id,
          favourite: widget.favourites.contains(d.id),
          query: _searching ? _words : '',
          counted: _counts[d.id] ?? 0,
          onOpen: () {
            _focus.unfocus();
            setState(() => _open = _open == d.id ? null : d.id);
          },
          onCount: (n) => setState(() => _counts[d.id] = n),
          onFavourite: () {
            HapticFeedback.selectionClick();
            widget.onFavourite(d, !widget.favourites.contains(d.id));
          },
          onShare: widget.onShare == null ? null : () => widget.onShare!(d),
        );
      }
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: a >= 1
            ? card
            : Faded(
                a,
                child: Transform.translate(
                  offset: Offset(0, u < 1 ? 0 : 18 * (1 - a)),
                  child: card,
                ),
              ),
      );
    }

    final nothing = duas.isEmpty && basics.isEmpty;
    final corner = Horizon.out(.34, .85, x);

    return Stack(
      children: [
        // The card itself, growing into the page.
        if (u < 1)
          Positioned(
            key: const ValueKey('card'),
            left: mix(28, 0),
            right: mix(28, 0),
            top: mix(y0, 86),
            height: mix(Horizon.duasCard, m.height - 86),
            child: IgnorePointer(
              child: Opacity(
                opacity: 1 - Horizon.smooth(.05, .75, x),
                child: DuasCardGround(theme: t, radius: mix(26, 34)),
              ),
            ),
          ),
        if (x < .16)
          Positioned(
            key: const ValueKey('subtitle'),
            right: 48,
            top: y0 + 52,
            child: Opacity(
              opacity: 1 - Horizon.clamp01(x / .16),
              child: Text(widget.subtitle, style: t.sans(13.5, color: t.soft)),
            ),
          ),
        Positioned(
          key: const ValueKey('list'),
          left: 0,
          right: 0,
          top: top - 10,
          bottom: 0,
          child: Transform.translate(
            offset: Offset(0, shift),
            child: TopFade(
              scroll: _list,
              height: 12,
              child: nothing
                  ? Faded(
                      seen(0),
                      child: _Empty(
                        theme: t,
                        kept: _section == _kept && !_searching,
                        pending:
                            widget.duas.isEmpty &&
                            !_searching &&
                            _section != _kept,
                      ),
                    )
                  : ListView.builder(
                      controller: _list,
                      padding: EdgeInsets.fromLTRB(
                        20,
                        10,
                        20,
                        math.max(70 + m.bottom, m.keyboard + 24),
                      ),
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      itemCount: basics.length + duas.length,
                      itemBuilder: item,
                    ),
            ),
          ),
        ),
        Positioned(
          key: const ValueKey('fade'),
          left: 0,
          right: 0,
          bottom: 0,
          child: Opacity(
            opacity: Horizon.smooth(.4, 1, u),
            child: EdgeFade(color: t.ground, height: 74 + m.bottom, solid: .8),
          ),
        ),
        Positioned(
          key: const ValueKey('sections'),
          left: 0,
          right: 0,
          top: 230 + shift,
          height: 38,
          child: Faded(
            (leaving ? Horizon.smooth(.3, .85, u) : Horizon.out(.20, .72, x)) *
                (1 - narrow),
            child: _chipRow(t),
          ),
        ),
        if (_searching && !nothing)
          Positioned(
            key: const ValueKey('results'),
            right: 24,
            top: 236 + shift,
            child: Opacity(
              opacity: seen(0),
              child: Text.rich(
                numbers(
                  ArabicText.results(duas.length + basics.length),
                  t,
                  13.5,
                  t.faint,
                ),
              ),
            ),
          ),
        // Keyed: the field must stay the same one while its neighbours come and
        // go, or the keyboard would close.
        Positioned(
          key: const ValueKey('search'),
          left: mix(42, 20),
          right: mix(42, 20),
          top: fieldY,
          child: IgnorePointer(
            ignoring: u < .6,
            child: HorizonSearch(
              theme: t,
              controller: _query,
              focus: _focus,
              hint: 'ابحث عن ذكر أو موقف',
              height: mix(50, 54),
              onChanged: _onQuery,
            ),
          ),
        ),
        Positioned(
          key: const ValueKey('title'),
          left: titleX - titleWidth / 2,
          top: titleY - 18,
          child: IgnorePointer(
            child: Transform.scale(
              scale: mix(.917, 1),
              child: Text(
                widget.title,
                maxLines: 1,
                softWrap: false,
                style: titleStyle,
              ),
            ),
          ),
        ),
        Positioned(
          key: const ValueKey('back'),
          top: 100,
          right: 20,
          child: Faded(
            corner,
            child: RoundButton(
              theme: t,
              glyph: HorizonGlyph.back,
              label: 'رجوع',
              size: 42,
              icon: 20,
              stroke: 2,
              onTap: leave,
            ),
          ),
        ),
      ],
    );
  }

  /// How far card [i] of a new list has come in.
  double _arrived(int i, double u, double x, bool leaving) {
    if (leaving) return Horizon.smooth(.3, .85, u);
    final since = _changedAt;
    if (since != null && c.now - since < Horizon.list) {
      return Horizon.out(.06 * i, .42 + .06 * i, c.now - since);
    }
    return Horizon.out(.24 + .07 * i, .80 + .07 * i, x);
  }

  double? _titleWidth;

  static double _measure(String s, TextStyle style) {
    final p = TextPainter(
      text: TextSpan(text: s, style: style),
      textDirection: TextDirection.rtl,
    )..layout();
    final w = p.width;
    p.dispose();
    return w;
  }

  Widget _chipRow(HorizonTheme t) => SingleChildScrollView(
    controller: _chips,
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Row(
      children: [
        for (final name in [
          _all,
          for (final s in widget.sections) s.name,
          _kept,
        ]) ...[
          if (name != _all) const SizedBox(width: 8),
          _SectionChip(
            key: _chipKeys[name] ??= GlobalKey(),
            theme: t,
            label: name,
            glyph: name == _kept ? HorizonGlyph.bookmark : null,
            selected: _chip == name,
            onTap: () => _choose(name),
          ),
        ],
      ],
    ),
  );
}

class _SectionChip extends StatelessWidget {
  const _SectionChip({
    super.key,
    required this.theme,
    required this.label,
    required this.selected,
    required this.onTap,
    this.glyph,
  });

  final HorizonTheme theme;
  final String label;
  final HorizonGlyph? glyph;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? theme.onPrimary : theme.soft;
    return HorizonTap(
      onTap: onTap,
      label: label,
      selected: selected,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 17),
        decoration: BoxDecoration(
          color: selected ? theme.primary.last : theme.fill,
          borderRadius: BorderRadius.circular(19),
        ),
        child: Row(
          children: [
            if (glyph != null) ...[
              HorizonIcon(
                glyph!,
                color: color,
                size: 16,
                stroke: 2,
                filled: selected,
              ),
              const SizedBox(width: 7),
            ],
            Text(label, style: theme.sans(14, color: color)),
          ],
        ),
      ),
    );
  }
}

/// Searching for "الصباح" here should not be a dead end.
class _BasicHit extends StatelessWidget {
  const _BasicHit({
    required this.theme,
    required this.entry,
    required this.query,
    required this.onTap,
  });

  final HorizonTheme theme;
  final WirdEntry entry;
  final String query;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => HorizonTap(
    onTap: onTap,
    sink: .015,
    label: '${entry.title}، ${entry.count}',
    child: Container(
      height: 82,
      decoration: duaCardDecoration(theme, 0),
      padding: const EdgeInsets.only(right: 9, left: 20),
      child: Row(
        children: [
          Planet(entry.planet, dark: theme.dark),
          const SizedBox(width: 5),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(matchSpan(entry.title, query, theme)),
                Text.rich(numbers(entry.count, theme, 13.5, theme.faint)),
              ],
            ),
          ),
          Transform.flip(
            flipX: true,
            child: HorizonIcon(
              HorizonGlyph.back,
              color: theme.faint,
              size: 17,
              stroke: 2,
            ),
          ),
        ],
      ),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.theme, required this.kept, this.pending = false});

  final HorizonTheme theme;
  final bool kept;
  final bool pending;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(44, 74, 44, 0),
    child: Column(
      children: [
        HorizonIcon(
          kept ? HorizonGlyph.bookmark : HorizonGlyph.search,
          color: theme.faint,
          size: 30,
          stroke: 1.5,
        ),
        const SizedBox(height: 14),
        Text(
          pending
              ? 'المحتوى قيد الإعداد'
              : kept
              ? 'لا توجد أذكار في المفضلة'
              : 'لم نجد ذكرًا بهذا الاسم',
          style: theme.serif(20),
        ),
        const SizedBox(height: 6),
        Text(
          pending
              ? 'ستظهر الأدعية والأذكار هنا عند إضافة المحتوى المعتمد.'
              : kept
              ? 'افتح أي ذكر واختر «أضف للمفضلة» ليظهر هنا.'
              : 'جرّب كلمة أخرى، مثل: السفر أو الطعام.',
          textAlign: TextAlign.center,
          style: theme.sans(14.5, color: theme.soft, height: 1.6),
        ),
      ],
    ),
  );
}
