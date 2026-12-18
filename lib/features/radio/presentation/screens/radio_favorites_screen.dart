import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/data/radio_preferences_store.dart';
import 'package:tasbeh/features/radio/data/radio_search.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';
import 'package:tasbeh/features/radio/presentation/radio_collection_actions.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_screen_shell.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_library_components.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_station_tile.dart';
import '../radio_presentation_utils.dart';

/// Advanced favorites management: saved order with drag reordering plus
/// accessible move buttons, in-list search, preset assignment, and
/// add-to-collection. Removing a favorite clears its preset reference but
/// never removes it from collections and never interrupts playback.
class RadioFavoritesScreen extends StatelessWidget {
  const RadioFavoritesScreen({
    required this.scope,
    required this.onBrowse,
    super.key,
  });

  final RadioFeatureScope scope;
  final VoidCallback onBrowse;

  void _message(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _assignPreset(
    BuildContext context,
    RadioStation station,
  ) async {
    final repository = scope.repository;
    final slot = await showModalBottomSheet<int>(
      context: context,
      useSafeArea: true,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'تثبيت «${radioStationDisplayName(station)}» في زر محفوظ',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                sheetContext,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            for (
              var index = 0;
              index < RadioPreferencesStore.presetSlotCount;
              index++
            )
              ListTile(
                minTileHeight: 52,
                leading: Icon(
                  repository.presetStationIds[index] == station.stationId
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                ),
                title: Text(
                  radioStationDisplayNameOrNull(repository
                          .stationById(repository.presetStationIds[index] ?? ''))
                      ??
                      'زر محفوظ فارغ',
                ),
                onTap: () => Navigator.pop(sheetContext, index),
              ),
          ],
        ),
      ),
    );
    if (slot == null) return;
    try {
      await repository.assignPreset(
        slotIndex: slot,
        stationId: station.stationId,
      );
    } on Object {
      if (context.mounted) _message(context, 'تعذر تثبيت الإذاعة');
    }
  }

  Future<void> _reorder(
    BuildContext context,
    List<String> ids,
    int oldIndex,
    int newIndex,
  ) async {
    final reordered = [...ids];
    if (newIndex < 0 || newIndex >= reordered.length) return;
    final moved = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, moved);
    try {
      // The repository validates the ordering against actual favorite IDs;
      // unavailable references keep their positions.
      await scope.repository.reorderFavorites(reordered);
    } on Object {
      if (context.mounted) {
        _message(context, 'تعذر تغيير ترتيب المفضلة');
      }
    }
  }

  Future<void> _removeFavorite(BuildContext context, String stationId) async {
    try {
      // Preset references are cleared by the store; collections and
      // active playback are untouched.
      await scope.repository.removeFavorite(stationId);
    } on Object {
      if (context.mounted) _message(context, 'تعذر إزالة الإذاعة من المفضلة');
    }
  }

  @override
  Widget build(BuildContext context) {
    return RadioFavoritesBody(
      scope: scope,
      onBrowse: onBrowse,
      onAssignPreset: (station) => unawaited(_assignPreset(context, station)),
      onReorder: (ids, oldIndex, newIndex) =>
          unawaited(_reorder(context, ids, oldIndex, newIndex)),
      onRemove: (stationId) => unawaited(_removeFavorite(context, stationId)),
    );
  }
}

class RadioFavoritesBody extends StatefulWidget {
  const RadioFavoritesBody({
    required this.scope,
    required this.onBrowse,
    required this.onAssignPreset,
    required this.onReorder,
    required this.onRemove,
    super.key,
  });

  final RadioFeatureScope scope;
  final VoidCallback onBrowse;
  final ValueChanged<RadioStation> onAssignPreset;
  final void Function(List<String> ids, int oldIndex, int newIndex) onReorder;
  final ValueChanged<String> onRemove;

  @override
  State<RadioFavoritesBody> createState() => _RadioFavoritesBodyState();
}

