import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tasbeh/app/audio/application_media_runtime.dart';
import 'package:tasbeh/app/audio/presentation/application_player.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/data/radio_repository.dart';
import 'package:tasbeh/features/radio/domain/radio_category.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/radio_preset_actions.dart';
import 'package:tasbeh/features/radio/presentation/radio_routes.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_category_screen.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_driving_screen.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_explore_screen.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_favorites_screen.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_library_screen.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_recent_screen.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_search_screen.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_settings_screen.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_category_card.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_search_bar.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_section_header.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_sleep_timer_sheet.dart';
import 'package:tasbeh/features/radio/presentation/widgets/vintage_radio_panel.dart';
import '../radio_presentation_utils.dart';

class RadioHomeScreen extends StatefulWidget {
  const RadioHomeScreen({required this.scope, super.key});

  final RadioFeatureScope scope;

  @override
  State<RadioHomeScreen> createState() => _RadioHomeScreenState();
}

class _RadioHomeScreenState extends State<RadioHomeScreen> {
  final Completer<void> _initCompleter = Completer<void>();
  late Future<void> _initialization = _initCompleter.future;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        if (!_initCompleter.isCompleted) _initCompleter.complete();
        return;
      }
      widget.scope.initialize().then(
        (_) {
          if (!_initCompleter.isCompleted) _initCompleter.complete();
        },
        onError: (Object error, StackTrace stackTrace) {
          if (!_initCompleter.isCompleted) {
            _initCompleter.completeError(error, stackTrace);
          }
        },
      );
    });
  }

  void _push(Widget screen) {
    Navigator.of(context).push(radioFadeRoute(screen));
  }

  void _openExplore() => _push(RadioExploreScreen(scope: widget.scope));

  void _openFavorites() =>
      _push(RadioFavoritesScreen(scope: widget.scope, onBrowse: _openExplore));

  void _openLibrary() =>
      _push(RadioLibraryScreen(scope: widget.scope, onBrowse: _openExplore));

  void _openDriving() => _push(RadioDrivingScreen(scope: widget.scope));

  void _openSettings() => _push(RadioSettingsScreen(scope: widget.scope));

  void _openSleepTimer() => unawaited(
    showRadioSleepTimerSheet(context: context, scope: widget.scope),
  );

  Future<void> _discoverRandom() async {
    final started = await widget.scope.discoverRandomStation();
    if (!started || !mounted) return;
    _message('اكتشف إذاعة جديدة لك');
  }

  Future<void> _openFullPlayer() => showApplicationFullPlayer(
    context: context,
    // The shared full player renders the active media owner's own
    // presentation; opening never starts or claims playback.
    controller: ApplicationMediaRuntime.instance.controller,
  );

  void _openDisplayMode() {
    Navigator.of(context).push(radioLandscapeRoute(scope: widget.scope));
  }

  void _editPresets() => unawaited(
    showRadioPresetManager(
      context: context,
      scope: widget.scope,
      onBrowse: _openExplore,
    ),
  );

  void _openCategory(RadioCategory category) =>
      _push(RadioCategoryScreen(scope: widget.scope, category: category));

  Future<void> _toggleCurrentFavorite() async {
    final station = widget.scope.selectedStation;
    if (station == null) return;
    widget.scope.requestSelectionHaptic();
    try {
      await widget.scope.repository.toggleFavorite(station.stationId);
    } on Object {
      if (mounted) _message('تعذر حفظ التغيير في المفضلة');
    }
  }

  void _message(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _refresh() async {
    await widget.scope.repository.refresh(force: true);
    if (mounted && widget.scope.repository.refreshFailure != null) {
      _message('تعذر تحديث الفهرس. ما زالت القائمة المحفوظة متاحة.');
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _initialization,
    builder: (context, snapshot) {
      final loading = snapshot.connectionState != ConnectionState.done;
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _RadioHomeHeader(
                loading: loading,
                repository: widget.scope.repository,
                onBack: () => Navigator.maybePop(context),
                onExpand: _openDisplayMode,
                onAction: (action) {
                  switch (action) {
                    case 'refresh':
                      unawaited(_refresh());
                    case 'discover':
                      unawaited(_discoverRandom());
                    case 'presets':
                      _editPresets();
                    case 'player':
                      unawaited(_openFullPlayer());
                    case 'driving':
                      _openDriving();
                    case 'settings':
                      _openSettings();
                  }
                },
              ),
              Expanded(
                child: loading
                    ? const _RadioHomeLoading()
                    : snapshot.hasError
                    ? _RadioHomeFailure(
                        onRetry: () => setState(
                          () => _initialization = widget.scope.initialize(),
                        ),
                      )
                    : AnimatedBuilder(
                        animation: widget.scope.repository,
                        builder: (context, _) => _RadioHomeContent(
                          scope: widget.scope,
                          onExplore: _openExplore,
                          onFavorites: _openFavorites,
                          onLibrary: _openLibrary,
                          onRecent: () =>
                              _push(RadioRecentScreen(scope: widget.scope)),
                          onSearch: () =>
                              _push(RadioSearchScreen(scope: widget.scope)),
                          onCategory: _openCategory,
                          onToggleFavorite: () =>
                              unawaited(_toggleCurrentFavorite()),
                          onPickPreset: (index) => unawaited(
                            showRadioPresetPicker(
                              context: context,
                              scope: widget.scope,
                              slotIndex: index,
                              onBrowse: _openExplore,
                            ),
                          ),
                          onEditPreset: (index) => unawaited(
                            showRadioPresetEdit(
                              context: context,
                              scope: widget.scope,
                              slotIndex: index,
                              onBrowse: _openExplore,
                            ),
                          ),
                          onOpenSleepTimer: _openSleepTimer,
                        ),
                      ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _RadioHomeHeader extends StatelessWidget {
  const _RadioHomeHeader({
    required this.loading,
    required this.repository,
    required this.onBack,
    required this.onExpand,
    required this.onAction,
  });

  final bool loading;
  final RadioRepository repository;
  final VoidCallback onBack;
  final VoidCallback onExpand;
  final ValueChanged<String> onAction;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final height = (58 + (textScale - 1) * 30).clamp(58.0, 88.0);
    return SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 100),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'إذاعة مآب',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AppFonts.primary,
                      color: context.appColors.primary,
                      fontSize: 25,
                      height: 1.05,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'رفيقك إلى تلاوات القرآن الكريم ...',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AppFonts.ui,
                      color: context.appColors.textSecondary,
                      fontSize: 11.5,
                      height: 1.05,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            Row(
              textDirection: TextDirection.ltr,
              children: [
                AnimatedBuilder(
                  animation: repository,
                  builder: (context, _) {
                    final refreshing =
                        repository.refreshState ==
                        RadioCatalogRefreshState.refreshing;
                    return PopupMenuButton<String>(
                      tooltip: 'المزيد',
                      enabled: !loading,
                      onSelected: onAction,
                      icon: const Icon(Icons.more_vert_rounded),
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: 'refresh',
                          enabled: !refreshing,
                          child: ListTile(
                            minTileHeight: 48,
                            leading: refreshing
                                ? const SizedBox.square(
                                    dimension: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.refresh_rounded),
                            title: const Text('تحديث فهرس الإذاعات'),
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'discover',
                          child: ListTile(
                            minTileHeight: 48,
                            leading: Icon(Icons.casino_rounded),
                            title: Text('اكتشف إذاعة'),
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'presets',
                          child: ListTile(
                            minTileHeight: 48,
                            leading: Icon(Icons.tune_rounded),
                            title: Text('تعديل المحطات المحفوظة'),
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'player',
                          child: ListTile(
                            minTileHeight: 48,
                            leading: Icon(Icons.headphones_rounded),
                            title: Text('المشغل الكامل'),
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'driving',
                          child: ListTile(
                            minTileHeight: 48,
                            leading: Icon(Icons.directions_car_rounded),
                            title: Text('وضع القيادة'),
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'settings',
                          child: ListTile(
                            minTileHeight: 48,
                            leading: Icon(Icons.settings_rounded),
                            title: Text('إعدادات الإذاعة'),
                          ),
                        ),
                      ],
                    );
                  },
                ),
                IconButton(
                  tooltip: 'فتح وضع الراديو',
                  onPressed: loading ? null : onExpand,
                  icon: const Icon(Icons.fullscreen_rounded),
                ),
                const Spacer(),
                IconButton.outlined(
                  tooltip: 'رجوع',
                  onPressed: onBack,
                  icon: const Icon(Icons.arrow_forward_rounded),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RadioHomeContent extends StatefulWidget {
  const _RadioHomeContent({
    required this.scope,
    required this.onExplore,
    required this.onFavorites,
    required this.onLibrary,
    required this.onRecent,
    required this.onSearch,
    required this.onCategory,
    required this.onToggleFavorite,
    required this.onPickPreset,
    required this.onEditPreset,
    required this.onOpenSleepTimer,
  });

  final RadioFeatureScope scope;
  final VoidCallback onExplore;
  final VoidCallback onFavorites;
  final VoidCallback onLibrary;
  final VoidCallback onRecent;
  final VoidCallback onSearch;
  final ValueChanged<RadioCategory> onCategory;
  final VoidCallback onToggleFavorite;
  final ValueChanged<int> onPickPreset;
  final ValueChanged<int> onEditPreset;
  final VoidCallback onOpenSleepTimer;

  @override
  State<_RadioHomeContent> createState() => _RadioHomeContentState();
}

class _RadioHomeContentState extends State<_RadioHomeContent> {
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _discoveryKey = GlobalKey();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToDiscovery() {
    final target = _discoveryKey.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      alignment: .04,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scope = widget.scope;
    final repository = scope.repository;
    final categories = RadioCategory.values
        .where((category) {
          if (category == RadioCategory.unclassified) return false;
          return (repository.categoryCounts[category] ?? 0) > 0;
        })
        .take(4)
        .toList(growable: false);
    final recent = repository.recentStations.take(4).toList(growable: false);
    final classics = _classicStations(repository);
    final maabSelections = _maabSelections(repository);
    final qiraat = repository.eligibleStations
        .where((station) => station.category == RadioCategory.qiraat)
        .take(4)
        .toList(growable: false);
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final horizontalPadding = viewportWidth > 800
        ? (viewportWidth - 760) / 2
        : viewportWidth <= 430
        ? 4.0
        : 20.0;
    final fadeColor = context.appColors.background;
    return Stack(
      children: [
        ListView(
          controller: _scrollController,
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            8,
            horizontalPadding,
            40,
          ),
          children: [
            Center(
              child: VintageRadioPanel(
                scope: scope,
                onPickPreset: widget.onPickPreset,
                onEditPreset: widget.onEditPreset,
                onOpenFavorites: widget.onFavorites,
                onToggleFavorite: widget.onToggleFavorite,
                onOpenSleepTimer: widget.onOpenSleepTimer,
              ),
            ),
            const SizedBox(height: 12),
            _DiscoveryAffordance(onTap: _scrollToDiscovery),
            const SizedBox(height: 12),
            SizedBox(
              key: _discoveryKey,
              child: RadioSearchBar(onTap: widget.onSearch),
            ),
            const SizedBox(height: 18),
            _QuickActions(
              onFavorites: widget.onFavorites,
              onLibrary: widget.onLibrary,
              onRecent: widget.onRecent,
              onExplore: widget.onExplore,
            ),
            const SizedBox(height: 26),
            RadioSectionHeader(
              title: 'استكشف الأقسام',
              onShowAll: widget.onExplore,
            ),
            const SizedBox(height: 12),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisExtent: 145,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
              ),
              itemCount: categories.length,
              itemBuilder: (context, index) {
                final category = categories[index];
                return RadioCategoryCard(
                  category: category,
                  count: repository.categoryCounts[category] ?? 0,
                  onTap: () => widget.onCategory(category),
                );
              },
            ),
            if (recent.isNotEmpty) ...[
              const SizedBox(height: 26),
              RadioSectionHeader(
                title: 'آخر استماع',
                onShowAll: widget.onRecent,
              ),
              const SizedBox(height: 10),
              _StationPreviewStrip(
                scope: scope,
                stations: recent,
                label: 'آخر استماع',
              ),
            ],
            if (classics.isNotEmpty) ...[
              const SizedBox(height: 26),
              RadioSectionHeader(
                title: 'مشايخ الزمن الجميل',
                onShowAll: () => widget.onCategory(RadioCategory.reciters),
              ),
              const SizedBox(height: 10),
              _StationPreviewStrip(
                scope: scope,
                stations: classics,
                label: 'مشايخ الزمن الجميل',
              ),
            ],
            if (maabSelections.isNotEmpty) ...[
              const SizedBox(height: 26),
              const RadioSectionHeader(title: 'مختارات مَآب'),
              const SizedBox(height: 10),
              _StationPreviewStrip(
                scope: scope,
                stations: maabSelections,
                label: 'مختارات مَآب',
              ),
            ],
            if (qiraat.isNotEmpty) ...[
              const SizedBox(height: 26),
              RadioSectionHeader(
                title: 'القراءات والروايات',
                onShowAll: () => widget.onCategory(RadioCategory.qiraat),
              ),
              const SizedBox(height: 10),
              _StationPreviewStrip(
                scope: scope,
                stations: qiraat,
                label: 'القراءات والروايات',
              ),
            ],
          ],
        ),
        // Bottom fade: content scrolling under the floating navigation
        // pill dissolves into the page background instead of showing
        // cut-off card tops above the pill at rest.
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            child: Container(
              // Keep the navigation transition below the discovery action.
              // The former 46px veil could wash out the label on short phones
              // when the cabinet ended close to the bottom of the viewport.
              height: 24,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [fadeColor.withValues(alpha: 0), fadeColor],
                  stops: const [0, 1],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  static List<RadioStation> _classicStations(RadioRepository repository) {
    const codes = [
      'mahmoud-husary',
      'muhammad-minshawi',
      'abdulbasit-abdulsamad',
      'mustafa-ismail',
      'mahmoud-banna',
      'muhammad-tablawi',
    ];
    final result = <RadioStation>[];
    for (final code in codes) {
      final stations = repository.stationsByReciterCode[code];
      if (stations != null && stations.isNotEmpty) result.add(stations.first);
    }
    return result;
  }

  static List<RadioStation> _maabSelections(RadioRepository repository) {
    const categories = [
      RadioCategory.featuredRecitations,
      RadioCategory.tafsirQuranSciences,
      RadioCategory.duaAdhkar,
      RadioCategory.seerahStories,
    ];
    final result = <RadioStation>[];
    for (final category in categories) {
      for (final station in repository.eligibleStations) {
        if (station.category == category) {
          result.add(station);
          break;
        }
      }
    }
    return result;
  }
}

class _DiscoveryAffordance extends StatelessWidget {
  const _DiscoveryAffordance({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      button: true,
      label: 'انزل لأسفل لاستكشاف الإذاعات',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.keyboard_double_arrow_down_rounded,
                color: colors.primary,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'انزل لأسفل لاستكشاف الإذاعات',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({
    required this.onFavorites,
    required this.onLibrary,
    required this.onRecent,
    required this.onExplore,
  });

  final VoidCallback onFavorites;
  final VoidCallback onLibrary;
  final VoidCallback onRecent;
  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: _QuickAction(
          label: 'المفضلة',
          icon: Icons.favorite_border_rounded,
          onTap: onFavorites,
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: _QuickAction(
          label: 'مكتبتي',
          icon: Icons.collections_bookmark_rounded,
          onTap: onLibrary,
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: _QuickAction(
          label: 'آخر استماع',
          icon: Icons.history_rounded,
          onTap: onRecent,
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: _QuickAction(
          label: 'كل الإذاعات',
          icon: Icons.apps_rounded,
          onTap: onExplore,
        ),
      ),
    ],
  );
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: colors.surfaceElevated,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 74),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: colors.primary, size: 22),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StationPreviewStrip extends StatelessWidget {
  const _StationPreviewStrip({
    required this.scope,
    required this.stations,
    required this.label,
  });

  final RadioFeatureScope scope;
  final List<RadioStation> stations;
  final String label;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 134,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: stations.length,
      separatorBuilder: (_, _) => const SizedBox(width: 9),
      itemBuilder: (context, index) => SizedBox(
        width: 178,
        child: _PreviewStationCard(
          scope: scope,
          station: stations[index],
          stations: stations,
          label: label,
        ),
      ),
    ),
  );
}

class _PreviewStationCard extends StatelessWidget {
  const _PreviewStationCard({
    required this.scope,
    required this.station,
    required this.stations,
    required this.label,
  });

  final RadioFeatureScope scope;
  final RadioStation station;
  final List<RadioStation> stations;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      button: true,
      label: radioStationDisplayName(station),
      onTap: () => unawaited(
        scope.playStation(station, scope: stations, scopeLabel: label),
      ),
      child: Material(
        color: colors.surfaceSoft,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(19),
          side: BorderSide(color: colors.outline.withValues(alpha: .52)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => unawaited(
            scope.playStation(station, scope: stations, scopeLabel: label),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.radio_rounded, color: colors.primary),
                const Spacer(),
                Text(
                  radioStationDisplayName(station),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  station.riwayahName ?? station.category.arabicLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall?.copyWith(color: colors.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RadioHomeLoading extends StatelessWidget {
  const _RadioHomeLoading();

  @override
  Widget build(BuildContext context) => Center(
    child: CircularProgressIndicator(color: context.appColors.primary),
  );
}

class _RadioHomeFailure extends StatelessWidget {
  const _RadioHomeFailure({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.radio_rounded, size: 48, color: context.appColors.primary),
          const SizedBox(height: 14),
          const Text(
            'تعذر تجهيز فهرس الإذاعات المحلي',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: onRetry, child: const Text('إعادة المحاولة')),
        ],
      ),
    ),
  );
}
