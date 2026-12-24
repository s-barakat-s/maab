import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/adhkar_page_data.dart';
import '../../domain/arabic_text.dart';
import '../../domain/horizon_motion.dart';
import '../controllers/horizon_controller.dart';
import '../widgets/horizon_icons.dart';
import '../widgets/horizon_metrics.dart';
import '../widgets/horizon_parts.dart';
import '../widgets/horizon_theme.dart';
import '../widgets/picker_sheet.dart';

/// Name a wird, choose or write its adhkar, set the counts and the order.
class WirdEditorPanel extends StatefulWidget {
  const WirdEditorPanel({
    super.key,
    required this.c,
    required this.theme,
    required this.metrics,
    required this.wird,
    required this.pageTitle,
    required this.pageTitleY,
    required this.pageTitleScale,
    required this.suggestions,
    required this.library,
    required this.onSave,
    required this.onDelete,
    required this.onLeave,
  });

  final HorizonController c;
  final HorizonTheme theme;
  final HorizonMetrics metrics;

  /// Null: a new wird.
  final CustomWird? wird;

  /// The big title of the page and where it is: it becomes this page's title.
  final String pageTitle;
  final double pageTitleY, pageTitleScale;
  final List<DhikrChoice> suggestions, library;
  final ValueChanged<CustomWird> onSave;
  final VoidCallback? onDelete;
  final VoidCallback onLeave;

  @override
  State<WirdEditorPanel> createState() => WirdEditorPanelState();
}

class _Draft {
  _Draft(CustomDhikr d, this.bornAt, {this.own = false})
    : sourceId = d.sourceId,
      count = d.count,
      text = TextEditingController(text: d.text);

  final String? sourceId;
  final TextEditingController text;
  final FocusNode focus = FocusNode();
  final countText = TextEditingController();
  final FocusNode countFocus = FocusNode();
  final key = UniqueKey();

  /// Typed by hand, so it can be typed again.
  final bool own;
  int count;

  /// The number is being typed.
  bool counting = false;
  double bornAt, bumpAt = -10, slideAt = -10, slideFrom = 0;
  double? leftAt;

  String get words => text.text.trim();

  void dispose() {
    text.dispose();
    focus.dispose();
    countText.dispose();
    countFocus.dispose();
  }
}

class WirdEditorPanelState extends State<WirdEditorPanel> {
  static const _gap = 10.0, _line = 42.0, _maxCount = 9999;

  late final _name = TextEditingController(text: widget.wird?.name ?? '');
  final _nameFocus = FocusNode();
  final _scroll = ScrollController();
  final _pickerKey = GlobalKey<PickerSheetState>();
  late final List<_Draft> _items = [
    for (final d in widget.wird?.adhkar ?? const <CustomDhikr>[])
      _Draft(d, -10, own: d.sourceId == null),
  ];
  bool _picking = false;
  _Draft? _dragged, _dropped;
  double _dragY = 0, _liftAt = -10;
  Timer? _edge;
  _Ask? _ask;

  HorizonController get c => widget.c;

  /// Fixed for as long as the page is open, also while it closes.
  late final bool _editing = widget.wird != null;

  @override
  void initState() {
    super.initState();
    _editing;
    _name.addListener(_changed);
    for (final d in _items) {
      _watch(d);
    }
  }

  @override
  void dispose() {
    _edge?.cancel();
    _name.dispose();
    _nameFocus.dispose();
    _scroll.dispose();
    for (final d in _items) {
      d.dispose();
    }
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _watch(_Draft d) {
    d.text.addListener(_changed);
    d.focus.addListener(_changed);
    d.countFocus.addListener(() {
      if (!d.countFocus.hasFocus && d.counting) {
        d.counting = false;
        final n = ArabicText.number(d.countText.text);
        if (n != null) d.count = n.clamp(1, _maxCount);
      }
      _changed();
    });
  }

  // --- what the person does -------------------------------------------------
  Iterable<_Draft> get _live => _items.where((d) => d.leftAt == null);
  List<CustomDhikr> get _result => [
    for (final d in _live)
      if (d.words.isNotEmpty)
        CustomDhikr(text: d.words, count: d.count, sourceId: d.sourceId),
  ];

  bool get _dirty {
    final was = widget.wird;
    final now = _result;
    if (was == null) return now.isNotEmpty || _name.text.trim().isNotEmpty;
    if (_name.text.trim() != was.name || now.length != was.adhkar.length) {
      return true;
    }
    for (var i = 0; i < now.length; i++) {
      if (now[i] != was.adhkar[i]) return true;
    }
    return false;
  }

  void _add(CustomDhikr dhikr, {bool own = false, double delay = 0}) {
    final d = _Draft(dhikr, c.reduceMotion ? -10 : c.now + delay, own: own);
    _watch(d);
    setState(() => _items.add(d));
    c.run(delay + .8);
    if (own && dhikr.text.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => d.focus.requestFocus(),
      );
    }
    // Follow what was added.
    Future<void>.delayed(
      Duration(milliseconds: 80 + (delay * 1000).round()),
      () {
        if (!mounted || !_scroll.hasClients) return;
        _scroll.animateTo(
          math.max(0, _heights() - _room + 150),
          duration: const Duration(milliseconds: 460),
          curve: Curves.easeOutCubic,
        );
      },
    );
  }