class _RadioFavoritesBodyState extends State<RadioFavoritesBody> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repository = widget.scope.repository;
    final ids = repository.favoriteStationIds;
    final searchHits = _query.trim().isEmpty
        ? null
        : RadioSearch.search(stations: repository.favoriteStations, query: _query)
              .map((station) => station.stationId)
              .toSet();
    final visibleIds = searchHits == null
        ? ids
        : ids.where(searchHits.contains).toList(growable: false);
    final pinned = repository.presetStationIds.whereType<String>().toSet();
    return AnimatedBuilder(
      animation: repository,
      builder: (context, _) => RadioScreenShell(
        title: 'المفضلة',
        subtitle: ids.isEmpty
            ? 'لا توجد إذاعات مفضلة بعد'
            : searchHits == null
            ? '${ids.length} إذاعة محفوظة'
            : '${visibleIds.length} من ${ids.length} إذاعة',
        body: ids.isEmpty
            ? _FavoritesEmpty(onBrowse: widget.onBrowse)
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 4),
                    child: TextField(
                      key: const ValueKey('radio-favorites-search'),
                      controller: _searchController,
                      textDirection: TextDirection.rtl,
                      decoration: InputDecoration(
                        hintText: 'ابحث في مفضلاتك',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _query.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'مسح البحث',
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _query = '');
                                },
                                icon: const Icon(Icons.close_rounded),
                              ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onChanged: (value) => setState(() => _query = value),
                    ),
                  ),
                  Expanded(
                    // Search mode keeps the saved order visible without drag
                    // affordances; ordering edits act on the full list.
                    child: _query.trim().isNotEmpty
                        ? _FavoritesList(
                            scope: widget.scope,
                            ids: visibleIds,
                            pinned: pinned,
                            onAssignPreset: widget.onAssignPreset,
                            onRemove: widget.onRemove,
                          )
                        : ReorderableListView.builder(
                            padding: const EdgeInsets.fromLTRB(20, 4, 20, 36),
                            buildDefaultDragHandles: false,
                            onReorderItem: (oldIndex, newIndex) => widget.onReorder(
                              ids,
                              oldIndex,
                              newIndex,
                            ),
                            itemCount: visibleIds.length,
                            proxyDecorator: (child, index, animation) =>
                                Material(
                                  borderRadius: BorderRadius.circular(18),
                                  elevation: 4,
                                  child: child,
                                ),
                            itemBuilder: (context, index) {
                              final id = visibleIds[index];
                              return ReorderableDragStartListener(
                                key: ValueKey('radio-favorite-$id'),
                                index: ids.indexOf(id),
                                child: _FavoriteRow(
                                  scope: widget.scope,
                                  stationId: id,
                                  pinned: pinned.contains(id),
                                  showMoves: true,
                                  canMoveUp: index > 0,
                                  canMoveDown: index < visibleIds.length - 1,
                                  onMoveUp: () => widget.onReorder(
                                    ids,
                                    ids.indexOf(id),
                                    ids.indexOf(id) - 1,
                                  ),
                                  onMoveDown: () => widget.onReorder(
                                    ids,
                                    ids.indexOf(id),
                                    ids.indexOf(id) + 1,
                                  ),
                                  onAssignPreset: widget.onAssignPreset,
                                  onRemove: widget.onRemove,
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _FavoriteRow extends StatelessWidget {
  const _FavoriteRow({
    required this.scope,
    required this.stationId,
    required this.pinned,
    required this.showMoves,
    required this.canMoveUp,
    required this.canMoveDown,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onAssignPreset,
    required this.onRemove,
  });

  final RadioFeatureScope scope;
  final String stationId;
  final bool pinned;
  final bool showMoves;
  final bool canMoveUp;
  final bool canMoveDown;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
  final ValueChanged<RadioStation> onAssignPreset;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) {
    final station = scope.repository.stationById(stationId);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (pinned)
            const Padding(
              padding: EdgeInsetsDirectional.only(start: 6, bottom: 6),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: RadioPinnedChip(),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: station == null
                    ? _UnavailableFavorite(onRemove: () => onRemove(stationId))
                    : RadioStationTile(
                        scope: scope,
                        station: station,
                        tuningScope: scope.repository.favoriteStations,
                        scopeLabel: 'المفضلة',
                        onAddToCollection: () => unawaited(
                          showRadioAddToCollectionSheet(
                            context: context,
                            scope: scope,
                            station: station,
                          ),
                        ),
                      ),
              ),
              _FavoriteRowActions(
                station: station,
                showMoves: showMoves,
                canMoveUp: canMoveUp,
                canMoveDown: canMoveDown,
                onMoveUp: onMoveUp,
                onMoveDown: onMoveDown,
                onAssignPreset: onAssignPreset,
                onRemove: () => onRemove(stationId),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FavoriteRowActions extends StatelessWidget {
  const _FavoriteRowActions({
    required this.station,
    required this.showMoves,
    required this.canMoveUp,
    required this.canMoveDown,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onAssignPreset,
    required this.onRemove,
  });

  final RadioStation? station;
  final bool showMoves;
  final bool canMoveUp;
  final bool canMoveDown;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
  final ValueChanged<RadioStation> onAssignPreset;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final tokens = RadioVisualTokens.of(context);
    return Container(
      margin: const EdgeInsetsDirectional.only(start: 6),
      decoration: BoxDecoration(
        color: colors.surfaceSoft.withValues(alpha: .65),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tokens.brass.withValues(alpha: .28)),
      ),
      child: SizedBox(
        width: 80,
        child: Wrap(
      children: [
        if (showMoves) ...[
          SizedBox.square(
            dimension: 38,
            child: IconButton(
              tooltip: 'نقل لأعلى',
              onPressed: canMoveUp ? onMoveUp : null,
              iconSize: 18,
              icon: const Icon(Icons.arrow_upward_rounded),
            ),
          ),
          SizedBox.square(
            dimension: 38,
            child: IconButton(
              tooltip: 'نقل لأسفل',
              onPressed: canMoveDown ? onMoveDown : null,
              iconSize: 18,
              icon: const Icon(Icons.arrow_downward_rounded),
            ),
          ),
        ],
        SizedBox.square(
          dimension: 38,
          child: IconButton(
            tooltip: 'تثبيت في زر محفوظ',
            onPressed: station == null ? null : () => onAssignPreset(station!),
            iconSize: 18,
            icon: const Icon(Icons.push_pin_outlined),
          ),
        ),
        SizedBox.square(
          dimension: 38,
          child: IconButton(
            tooltip: 'إزالة من المفضلة',
            onPressed: onRemove,
            iconSize: 18,
            icon: const Icon(Icons.remove_circle_outline_rounded),
          ),
        ),
      ],
        ),
      ),
    );
  }
}

class _FavoritesList extends StatelessWidget {
  const _FavoritesList({
    required this.scope,
    required this.ids,
    required this.pinned,
    required this.onAssignPreset,
    required this.onRemove,
  });

  final RadioFeatureScope scope;
  final List<String> ids;
  final Set<String> pinned;
  final ValueChanged<RadioStation> onAssignPreset;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) => ListView.builder(
    padding: const EdgeInsets.fromLTRB(20, 4, 20, 36),
    itemCount: ids.length,
    itemBuilder: (context, index) => _FavoriteRow(
      scope: scope,
      stationId: ids[index],
      pinned: pinned.contains(ids[index]),
      showMoves: false,
      canMoveUp: false,
      canMoveDown: false,
      onMoveUp: () {},
      onMoveDown: () {},
      onAssignPreset: onAssignPreset,
      onRemove: onRemove,
    ),
  );
}

class _UnavailableFavorite extends StatelessWidget {
  const _UnavailableFavorite({required this.onRemove});

  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      enabled: false,
      label: 'إذاعة مفضلة غير متاحة حاليًا',
      child: Material(
        color: colors.surfaceSoft,
        borderRadius: BorderRadius.circular(18),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: colors.outline.withValues(alpha: .54)),
        ),
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: 13,
            vertical: 12,
          ),
          child: Row(
            children: [
              Icon(
                Icons.radio_button_off_rounded,
                size: 22,
                color: colors.textSecondary,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  'إذاعة مفضلة غير متاحة حاليًا',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: colors.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              SizedBox.square(
                dimension: 38,
                child: IconButton(
                  tooltip: 'إزالة من المفضلة',
                  onPressed: onRemove,
                  iconSize: 18,
                  icon: const Icon(Icons.remove_circle_outline_rounded),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FavoritesEmpty extends StatelessWidget {
  const _FavoritesEmpty({required this.onBrowse});

  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context) => RadioLibraryEmptyState(
    icon: Icons.favorite_rounded,
    title: 'لا توجد إذاعات مفضلة بعد',
    body: 'أضف الإذاعات التي تحبها لتشغيلها بسرعة وتثبيتها في المحطات المحفوظة.',
    primaryLabel: 'استكشف الإذاعات',
    onPrimary: onBrowse,
  );
}
