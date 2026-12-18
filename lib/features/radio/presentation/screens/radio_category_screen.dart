import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/data/radio_search.dart';
import 'package:tasbeh/features/radio/domain/radio_category.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/radio_routes.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_reciter_screen.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_screen_shell.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_filter_sheet.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_reciter_card.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_search_bar.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_category_artwork.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_station_tile.dart';
import '../radio_presentation_utils.dart';

class RadioCategoryScreen extends StatefulWidget {
  const RadioCategoryScreen({
    required this.scope,
    required this.category,
    super.key,
  });

  final RadioFeatureScope scope;
  final RadioCategory category;

  @override
  State<RadioCategoryScreen> createState() => _RadioCategoryScreenState();
}

class _RadioCategoryScreenState extends State<RadioCategoryScreen> {
  final _search = TextEditingController();
  RadioFilterSelection _filters = const RadioFilterSelection();
  bool _grid = false;

  String get _displayScope => 'category:${widget.category.providerCode}';

  bool get _groupsReciters => switch (widget.category) {
    RadioCategory.reciters ||
    RadioCategory.qiraat ||
    RadioCategory.featuredRecitations => true,
    _ => false,
  };

  @override
  void initState() {
    super.initState();
    _search.addListener(_changed);
    unawaited(_loadDisplayMode());
  }

  Future<void> _loadDisplayMode() async {
    final mode = await widget.scope.repository.displayMode(_displayScope);
    if (mounted) setState(() => _grid = mode == 'grid');
  }

  @override
  void dispose() {
    _search
      ..removeListener(_changed)
      ..dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  List<RadioStation> get _stations => RadioSearch.search(
    stations: widget.scope.repository.eligibleStations,
    query: _search.text,
    category: widget.category,
    reciterCode: _filters.reciterCode,
    riwayahCode: _filters.riwayahCode,
  );

  Future<void> _setGrid(bool value) async {
    setState(() => _grid = value);
    await widget.scope.repository.setDisplayMode(
      scope: _displayScope,
      mode: value ? 'grid' : 'list',
    );
  }

  Future<void> _showFilters() async {
    final result = await showRadioFilterSheet(
      context: context,
      stations: widget.scope.repository.eligibleStations
          .where((station) => station.category == widget.category)
          .toList(growable: false),
      initial: RadioFilterSelection(
        category: widget.category,
        reciterCode: _filters.reciterCode,
        riwayahCode: _filters.riwayahCode,
      ),
    );
    if (result != null && mounted) {
      setState(
        () => _filters = RadioFilterSelection(
          reciterCode: result.reciterCode,
          riwayahCode: result.riwayahCode,
        ),
      );
    }
  }

  Map<String, List<RadioStation>> _groups(List<RadioStation> stations) {
    final result = <String, List<RadioStation>>{};
    for (final station in stations) {
      final code = station.reciterCode;
      if (code == null || code.isEmpty) continue;
      result.putIfAbsent(code, () => []).add(station);
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final stations = _stations;
    final groups = _groupsReciters
        ? _groups(stations)
        : const <String, List<RadioStation>>{};
    final groupedIds = groups.values
        .expand((items) => items)
        .map((station) => station.stationId)
        .toSet();
    final independent = stations
        .where((station) => !groupedIds.contains(station.stationId))
        .toList(growable: false);
    return RadioScreenShell(
      title: widget.category.arabicLabel,
      subtitle: '${stations.length} إذاعة متاحة',
      actions: [
        if (!_groupsReciters)
          IconButton(
            tooltip: _grid ? 'عرض القائمة' : 'عرض الشبكة',
            onPressed: () => unawaited(_setGrid(!_grid)),
            icon: Icon(
              _grid ? Icons.view_list_rounded : Icons.grid_view_rounded,
            ),
          ),
      ],
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            sliver: SliverToBoxAdapter(
              child: _CategoryHero(
                category: widget.category,
                count: stations.length,
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            sliver: SliverToBoxAdapter(
              child: RadioSearchBar(
                controller: _search,
                onFilter: _showFilters,
              ),
            ),
          ),
          if (groups.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  final entry = groups.entries.elementAt(index);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: RadioReciterCard(
                      reciterName:
                          entry.value.first.reciterName ??
                          radioStationDisplayName(entry.value.first),
                      stations: entry.value,
                      onTap: () => Navigator.of(context).push(
                        radioFadeRoute(
                          RadioReciterScreen(
                            scope: widget.scope,
                            reciterCode: entry.key,
                          ),
                        ),
                      ),
                    ),
                  );
                }, childCount: groups.length),
              ),
            ),
          if (groups.isEmpty || independent.isNotEmpty)
            _grid && !_groupsReciters
                ? SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 36),
                    sliver: SliverGrid(
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            mainAxisExtent: 154,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                          ),
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final station = stations[index];
                        return _StationGridCard(
                          scope: widget.scope,
                          station: station,
                          stations: stations,
                          scopeLabel: widget.category.arabicLabel,
                        );
                      }, childCount: stations.length),
                    ),
                  )
                : SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 36),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final list = groups.isEmpty ? stations : independent;
                          final station = list[index];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 9),
                            child: RadioStationTile(
                              scope: widget.scope,
                              station: station,
                              tuningScope: stations,
                              scopeLabel: widget.category.arabicLabel,
                            ),
                          );
                        },
                        childCount: groups.isEmpty
                            ? stations.length
                            : independent.length,
                      ),
                    ),
                  ),
          if (stations.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: Text('لا توجد نتائج في هذا القسم')),
            ),
        ],
      ),
    );
  }
}