  /// Height for the cards that stays visible above the save button.
  double get _room =>
      widget.metrics.height - 236 - math.max(120, widget.metrics.keyboard + 20);

  void _addChoices(List<DhikrChoice> picked) {
    for (var i = 0; i < picked.length; i++) {
      final p = picked[i];
      _add(
        CustomDhikr(text: p.text, count: p.count, sourceId: p.id),
        delay: .15 + .06 * math.min(i, 6),
      );
    }
  }

  void _remove(_Draft d) {
    HapticFeedback.selectionClick();
    d.focus.unfocus();
    d.countFocus.unfocus();
    setState(() => d.leftAt = c.reduceMotion ? c.now - 10 : c.now);
    c.run(.6);
    Future<void>.delayed(const Duration(milliseconds: 560), () {
      if (!mounted) return d.dispose();
      setState(() => _items.remove(d));
      WidgetsBinding.instance.addPostFrameCallback((_) => d.dispose());
    });
  }

  void _count(_Draft d, int by) {
    final n = (d.count + by).clamp(1, _maxCount);
    if (n == d.count) return;
    HapticFeedback.selectionClick();
    setState(() {
      d.count = n;
      d.bumpAt = c.now;
    });
    c.run(.3);
  }

  void _save() {
    final adhkar = _result;
    if (adhkar.isEmpty) return;
    FocusScope.of(context).unfocus();
    final name = _name.text.trim();
    widget.onSave(
      CustomWird(
        id: widget.wird?.id,
        name: name.isEmpty ? 'وردي' : name,
        adhkar: adhkar,
        progress: WirdProgress(total: adhkar.length),
      ),
    );
  }

  /// Back button of the page and of the phone.
  void back() {
    if (_picking) {
      _pickerKey.currentState?.close();
    } else if (_ask != null) {
      setState(() => _ask = null);
    } else if (_dirty) {
      FocusScope.of(context).unfocus();
      setState(() => _ask = _result.isEmpty ? _Ask.leave : _Ask.save);
    } else {
      FocusScope.of(context).unfocus();
      widget.onLeave();
    }
  }

  // --- order ------------------------------------------------------------------
  int _lines(_Draft d) {
    if (!d.own) return 1;
    final p = TextPainter(
      text: dhikrSpan(
        d.text.text,
        size: 21,
        color: widget.theme.text,
        height: 2,
      ),
      textDirection: TextDirection.rtl,
    )..layout(maxWidth: widget.metrics.width - 40 - 78 - 4);
    final n = p.computeLineMetrics().length;
    p.dispose();
    return n.clamp(1, 6);
  }

  double _extent(_Draft d) => 70 + _line * _lines(d) + _gap;

  double _on(_Draft d) {
    if (d.leftAt case final t?) return 1 - Horizon.spring(c.now - t, .5);
    return Horizon.spring(c.now - d.bornAt, .7);
  }

  double _heights() => _live.fold(0, (h, d) => h + _extent(d));

  void _dragStart(_Draft d) {
    HapticFeedback.mediumImpact();
    FocusScope.of(context).unfocus();
    setState(() {
      _dragged = d;
      _dragY = 0;
      _liftAt = c.now;
    });
    c.run(.3);
    _edge?.cancel();
    _edge = Timer.periodic(
      const Duration(milliseconds: 16),
      (_) => _dragEdge(),
    );
  }

