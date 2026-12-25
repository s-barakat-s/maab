import 'package:flutter/material.dart';
import 'package:tasbeh/features/all_maab/domain/feature_facts.dart';
import 'package:tasbeh/features/all_maab/domain/feature_order.dart';
import 'package:tasbeh/features/all_maab/presentation/all_maab_style.dart';
import 'package:tasbeh/features/all_maab/presentation/widgets/all_maab_header.dart';
import 'package:tasbeh/features/all_maab/presentation/widgets/continue_reading_card.dart';
import 'package:tasbeh/features/all_maab/presentation/widgets/feature_card.dart';
import 'package:tasbeh/features/all_maab/presentation/widgets/feature_grid.dart';
import 'package:tasbeh/features/all_maab/presentation/widgets/quick_access_sheet.dart';
import 'package:tasbeh/features/daily_wird/data/repositories/daily_wird_repository.dart';
import 'package:tasbeh/features/home/data/repositories/quick_access_preferences_repository.dart';
import 'package:tasbeh/features/home/domain/home_feature.dart';
import 'package:tasbeh/features/home/domain/quran_reading.dart';
import 'package:tasbeh/features/home/presentation/models/home_feature_item.dart';
import 'package:tasbeh/features/quran/domain/personal/quran_personal_models.dart';
import 'package:tasbeh/features/tasbeeh/application/tasbeeh_app_scope.dart';

/// «كل مآب»: every part of the app as one quiet card with one fact on it.
///
/// It only reads what other features already keep, and opens them through
/// [features]; it stores nothing itself.
class AllMaabScreen extends StatefulWidget {
  const AllMaabScreen({
    required this.features,
    required this.onContinueReading,
    this.quickAccess,
    this.active = true,
    this.bottomInset = 0,
    this.loadPosition = QuranReadingSource.load,
    super.key,
  });

  final List<HomeFeatureItem> features;
  final Future<void> Function(QuranReadingPosition position) onContinueReading;
  final QuickAccessPreferencesRepository? quickAccess;

  /// False while another tab is shown.
  final bool active;

  /// Height covered by the navigation bar and the player.
  final double bottomInset;
  final Future<QuranReadingPosition?> Function() loadPosition;

  @override
  State<AllMaabScreen> createState() => _AllMaabScreenState();
}

