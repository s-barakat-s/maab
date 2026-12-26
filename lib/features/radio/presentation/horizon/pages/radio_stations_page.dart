import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:tasbeh/features/radio/data/radio_search.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_catalogue.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_glyphs.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_look.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_metrics.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_parts.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_scene.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_stage.dart';

/// «القراء», and any other list of stations.
class RadioStationsPage extends StatefulWidget {
  const RadioStationsPage({
    required this.host,
    required this.metrics,
    required this.scroll,
    required this.shelf,
    super.key,
  });

  final RadioStageHost host;
  final RadioMetrics metrics;
  final ScrollController scroll;
  final RadioShelf shelf;

  @override
  State<RadioStationsPage> createState() => _RadioStationsPageState();
}

class _RadioStationsPageState extends State<RadioStationsPage> {
  final _query = TextEditingController();
  final _focus = FocusNode();
  final _letterHeld = ValueNotifier<String?>(null);
  List<RadioStation>? _source;
  List<RadioListing> _all = const [];
  List<RadioListing> _shown = const [];
  String? _open;
  bool _onlyFavorites = false;

  RadioStageHost get _host => widget.host;

  @override
  void initState() {
    super.initState();
    _query.addListener(_filter);
    _host.scope.repository.addListener(_refresh);
    _read();
    if (widget.shelf.searching) {
      // After the page has arrived, so the keyboard does not fight with it.
      Future<void>.delayed(const Duration(milliseconds: 620), () {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _host.scope.repository.removeListener(_refresh);
    _query.dispose();
    _focus.dispose();
    _letterHeld.dispose();
    super.dispose();
  }

  void _refresh() => setState(_read);

  void _read() {
    final stations = widget.shelf.stations();
    if (_source == null || !_same(_source!, stations)) {
      _source = stations;
      _all = radioListings(stations, byReciter: widget.shelf.byReciter);
    }
    _match();
  }

  static bool _same(List<RadioStation> a, List<RadioStation> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }

  void _filter() {
    setState(_match);
    if (widget.scroll.hasClients && widget.scroll.offset > 0) {
      widget.scroll.jumpTo(0);
    }
  }

  void _match() {
    final terms = RadioSearch.terms(_query.text);
    final kept = _host.scope.repository.favoriteStationIds.toSet();
    _shown = [
      for (final listing in _all)
        if ((!_onlyFavorites ||
                listing.stations.any((s) => kept.contains(s.stationId))) &&
            (terms.isEmpty || _matches(listing, terms)))
          listing,
    ];
  }

  static bool _matches(RadioListing listing, List<String> terms) {
    final text = RadioSearch.normalize('${listing.name} ${listing.note ?? ''}');
    return terms.every(text.contains);
  }

  void _tap(RadioListing listing) {
    if (listing.stations.length > 1) {
      _host.scope.requestSelectionHaptic();
      setState(() => _open = _open == listing.id ? null : listing.id);
      return;
    }
    _play(listing.first);
  }

  void _play(RadioStation station) {
    _focus.unfocus();
    _host.play(station, [
      for (final listing in _all) ...listing.stations,
    ], widget.shelf.title);
  }

  double get _rowHeight => math.max(
    69,
    24 + widget.metrics.scaled(18) + widget.metrics.scaled(12.5),
  );

  void _jumpTo(String letter) {
    if (_letterHeld.value == letter) return;
    _letterHeld.value = letter;
    _host.scope.requestSelectionHaptic();
    final index = _shown.indexWhere((listing) => listing.letter == letter);
    final scroll = widget.scroll;
    if (index < 0 || !scroll.hasClients) return;
    unawaited(
      scroll.animateTo(
        math.min(index * _rowHeight, scroll.position.maxScrollExtent),
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    final m = widget.metrics;
    final letters = <String>{
      for (final listing in _shown)
        if (listing.letter.isNotEmpty) listing.letter,
    }.toList(growable: false);
    final indexed =
        widget.shelf.byReciter &&
        _query.text.isEmpty &&
        !_onlyFavorites &&
        letters.length > 8 &&
        !m.short;
    final listTop = m.headerBottom + 20 + _searchHeight(m) + 10;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Stack(
      children: [
        Positioned.fill(
          top: listTop,
          child: RadioListFade(
            child: _shown.isEmpty
                ? _Empty(
                    text: _onlyFavorites
                        ? 'لا مفضلة هنا بعد'
                        : 'لا نتائج لهذا البحث',
                  )
                : ListView.builder(
                    controller: widget.scroll,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsetsDirectional.fromSTEB(
                      m.side - 4,
                      10,
                      indexed ? math.max(52, m.side) : m.side - 4,
                      math.max(m.listEnd, keyboard + 24),
                    ),
                    itemCount: _shown.length,
                    findChildIndexCallback: (key) {
                      final id = (key as ValueKey<String>).value;
                      final at = _shown.indexWhere((l) => l.id == id);
                      return at < 0 ? null : at;
                    },
                    itemBuilder: (context, index) {
                      final listing = _shown[index];
                      return _Row(
                        key: ValueKey(listing.id),
                        host: _host,
                        listing: listing,
                        index: index,
                        height: _rowHeight,
                        open: _open == listing.id,
                        onTap: () => _tap(listing),
                        onPlay: _play,
                      );
                    },
                  ),
          ),
        ),
        RadioPageHeader(
          metrics: m,
          title: widget.shelf.title,
          onBack: _host.back,
          action: RadioRoundButton(
            label: _onlyFavorites ? 'اعرض الكل' : 'اعرض المفضلة فقط',
            selected: _onlyFavorites,
            onTap: () => setState(() {
              _onlyFavorites = !_onlyFavorites;
              _match();
            }),
            child: RadioHeart(on: _onlyFavorites, color: look.text),
          ),
        ),
        Positioned(
          left: m.side - 8,
          right: m.side - 8,
          top: m.headerBottom + 20,
          height: _searchHeight(m),
          child: _SearchField(
            controller: _query,
            focus: _focus,
            hint: widget.shelf.hint,
          ),
        ),
        if (indexed)
          Positioned(
            left: math.max(4, m.padding.left),
            top: listTop + 6,
            bottom: m.height - m.miniTop + 14,
            child: _Alphabet(
              letters: letters,
              held: _letterHeld,
              onLetter: _jumpTo,
              onEnd: () => _letterHeld.value = null,
            ),
          ),
      ],
    );
  }

  static double _searchHeight(RadioMetrics m) =>
      math.max(50, m.scaled(15) + 24);
}

class _Empty extends StatelessWidget {
  const _Empty({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    return Align(
      alignment: const Alignment(0, -.5),
      child: Text(text, style: look.sans(15, color: look.faint)),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.focus,
    required this.hint,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([focus, controller]),
      builder: (context, _) => AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: look.fill,
          borderRadius: BorderRadius.circular(25),
          border: Border.all(
            width: 1.5,
            color: look.accent.withValues(alpha: focus.hasFocus ? 1 : 0),
          ),
        ),
        padding: const EdgeInsetsDirectional.only(start: 17, end: 4),
        child: Row(
          children: [
            RadioIcon(RadioGlyph.search, color: look.faint, size: 19),
            const SizedBox(width: 11),
            Expanded(
              child: TextField(
                controller: controller,
                focusNode: focus,
                cursorColor: look.accent,
                cursorWidth: 1.8,
                textInputAction: TextInputAction.search,
                textAlignVertical: TextAlignVertical.center,
                style: look.sans(15.5),
                decoration: InputDecoration(
                  isCollapsed: true,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  hintText: hint,
                  hintStyle: look.sans(14.5, color: look.faint),
                  hintMaxLines: 1,
                ),
              ),
            ),
            if (controller.text.isNotEmpty)
              RadioRoundButton(
                label: 'امسح البحث',
                size: 40,
                background: const Color(0x00000000),
                onTap: controller.clear,
                child: RadioIcon(RadioGlyph.close, color: look.faint, size: 16),
              )
            else
              const SizedBox(width: 12),
          ],
        ),
      ),
    );
  }
}

/// A row. When the list changes it glides from its old place to its new one.
class _Row extends StatefulWidget {
  const _Row({
    required this.host,
    required this.listing,
    required this.index,
    required this.height,
    required this.open,
    required this.onTap,
    required this.onPlay,
    super.key,
  });

  final RadioStageHost host;
  final RadioListing listing;
  final int index;
  final double height;
  final bool open;
  final VoidCallback onTap;
  final ValueChanged<RadioStation> onPlay;

  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> with SingleTickerProviderStateMixin {
  late final _glide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
    value: 1,
  );
  double _from = 0;

  @override
  void didUpdateWidget(_Row old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    _from = (old.index - widget.index).clamp(-10, 10) * widget.height;
    _glide.forward(from: 0);
  }

  @override
  void dispose() {
    _glide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    final listing = widget.listing;
    final several = listing.stations.length > 1;
    return AnimatedBuilder(
      animation: _glide,
      builder: (context, child) => Transform.translate(
        offset: Offset(
          0,
          _from * (1 - Curves.easeOutQuart.transform(_glide.value)),
        ),
        child: child,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: look.line)),
        ),
        child: ListenableBuilder(
          listenable: widget.host.scope,
          builder: (context, _) {
            final scope = widget.host.scope;
            final current = scope.selectedStation?.stationId;
            final kept = scope.repository.favoriteStationIds;
            final loved = listing.stations
                .where((s) => kept.contains(s.stationId))
                .firstOrNull;
            final playing = listing.stations.any((s) => s.stationId == current);
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: widget.height - 1,
                  child: Row(
                    children: [
                      Expanded(
                        child: RadioPressable(
                          label: [listing.name, ?listing.note].join('، '),
                          selected: playing,
                          onTap: widget.onTap,
                          sink: 0,
                          dim: .5,
                          child: _Names(listing: listing, playing: playing),
                        ),
                      ),
                      RadioRoundButton(
                        label: loved != null
                            ? 'احذف ${listing.name} من المفضلة'
                            : 'أضف ${listing.name} إلى المفضلة',
                        selected: loved != null,
                        background: const Color(0x00000000),
                        onTap: () => unawaited(
                          widget.host.toggleFavorite(
                            loved ??
                                listing.stations.firstWhere(
                                  (s) => s.stationId == current,
                                  orElse: () => listing.first,
                                ),
                          ),
                        ),
                        child: RadioHeart(
                          on: loved != null,
                          color: look.faint,
                          size: 19,
                        ),
                      ),
                    ],
                  ),
                ),
                if (several)
                  AnimatedSize(
                    duration: const Duration(milliseconds: 420),
                    curve: Curves.easeInOutCubic,
                    alignment: Alignment.topCenter,
                    child: widget.open
                        ? _Variants(
                            listing: listing,
                            current: current,
                            onPlay: widget.onPlay,
                          )
                        : const SizedBox(width: double.infinity),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Names extends StatelessWidget {
  const _Names({required this.listing, required this.playing});

  final RadioListing listing;
  final bool playing;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    return SizedBox.expand(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 250),
            style: look.serif(18, color: playing ? look.accent : look.text),
            child: Text(
              listing.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (listing.note case final note? when note.isNotEmpty)
            Text(
              note,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: look.sans(12.5, color: look.faint),
            ),
        ],
      ),
    );
  }
}

class _Variants extends StatelessWidget {
  const _Variants({
    required this.listing,
    required this.current,
    required this.onPlay,
  });

  final RadioListing listing;
  final String? current;
  final ValueChanged<RadioStation> onPlay;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 2, 0, 16),
      child: Row(
        children: [
          for (final (i, station) in listing.stations.indexed) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(
              child: RadioPressable(
                label: listing.variant(station),
                selected: station.stationId == current,
                sink: .04,
                onTap: () => onPlay(station),
                child: _Pill(
                  text: listing.variant(station),
                  on: station.stationId == current,
                  look: look,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.on, required this.look});

  final String text;
  final bool on;
  final RadioLook look;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 44),
    alignment: Alignment.center,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: look.fill,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 220),
            opacity: on ? 1 : 0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: look.primary,
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 220),
            textAlign: TextAlign.center,
            style: look.sans(14.5, color: on ? look.onPrimary : look.text),
            child: Text(text, textAlign: TextAlign.center),
          ),
        ),
      ],
    ),
  );
}