class _StationGridCard extends StatelessWidget {
  const _StationGridCard({
    required this.scope,
    required this.station,
    required this.stations,
    required this.scopeLabel,
  });

  final RadioFeatureScope scope;
  final RadioStation station;
  final List<RadioStation> stations;
  final String scopeLabel;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: scope,
    builder: (context, _) {
      final colors = context.appColors;
      final selected = scope.selectedStation?.stationId == station.stationId;
      final active = selected && scope.playbackState.hasActivePlaybackIntent;
      final tokens = RadioVisualTokens.of(context);
      return Material(
        color: selected ? colors.primaryContainer : colors.surfaceElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: selected
                ? tokens.brass
                : tokens.brass.withValues(alpha: .30),
            width: selected ? 1.4 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => unawaited(
            active
                ? scope.togglePrimary()
                : scope.playStation(
                    station,
                    scope: stations,
                    scopeLabel: scopeLabel,
                  ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  active
                      ? Icons.graphic_eq_rounded
                      : Icons.play_arrow_rounded,
                  color: tokens.outsideCabinet,
                  size: 27,
                ),
                const Spacer(),
                Text(
                  radioStationDisplayName(station),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppFonts.thmanyahSans,
                    color: colors.textPrimary,
                    fontSize: 15,
                    height: 1.3,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  station.country ?? station.riwayahName ?? station.category.arabicLabel,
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
      );
    },
  );
}


/// Editorial cover band for the category: its procedural artwork with
/// the category title set on the cover.
class _CategoryHero extends StatelessWidget {
  const _CategoryHero({required this.category, required this.count});

  final RadioCategory category;
  final int count;

  @override
  Widget build(BuildContext context) {
    final art = RadioCategoryArt.of(category);
    return Semantics(
      container: true,
      label: '${category.arabicLabel}، $count إذاعة متاحة',
      excludeSemantics: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: SizedBox(
          height: 132,
          child: RadioCategoryArtwork(
            category: category,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.center,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x00000000), Color(0x4D000000)],
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Spacer(),
                    Container(
                      width: 34,
                      height: 2.4,
                      decoration: BoxDecoration(
                        color: art.ink,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      category.arabicLabel,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppFonts.display,
                        color: Color(0xFFF6F1E0),
                        fontSize: 26,
                        height: 1.25,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$count إذاعة متاحة',
                      style: TextStyle(
                        fontFamily: AppFonts.ui,
                        color: const Color(0xFFF6F1E0).withValues(alpha: .85),
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
