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
import 'package:tasbeh/features/home/data/home_prayer_mock_data.dart';
import 'package:tasbeh/features/home/domain/adhkar_time_period.dart';
import 'package:tasbeh/features/home/domain/home_feature.dart';
import 'dart:async';

import 'package:tasbeh/features/home/domain/quran_reading.dart';
import 'package:tasbeh/features/quran/domain/personal/quran_personal_models.dart';
import 'package:tasbeh/features/home/presentation/widgets/prayer_header/prayer_header_section.dart';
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
part 'widgets/home_hero.dart';
part 'widgets/home_quran_section.dart';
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
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _scheduleTimeBoundary();
      _loadHomeState();
    }
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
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

  @override
  Widget build(BuildContext context) {
    final currentPeriod = AdhkarTimePeriod.now();
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          PrayerHeaderSection(
            data: HomePrayerMockData.header,
            onSettingsTap: widget.onOpenMore ?? _showComingSoon,
            onPrayerTimesTap: widget.onOpenPrayerTimes ?? _showComingSoon,
            onQiblaTap: _showComingSoon,
          ),
          const SizedBox(height: 18),
          _ContinueQuranCard(
            onContinue: _openQuranPosition,
            onStart: () => widget.onOpenQuran?.call(null),
          ),
          const SizedBox(height: 20),
          _MorningHero(
            categoryId: currentPeriod.categoryId,
            complete: _completedIds.contains(currentPeriod.dailyTaskId),
            progress: _adhkarProgress[currentPeriod.categoryId],
            onOpen: _openHeroAdhkar,
          ),
          const SizedBox(height: 20),
          _QuickAccessSection(
            items: widget.availableFeatures,
            selectedFeatures: _quickAccess.features,
            onSave: _quickAccess.setFeatures,
          ),
        ],
      ),
    );
  }
}
