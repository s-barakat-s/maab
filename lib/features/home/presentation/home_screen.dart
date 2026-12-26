import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:tasbeh/core/assets/rafiqi_icons.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/adhkar/data/repositories/adhkar_progress_repository.dart';
import 'package:tasbeh/features/adhkar/data/repositories/adhkar_collection_overrides_repository.dart';
import 'package:tasbeh/features/adhkar/domain/entities/adhkar.dart';
import 'package:tasbeh/features/adhkar/domain/entities/adhkar_progress.dart';
import 'package:tasbeh/features/adhkar/data/repositories/adhkar_local_repository.dart';
import 'package:tasbeh/features/daily_wird/data/repositories/daily_wird_repository.dart';
import 'package:tasbeh/features/daily_wird/domain/entities/daily_wird.dart';
import 'package:tasbeh/features/daily_wird/presentation/widgets/daily_wird_view.dart';
import 'package:tasbeh/features/home/data/repositories/daily_dhikr_repository.dart';
import 'package:tasbeh/features/home/data/repositories/quick_access_preferences_repository.dart';
import 'package:tasbeh/features/home/data/home_prayer_data.dart';
import 'package:tasbeh/features/adhan/data/calculated_adhan_times.dart';
import 'package:tasbeh/features/adhan/domain/adhan_day.dart';
import 'package:tasbeh/features/home/domain/adhkar_time_period.dart';
import 'package:tasbeh/features/home/domain/home_feature.dart';
import 'dart:async';

import 'package:tasbeh/features/quran/domain/personal/quran_personal_models.dart';
import 'package:tasbeh/features/home/presentation/widgets/dome/home_dhikr_card.dart';
import 'package:tasbeh/features/home/presentation/widgets/dome/home_page.dart';
import 'package:tasbeh/features/home/presentation/widgets/dome/home_prayer_times.dart';
import 'package:tasbeh/features/home/presentation/widgets/dome/home_quran_card.dart';
import 'package:tasbeh/features/home/presentation/widgets/dome/home_style.dart';
import 'package:tasbeh/features/home/presentation/widgets/dome/home_tiles.dart';
import 'package:tasbeh/features/home/presentation/widgets/dome/home_top_bar.dart';
import 'package:tasbeh/features/adhkar_horizon/domain/arabic_text.dart';
import 'package:tasbeh/features/home/presentation/models/home_feature_item.dart';
import 'package:tasbeh/features/tasbeeh/domain/models/tasbeeh_phrase.dart';
import 'package:tasbeh/features/tasbeeh/data/repositories/tasbeeh_repository.dart';
import 'package:tasbeh/features/tasbeeh/domain/models/tasbeeh_task_context.dart';
import 'package:tasbeh/features/tasbeeh/presentation/screens/tasbeeh_task_session_screen.dart';
import 'package:tasbeh/shared/horizon/horizon_palette.dart';
import 'package:tasbeh/shared/widgets/app_theme_artwork.dart';
import 'package:tasbeh/shared/widgets/rafiqi_svg_icon.dart';