  void _dragBy(double dy) {
    final d = _dragged;
    if (d == null) return;
    setState(() {
      _dragY += dy;
      while (true) {
        final i = _items.indexOf(d);
        final mine = _extent(d);
        if (i < _items.length - 1 && _dragY > _extent(_items[i + 1]) * .55) {
          final other = _items[i + 1];
          _items[i] = other;
          _items[i + 1] = d;
          _dragY -= _extent(other);
          _slide(other, mine);
        } else if (i > 0 && _dragY < -_extent(_items[i - 1]) * .55) {
          final other = _items[i - 1];
          _items[i] = other;
          _items[i - 1] = d;
          _dragY += _extent(other);
          _slide(other, -mine);
        } else {
          break;
        }
        HapticFeedback.selectionClick();
      }
    });
  }

  double _slideOf(_Draft d) =>
      d.slideFrom * (1 - Horizon.spring(c.now - d.slideAt, .45));

  void _slide(_Draft d, double from) {
    d.slideFrom = _slideOf(d) + from;
    d.slideAt = c.now;
    c.run(.5);
  }

  void _dragEdge() {
    final d = _dragged;
    if (d == null || !_scroll.hasClients) return;
    var top = _dragY - _scroll.offset + 76;
    for (final o in _items) {
      if (o == d) break;
      top += _extent(o);
    }
    final view = _scroll.position.viewportDimension;
    final over = top < 24
        ? top - 24
        : math.max(0, top + _extent(d) - (view - 130));
    if (over == 0) return;
    final was = _scroll.offset;
    _scroll.jumpTo(
      (was + (over / 12).clamp(-9, 9)).clamp(
        0,
        _scroll.position.maxScrollExtent,
      ),
    );
    if (_scroll.offset != was) _dragBy(_scroll.offset - was);
  }

  void _dragEnd() {
    _edge?.cancel();
    final d = _dragged;
    if (d == null) return;
    setState(() {
      d.slideFrom = _dragY;
      d.slideAt = c.now;
      _dropped = d;
      _dragged = null;
      _dragY = 0;
    });
    c.run(.5);
  }

  // --- picture ------------------------------------------------------------------
  @override
  Widget build(BuildContext context) =>
      AnimatedBuilder(animation: c, builder: _build);