/// The alphabet at the side. The letter under the finger grows beside it.
class _Alphabet extends StatelessWidget {
  const _Alphabet({
    required this.letters,
    required this.held,
    required this.onLetter,
    required this.onEnd,
  });

  final List<String> letters;
  final ValueNotifier<String?> held;
  final ValueChanged<String> onLetter;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, box) {
          final step = math.min(box.maxHeight / letters.length, 24.5);
          void at(double y) => onLetter(
            letters[(y / step).floor().clamp(0, letters.length - 1)],
          );
          return SizedBox(
            width: 140,
            child: ValueListenableBuilder<String?>(
              valueListenable: held,
              builder: (context, letter, _) {
                final active = letter == null ? -1 : letters.indexOf(letter);
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 0,
                      top: 0,
                      width: 44,
                      height: step * letters.length,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onVerticalDragDown: (d) => at(d.localPosition.dy),
                        onVerticalDragUpdate: (d) => at(d.localPosition.dy),
                        onVerticalDragEnd: (_) => onEnd(),
                        onVerticalDragCancel: onEnd,
                        child: Column(
                          children: [
                            for (final (i, l) in letters.indexed)
                              SizedBox(
                                height: step,
                                child: Center(
                                  child: AnimatedScale(
                                    duration: const Duration(milliseconds: 120),
                                    scale: i == active ? 1.35 : 1,
                                    child: Text(
                                      l == 'ا' ? 'أ' : l,
                                      textScaler: TextScaler.noScaling,
                                      style: look.sans(
                                        math.min(12, step * .62),
                                        height: 1,
                                        weight: i == active
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: i == active
                                            ? look.accent
                                            : look.faint,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    _Bubble(
                      letter: letter,
                      top: (active < 0 ? 0 : active + .5) * step - 36,
                    ),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _Bubble extends StatefulWidget {
  const _Bubble({required this.letter, required this.top});

  final String? letter;
  final double top;

  @override
  State<_Bubble> createState() => _BubbleState();
}

class _BubbleState extends State<_Bubble> {
  String _letter = '';
  double _top = 0;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    final shown = widget.letter != null;
    if (shown) {
      _letter = widget.letter!;
      _top = widget.top;
    }
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 90),
      left: 58,
      top: _top,
      width: 72,
      height: 72,
      child: IgnorePointer(
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: shown ? 1 : 0,
          child: AnimatedScale(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            scale: shown ? 1 : .6,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: look.primary,
                ),
                boxShadow: look.primaryShadow,
              ),
              child: Center(
                child: Transform.translate(
                  offset: const Offset(0, -4),
                  child: Text(
                    _letter == 'ا' ? 'أ' : _letter,
                    textScaler: TextScaler.noScaling,
                    style: look.serif(34, color: look.onPrimary, height: 1),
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