part '../../daily_wird/presentation/widgets/add_daily_task_sheet.dart';
part 'widgets/daily_wird_section.dart';
part 'widgets/dhikr_of_the_day.dart';
part 'widgets/home_quick_access.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    required this.onOpenTasbeeh,
    required this.onOpenAdhkar,
    this.onOpenJourney,
    this.onOpenTasbeehStatistics,
    this.onOpenMore,
    this.onOpenRadio,
    this.onOpenPrayerTimes,
    this.onOpenQuran,
    this.availableFeatures = const [],
    this.quickAccess,
    this.revealed,
    this.bottomInset = 40,
    this.prayerTimes,
    super.key,
  });
  final VoidCallback onOpenTasbeeh;
  final Future<void> Function(String categoryId) onOpenAdhkar;
  final VoidCallback? onOpenJourney;
  final VoidCallback? onOpenTasbeehStatistics;
  final VoidCallback? onOpenMore;
  final VoidCallback? onOpenRadio;
  final VoidCallback? onOpenPrayerTimes;
  final Future<void> Function(QuranReadingPosition? position)? onOpenQuran;
  final List<HomeFeatureItem> availableFeatures;
  final QuickAccessPreferencesRepository? quickAccess;

  /// True once the start-up intro lets Home be seen; null when there is none.
  final ValueListenable<bool>? revealed;

  /// Room for the bottom bar and the player, which are drawn over the page.
  final double bottomInset;

  @visibleForTesting
  final AdhanTimesSource? prayerTimes;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final _store = DailyWirdRepository.instance;
  final _progressRepository = AdhkarProgressRepository.instance;
  late final _quickAccess =
      widget.quickAccess ?? QuickAccessPreferencesRepository();
  Map<String, AdhkarProgressSummary> _adhkarProgress = const {};
  late final ValueListenable<int> _morningProgressChanges;
  late final ValueListenable<int> _eveningProgressChanges;
  late final ValueListenable<int> _morningDefinitionChanges;
  late final ValueListenable<int> _eveningDefinitionChanges;
  Timer? _timeBoundaryTimer;
  Timer? _prayerTimer;
  late final _prayerTimes = widget.prayerTimes ?? CalculatedAdhanTimes();

  Set<String> get _completedIds => _store.initialized
      ? _store.todayRecord.items
            .where((item) => item.completed)
            .map((item) => item.id)
            .toSet()
      : <String>{};
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _store.addListener(_onStoreChanged);
    _quickAccess.addListener(_onQuickAccessChanged);
    _morningProgressChanges = _progressRepository.changesFor('morning')
      ..addListener(_onMorningProgressChanged);
    _eveningProgressChanges = _progressRepository.changesFor('evening')
      ..addListener(_onEveningProgressChanged);
    _morningDefinitionChanges =
        AdhkarCollectionOverridesRepository.instance.changesFor('morning')
          ..addListener(_onMorningProgressChanged);
    _eveningDefinitionChanges =
        AdhkarCollectionOverridesRepository.instance.changesFor('evening')
          ..addListener(_onEveningProgressChanged);
    _scheduleTimeBoundary();
    _schedulePrayerRefresh();
    _quickAccess.initialize();
    _loadHomeState();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _store.removeListener(_onStoreChanged);
    _quickAccess.removeListener(_onQuickAccessChanged);
    if (widget.quickAccess == null) _quickAccess.dispose();
    _morningProgressChanges.removeListener(_onMorningProgressChanged);
    _eveningProgressChanges.removeListener(_onEveningProgressChanged);
    _morningDefinitionChanges.removeListener(_onMorningProgressChanged);
    _eveningDefinitionChanges.removeListener(_onEveningProgressChanged);
    _timeBoundaryTimer?.cancel();
    _prayerTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _scheduleTimeBoundary();
      _schedulePrayerRefresh();
      setState(() {});
      _loadHomeState();
    }
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
  }

  void _schedulePrayerRefresh() {
    _prayerTimer?.cancel();
    final now = _prayerTimes.now();
    _prayerTimer = Timer(
      Duration(milliseconds: 60000 - now.second * 1000 - now.millisecond),
      () {
        if (!mounted) return;
        setState(() {});
        _schedulePrayerRefresh();
      },
    );
  }

  void _onQuickAccessChanged() {
    if (mounted) setState(() {});
  }

  void _onMorningProgressChanged() => _loadAdhkarProgressFor('morning');

  void _onEveningProgressChanged() => _loadAdhkarProgressFor('evening');

  void _scheduleTimeBoundary() {
    _timeBoundaryTimer?.cancel();
    final now = DateTime.now();
    final boundary = AdhkarTimePeriod.nextBoundaryAfter(now);
    _timeBoundaryTimer = Timer(
      boundary.difference(now) + const Duration(milliseconds: 10),
      _handleTimeBoundary,
    );
  }

  void _handleTimeBoundary() {
    if (!mounted) return;
    setState(() {});
    _loadAdhkarProgress();
    _scheduleTimeBoundary();
  }

  Future<void> _loadHomeState() async {
    await _store.initialize();
    await _loadAdhkarProgress();
  }

  Future<void> _loadAdhkarProgress() async {
    final summaries = await Future.wait([
      _loadSummaryFor('morning'),
      _loadSummaryFor('evening'),
    ]);
    final byCategory = {
      for (final summary in summaries.whereType<AdhkarProgressSummary>())
        summary.categoryId: summary,
    };
    if (!mounted || _mapsEqual(_adhkarProgress, byCategory)) return;
    setState(() {
      _adhkarProgress = byCategory;
    });
  }

  Future<void> _loadAdhkarProgressFor(String categoryId) async {
    final summary = await _loadSummaryFor(categoryId);
    if (!mounted || summary == null || _adhkarProgress[categoryId] == summary) {
      return;
    }
    setState(() {
      _adhkarProgress = {..._adhkarProgress, categoryId: summary};
    });
  }

  Future<AdhkarProgressSummary?> _loadSummaryFor(String categoryId) async {
    final category = await AdhkarLocalRepository.loadResolvedCategory(
      categoryId,
    );
    return category == null ? null : _progressRepository.loadSummary(category);
  }

  bool _mapsEqual(
    Map<String, AdhkarProgressSummary> left,
    Map<String, AdhkarProgressSummary> right,
  ) =>
      left.length == right.length &&
      left.entries.every((entry) => right[entry.key] == entry.value);

  Future<void> _openHeroAdhkar(String categoryId) async {
    await widget.onOpenAdhkar(categoryId);
    if (mounted) setState(() {});
  }

  void _showComingSoon() {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: const Text('قريبًا في maab'),
          action: SnackBarAction(label: 'حسنًا', onPressed: () {}),
        ),
      );
  }

  Future<void> _openQuranPosition(QuranReadingPosition position) async {
    await widget.onOpenQuran?.call(position);
  }

  String _adhkarDetail(AdhkarProgressSummary? progress, bool complete) {
    if (complete) return 'تمت اليوم';
    if (progress == null) return '';
    return progress.hasProgress
        ? '${progress.completedSteps} من ${progress.totalSteps}'
        : ArabicText.adhkar(progress.totalSteps);
  }

  @override
  Widget build(BuildContext context) {
    final header = homePrayerData(_prayerTimes);
    final period = AdhkarTimePeriod.now();
    final wird = widget.availableFeatures
        .where((item) => item.feature == HomeFeature.dailyWird)
        .firstOrNull;
    final tasks = _store.initialized ? _store.tasks.length : 0;
    final done = _completedIds.length.clamp(0, tasks);
    return HomePage(
      revealed: widget.revealed,
      bottomInset: widget.bottomInset,
      // The stretched form (العصـــــر) belongs to the old type.
      prayerName: header.currentPrayerName.replaceAll('ـ', ''),
      remainingLabel: header.remainingLabel,
      topBar: HomeTopBar(
        weekday: header.weekday,
        hijriDate: header.hijriDate,
        onSettingsTap: widget.onOpenMore ?? _showComingSoon,
      ),
      times: HomePrayerTimes(
        times: header.prayerTimes,
        onTap: widget.onOpenPrayerTimes ?? _showComingSoon,
      ),
      cards: [
        HomeQuranCard(
          onContinue: _openQuranPosition,
          onStart: () => widget.onOpenQuran?.call(null),
        ),
        Row(
          children: [
            Expanded(
              child: HomeTile(
                mark: HomePlanet(categoryId: period.categoryId),
                title: switch (period) {
                  AdhkarTimePeriod.morning => 'أذكار الصباح',
                  AdhkarTimePeriod.evening => 'أذكار المساء',
                },
                detail: _adhkarDetail(
                  _adhkarProgress[period.categoryId],
                  _completedIds.contains(period.dailyTaskId),
                ),
                onTap: () => _openHeroAdhkar(period.categoryId),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: HomeTile(
                mark: HomeProgressRing(progress: tasks == 0 ? 0 : done / tasks),
                title: 'ورد اليوم',
                detail: !_store.initialized
                    ? ''
                    : tasks == 0
                    ? 'أضف وردك الأول'
                    : '$done من $tasks',
                onTap: wird?.onTap,
              ),
            ),
          ],
        ),
        const HomeDhikrCard(),
        _QuickAccessSection(
          items: widget.availableFeatures,
          selectedFeatures: _quickAccess.features,
          onSave: _quickAccess.setFeatures,
        ),
      ],
    );
  }
}