class _AllMaabScreenState extends State<AllMaabScreen>
    with SingleTickerProviderStateMixin {
  final _tasbeeh = TasbeehAppScope.controller;
  final _wird = DailyWirdRepository.instance;
  late final _day = Listenable.merge([_tasbeeh, _wird]);

  final _search = TextEditingController();
  bool _searching = false;

  QuranReadingPosition? _position;
  bool _positionReady = false;

  late final AppLifecycleListener _lifecycle;
  late final AnimationController _opening;
  late final Animation<double> _rise, _cards;

  @override
  void initState() {
    super.initState();
    _opening = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _rise = CurvedAnimation(parent: _opening, curve: Curves.easeOutCubic);
    _cards = CurvedAnimation(
      parent: _opening,
      curve: const Interval(.1, .75, curve: Curves.easeOutCubic),
    );
    _lifecycle = AppLifecycleListener(onResume: _refresh);
    if (!_wird.initialized) _wird.initialize();
    _loadPosition();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _opening.value = 1;
    } else if (_opening.isDismissed) {
      _opening.forward();
    }
  }

  @override
  void didUpdateWidget(AllMaabScreen old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _loadPosition();
    if (!widget.active && old.active && _searching) _closeSearch();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _opening.dispose();
    _search.dispose();
    super.dispose();
  }

  /// The day may have changed while the app was away.
  void _refresh() {
    if (!mounted) return;
    setState(() {});
    _loadPosition();
  }

  Future<void> _loadPosition() async {
    QuranReadingPosition? position;
    try {
      position = await widget.loadPosition();
    } on Object catch (error) {
      // The card then simply offers to start reading.
      debugPrint('All Maab: reading position unavailable: $error');
    }
    if (!mounted) return;
    setState(() {
      _position = position;
      _positionReady = true;
    });
  }

  Future<void> _openReading() async {
    final position = _position;
    if (position == null) {
      for (final item in widget.features) {
        if (item.feature == HomeFeature.quran) return item.onTap();
      }
      return;
    }
    await widget.onContinueReading(position);
    if (mounted) await _loadPosition();
  }

  void _open(HomeFeatureItem item) {
    FocusManager.instance.primaryFocus?.unfocus();
    item.onTap();
  }

  void _closeSearch() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _searching = false;
      _search.clear();
    });
  }

  Future<void> _pin(HomeFeatureItem item) async {
    final shortcuts = widget.quickAccess!;
    await shortcuts.initialize();
    if (!mounted) return;
    final confirmed = await showQuickAccessSheet(
      context,
      name: item.label,
      pinned: shortcuts.features.contains(item.feature),
    );
    if (confirmed && mounted) await shortcuts.toggle(item.feature);
  }

  FeatureFacts _facts(BuildContext context) {
    final tasbeeh = _tasbeeh.state.forCurrentDay();
    final wird = _wird.initialized ? _wird.todayRecord.items : const [];
    return FeatureFacts(
      now: DateTime.now(),
      dark: Theme.of(context).brightness == Brightness.dark,
      tasbeehToday: tasbeeh.dailyTotal,
      tasbeehTotal: tasbeeh.totalCount,
      wirdDone: wird.where((item) => item.completed).length,
      wirdCount: wird.length,
      streak: _wird.currentStreak,
    );
  }

  Widget _grid(List<HomeFeatureItem> items) => ListenableBuilder(
    listenable: _day,
    builder: (context, _) {
      final facts = _facts(context);
      return FeatureGrid(
        children: [
          for (final item in items)
            FeatureCard(
              key: ValueKey(item.feature),
              item: item,
              fact: facts.of(item.feature),
              onTap: () => _open(item),
              onLongPress:
                  widget.quickAccess != null && item.quickAccessEligible
                  ? () => _pin(item)
                  : null,
            ),
        ],
      );
    },
  );

  Widget _results() => ValueListenableBuilder(
    valueListenable: _search,
    builder: (context, value, _) {
      final query = normalizeLauncherSearch(value.text);
      final found = [
        ...widget.features.where((item) => item.feature == HomeFeature.quran),
        ...orderedCards(widget.features),
      ].where((item) => item.matches(query)).toList();
      if (found.isNotEmpty) return _grid(found);
      return Padding(
        padding: const EdgeInsets.only(top: 72),
        child: Text(
          'لا توجد نتائج',
          textAlign: TextAlign.center,
          style: AllMaabStyle.sans(15, AllMaabStyle.of(context).muted),
        ),
      );
    },
  );

  Widget _everything() => Column(
    children: [
      ContinueReadingCard(
        position: _position,
        ready: _positionReady,
        rise: _rise,
        onTap: _openReading,
      ),
      const SizedBox(height: 14),
      FadeTransition(
        opacity: _cards,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, .03),
            end: Offset.zero,
          ).animate(_cards),
          child: _grid(orderedCards(widget.features)),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final page = AllMaabStyle.of(context).page;
    final statusBar = MediaQuery.paddingOf(context).top;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: page,
          stops: const [0, .4],
        ),
      ),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Stack(
          children: [
            ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(
                20,
                statusBar + 8,
                20,
                24 + widget.bottomInset,
              ),
              children: [
                AllMaabHeader(
                  searching: _searching,
                  controller: _search,
                  onBack: () => Navigator.maybePop(context),
                  onSearch: () => setState(() => _searching = true),
                  onClose: _closeSearch,
                ),
                const SizedBox(height: 14),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  switchInCurve: Curves.easeOut,
                  // The old cards are gone before the new ones are clear.
                  switchOutCurve: const Interval(.5, 1, curve: Curves.easeIn),
                  layoutBuilder: (current, previous) => Stack(
                    alignment: Alignment.topCenter,
                    children: [...previous, ?current],
                  ),
                  child: KeyedSubtree(
                    key: ValueKey(_searching),
                    child: _searching ? _results() : _everything(),
                  ),
                ),
              ],
            ),
            // And melt away behind the navigation bar.
            if (widget.bottomInset > 0)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: widget.bottomInset + 24,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [page.last.withValues(alpha: 0), page.last],
                        stops: const [0, .75],
                      ),
                    ),
                  ),
                ),
              ),
            // Cards melt away under the clock instead of being cut.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: statusBar + 8,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [page.first, page.first.withValues(alpha: 0)],
                      stops: const [.55, 1],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