  Widget _build(BuildContext context, Widget? _) {
    final t = widget.theme, m = widget.metrics;
    final u = c.openness, x = u * Horizon.editorIn, e = Horizon.spring(x, 1.1);
    final leaving = !c.entering;
    final titleY = Horizon.lerp(widget.pageTitleY, 121, e);
    final titleScale = Horizon.lerp(widget.pageTitleScale, 24 / 42, e);
    final shift = titleY - 121;
    final heading = _editing ? 'تعديل الورد' : 'ورد خاص بك';
    final z = heading == widget.pageTitle ? 1.0 : Horizon.smooth(.18, .62, u);

    double seen(int i) => leaving
        ? Horizon.smooth(.4, .95, u)
        : Horizon.out(.16 + .07 * i, .75 + .07 * i, x);
    Widget row(int i, Widget child) => Faded(
      seen(i),
      child: Transform.translate(offset: Offset(0, shift), child: child),
    );

    final live = _live.toList();
    final shown = live.fold<double>(0, (n, d) => n + _on(d));
    final empty = live.every((d) => d.words.isEmpty);
    final quick = Horizon.clamp01(1 - (shown - 1.05) / .8);
    final canSave = !empty;

    Widget title(String s, double o) => Positioned(
      key: ValueKey('title $s'),
      left: 0,
      right: 0,
      top: titleY - 27,
      child: IgnorePointer(
        child: Opacity(
          opacity: o,
          child: Center(
            child: Transform.scale(
              scale: titleScale,
              child: Text(
                s,
                maxLines: 1,
                softWrap: false,
                style: t.serif(42, height: 54 / 42),
              ),
            ),
          ),
        ),
      ),
    );

    return Stack(
      children: [
        Positioned(
          key: const ValueKey('body'),
          left: 0,
          right: 0,
          top: 148,
          bottom: 0,
          child: TopFade(
            scroll: _scroll,
            height: 14,
            child: SingleChildScrollView(
              controller: _scroll,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              physics: _dragged == null
                  ? null
                  : const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                20,
                12,
                20,
                math.max(128 + m.bottom, m.keyboard + 24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  row(0, _nameField(t)),
                  const SizedBox(height: 18),
                  _cards(t, row),
                  const SizedBox(height: 4),
                  row(
                    1,
                    Row(
                      children: [
                        Expanded(
                          child: OutlineAction(
                            theme: t,
                            glyph: HorizonGlyph.search,
                            label: 'اختر من الأذكار',
                            onTap: () {
                              FocusScope.of(context).unfocus();
                              setState(() => _picking = true);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlineAction(
                            theme: t,
                            glyph: HorizonGlyph.pen,
                            label: 'اكتب ذكرك',
                            onTap: () {
                              final last = live.lastOrNull;
                              if (last != null &&
                                  last.own &&
                                  last.words.isEmpty) {
                                return last.focus.requestFocus();
                              }
                              _add(const CustomDhikr(text: ''), own: true);
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (widget.suggestions.isNotEmpty && quick > 0 && !_editing)
                    row(2, Faded(quick, child: _suggestions(t))),
                  if (_editing && widget.onDelete != null)
                    row(
                      2,
                      Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: HorizonTap(
                          onTap: () => setState(() => _ask = _Ask.delete),
                          label: 'حذف الورد',
                          child: SizedBox(
                            height: 48,
                            child: Center(
                              child: Text(
                                'حذف الورد',
                                style: t.sans(14.5, bold: true, color: t.faint),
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
        ),
        Positioned(
          key: const ValueKey('fade'),
          left: 0,
          right: 0,
          bottom: 0,
          child: Opacity(
            opacity: Horizon.smooth(.3, .9, u),
            child: EdgeFade(
              color: t.ground,
              height: 150 + m.bottom,
              solid: .52,
            ),
          ),
        ),
        Positioned(
          key: const ValueKey('save'),
          left: 20,
          right: 20,
          bottom: 34 + math.max(0, m.bottom - 24),
          child: Transform.translate(
            offset: Offset(0, shift * .25),
            child: Opacity(
              opacity: seen(3).clamp(0, 1),
              child: AnimatedOpacity(
                opacity: canSave ? 1 : .32,
                duration: const Duration(milliseconds: 260),
                child: PrimaryButton(
                  theme: t,
                  label: 'حفظ الورد',
                  height: 58,
                  size: 17,
                  width: double.infinity,
                  enabled: canSave && u > .6,
                  onTap: _save,
                ),
              ),
            ),
          ),
        ),
        if (heading == widget.pageTitle)
          title(heading, 1)
        else ...[
          title(heading, Horizon.clamp01(z * 2 - 1)),
          title(widget.pageTitle, Horizon.clamp01(1 - z * 2)),
        ],
        Positioned(
          key: const ValueKey('back'),
          top: 100,
          right: 20,
          child: Faded(
            Horizon.out(.3, .8, x),
            child: RoundButton(
              theme: t,
              glyph: HorizonGlyph.back,
              label: 'رجوع',
              size: 42,
              icon: 20,
              stroke: 2,
              onTap: back,
            ),
          ),
        ),
        if (_picking)
          Positioned.fill(
            key: const ValueKey('picker'),
            child: PickerSheet(
              key: _pickerKey,
              theme: t,
              height: m.height,
              bottom: m.bottom,
              keyboard: m.keyboard,
              library: widget.library,
              taken: {for (final d in live) ?d.sourceId},
              onAdd: _addChoices,
              onWrite: (s) => _add(CustomDhikr(text: s), own: true, delay: .15),
              onClosed: () => setState(() => _picking = false),
            ),
          ),
        Positioned.fill(
          key: const ValueKey('ask'),
          child: ConfirmSheet(
            theme: t,
            open: _ask != null,
            bottom: m.bottom,
            title: switch (_ask ?? _last) {
              _Ask.delete => 'هل تريد حذف هذا الورد؟',
              _Ask.leave => 'الخروج دون حفظ؟',
              _Ask.save => 'حفظ التعديلات؟',
            },
            yes: switch (_ask ?? _last) {
              _Ask.delete => 'احذف الورد',
              _Ask.leave => 'أكمل التخصيص',
              _Ask.save => 'حفظ',
            },
            no: switch (_ask ?? _last) {
              _Ask.delete => 'رجوع',
              _Ask.leave => 'خروج',
              _Ask.save => 'تجاهل التعديلات',
            },
            onDismiss: () => setState(() => _ask = null),
            onYes: () {
              final ask = _ask;
              setState(() => _ask = null);
              if (ask == _Ask.save) _save();
              if (ask == _Ask.delete) widget.onDelete!();
            },
            onNo: () {
              final ask = _ask;
              setState(() => _ask = null);
              if (ask != _Ask.delete) widget.onLeave();
            },
          ),
        ),
      ],
    );
  }

  /// Keeps the words of the sheet while it slides away.
  _Ask get _last => _lastAsk = _ask ?? _lastAsk;
  _Ask _lastAsk = _Ask.save;

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _lastAsk = _ask ?? _lastAsk;
  }

  Widget _nameField(HorizonTheme t) => ListenableBuilder(
    listenable: _nameFocus,
    builder: (context, _) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _nameFocus.requestFocus,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 58,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: t.field,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            width: 1.5,
            color: t.fieldLine.withValues(
              alpha: _nameFocus.hasFocus ? t.fieldLine.a : 0,
            ),
          ),
        ),
        child: TextField(
          controller: _name,
          focusNode: _nameFocus,
          textInputAction: TextInputAction.done,
          inputFormatters: [LengthLimitingTextInputFormatter(24)],
          cursorColor: t.text,
          cursorWidth: 1.5,
          style: t.serif(21, height: 1.4),
          decoration: InputDecoration.collapsed(
            hintText: 'سمِّ وردك',
            hintStyle: t.sans(16, color: t.soft),
          ),
        ),
      ),
    ),
  );

  Widget _cards(HorizonTheme t, Widget Function(int, Widget) row) {
    final tops = <_Draft, double>{};
    var y = 0.0;
    for (final d in _items) {
      tops[d] = y;
      y += _extent(d) * _on(d);
    }
    // The lifted card is painted last, over the others, until it has landed.
    final over = _dragged ?? (_items.contains(_dropped) ? _dropped : null);
    final order = [
      for (final d in _items)
        if (d != over) d,
      ?over,
    ];
    return SizedBox(
      height: y,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final d in order)
            Positioned(
              key: d.key,
              left: 0,
              right: 0,
              top:
                  tops[d]! +
                  (d == _dragged ? _dragY : _slideOf(d)) +
                  14 * (1 - _on(d)),
              height: _extent(d) - _gap,
              child: row(
                1 + math.min(_items.indexOf(d), 5),
                Faded(Horizon.smooth(.5, 1, _on(d)), child: _card(t, d)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _card(HorizonTheme t, _Draft d) {
    final lifted = d == _dragged;
    final lift = lifted ? Horizon.clamp01((c.now - _liftAt) / .25) : 0.0;
    final bump = Horizon.pulse(c.now - d.bumpAt, .26);
    final number = t.number(19, weight: FontWeight.w600);
    return Transform.scale(
      scale: 1 + .025 * lift,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          // Solid, or the cards it passes would show through.
          color: lifted ? t.cardLifted : Color.alphaBlend(t.card, t.ground),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: d.focus.hasFocus ? t.fieldLine : t.cardLine,
          ),
          boxShadow: lifted
              ? [
                  BoxShadow(
                    color: Color.fromRGBO(0, 0, 0, t.dark ? .45 : .16),
                    blurRadius: 40,
                    offset: const Offset(0, 18),
                  ),
                ]
              : t.cardShadow,
        ),
        child: Stack(
          children: [
            Positioned(
              top: 12,
              right: 20,
              left: 58,
              bottom: 56,
              child: d.own
                  ? TextField(
                      controller: d.text,
                      focusNode: d.focus,
                      maxLines: null,
                      expands: true,
                      textInputAction: TextInputAction.newline,
                      inputFormatters: [LengthLimitingTextInputFormatter(600)],
                      scrollPadding: const EdgeInsets.only(
                        top: 60,
                        bottom: 130,
                      ),
                      cursorColor: t.text,
                      cursorWidth: 1.5,
                      cursorHeight: 24,
                      style: dhikrSpan(
                        d.text.text,
                        size: 21,
                        color: t.text,
                        height: 2,
                      ).style,
                      strutStyle: const StrutStyle(
                        fontSize: 21,
                        height: 2,
                        forceStrutHeight: true,
                      ),
                      decoration: InputDecoration.collapsed(
                        hintText: 'اكتب ذكرك هنا',
                        hintStyle: t.sans(16, color: t.faint, height: 42 / 16),
                      ),
                    )
                  : Text.rich(
                      dhikrSpan(
                        d.text.text,
                        size: 21,
                        color: t.text,
                        height: 2,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
            ),
            Positioned(
              top: 4,
              left: 4,
              child: Semantics(
                label: 'اسحب لتغيير الترتيب',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragStart: (_) => _dragStart(d),
                  onVerticalDragUpdate: (g) => _dragBy(g.delta.dy),
                  onVerticalDragEnd: (_) => _dragEnd(),
                  onVerticalDragCancel: _dragEnd,
                  child: SizedBox(
                    width: 50,
                    height: 54,
                    child: Center(
                      child: HorizonIcon(
                        HorizonGlyph.grip,
                        color: t.faint,
                        size: 21,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 6,
              left: 4,
              child: HorizonTap(
                label: 'حذف الذكر',
                sink: .1,
                onTap: () => _remove(d),
                child: SizedBox(
                  width: 50,
                  height: 50,
                  child: Center(
                    child: HorizonIcon(
                      HorizonGlyph.trash,
                      color: t.faint,
                      size: 19,
                      stroke: 1.7,
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              right: 12,
              bottom: 12,
              child: Row(
                children: [
                  _step(t, d, HorizonGlyph.minus, 'أقل', -1),
                  SizedBox(
                    width: 50,
                    height: 40,
                    child: d.counting
                        ? Center(
                            child: TextField(
                              controller: d.countText,
                              focusNode: d.countFocus,
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.done,
                              textAlign: TextAlign.center,
                              textDirection: TextDirection.ltr,
                              cursorColor: t.text,
                              cursorWidth: 1.5,
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp('[0-9٠-٩]'),
                                ),
                                LengthLimitingTextInputFormatter(4),
                              ],
                              style: number,
                              decoration: const InputDecoration.collapsed(
                                hintText: '',
                              ),
                            ),
                          )
                        : HorizonTap(
                            label: 'عدد المرات ${d.count}',
                            sink: .08,
                            onTap: () {
                              d.countText.value = TextEditingValue(
                                text: '${d.count}',
                                selection: TextSelection(
                                  baseOffset: 0,
                                  extentOffset: '${d.count}'.length,
                                ),
                              );
                              setState(() => d.counting = true);
                              WidgetsBinding.instance.addPostFrameCallback(
                                (_) => d.countFocus.requestFocus(),
                              );
                            },
                            child: Center(
                              child: Transform.scale(
                                scale: 1 + .16 * bump,
                                child: Text('${d.count}', style: number),
                              ),
                            ),
                          ),
                  ),
                  _step(t, d, HorizonGlyph.plus, 'أكثر', 1),
                  const SizedBox(width: 12),
                  Text(
                    ArabicText.unit(d.count),
                    style: t.sans(13.5, color: t.faint, height: 20 / 13.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _step(
    HorizonTheme t,
    _Draft d,
    HorizonGlyph glyph,
    String label,
    int by,
  ) => HorizonTap(
    label: label,
    sink: .1,
    onTap: () => _count(d, by),
    onHold: () => _count(d, by),
    child: Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, color: t.fill),
      child: HorizonIcon(glyph, color: t.text, size: 17, stroke: 2.1),
    ),
  );

  Widget _suggestions(HorizonTheme t) {
    final taken = {for (final d in _live) ?d.sourceId};
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 4, bottom: 13),
            child: Text(
              'مقترحة لك',
              style: t.sans(13.5, color: t.faint, height: 1.2),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in widget.suggestions)
                _Suggestion(
                  theme: t,
                  label: s.label ?? s.text,
                  added: taken.contains(s.id),
                  onTap: () {
                    if (taken.contains(s.id)) {
                      return _remove(
                        _live.firstWhere((d) => d.sourceId == s.id),
                      );
                    }
                    HapticFeedback.selectionClick();
                    _add(
                      CustomDhikr(text: s.text, count: s.count, sourceId: s.id),
                    );
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}

enum _Ask { save, leave, delete }

class _Suggestion extends StatelessWidget {
  const _Suggestion({
    required this.theme,
    required this.label,
    required this.added,
    required this.onTap,
  });

  final HorizonTheme theme;
  final String label;
  final bool added;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = added ? theme.onPrimary : theme.text;
    return HorizonTap(
      onTap: onTap,
      label: label,
      selected: added,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: 42,
        padding: const EdgeInsets.only(right: 17, left: 15),
        decoration: BoxDecoration(
          color: added ? theme.primary.first : theme.fill,
          borderRadius: BorderRadius.circular(21),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.sans(14.5, color: color),
              ),
            ),
            const SizedBox(width: 8),
            Opacity(
              opacity: added ? 1 : .6,
              child: HorizonIcon(
                added ? HorizonGlyph.check : HorizonGlyph.plus,
                color: color,
                size: 15,
                stroke: 2.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
