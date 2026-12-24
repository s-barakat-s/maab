import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/domain/radio_collection.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';
import 'package:tasbeh/features/radio/presentation/radio_collection_actions.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_screen_shell.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_category_artwork.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_library_components.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_station_tile.dart';

/// One personal collection: ordered station references with complete local
/// management. Playing from the collection establishes the collection's
/// ordered eligible scope; unavailable members stay visible but cannot
/// play. Editing never interrupts active playback.
class RadioCollectionDetailScreen extends StatelessWidget {
  const RadioCollectionDetailScreen({
    required this.scope,
    required this.collectionId,
    required this.onBrowse,
    super.key,
  });

  final RadioFeatureScope scope;
  final String collectionId;
  final VoidCallback onBrowse;

  RadioCollection? get _collection {
    for (final collection in scope.repository.collections) {
      if (collection.id == collectionId) return collection;
    }
    return null;
  }

  void _message(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _renameCollection(
    BuildContext context,
    RadioCollection collection,
  ) async {
    final name = await promptRadioCollectionName(
      context,
      initialName: collection.name,
    );
    if (name == null || name.isEmpty || name == collection.name) return;
    try {
      await scope.repository.renameCollection(
        collectionId: collection.id,
        name: name,
      );
    } on Object {
      if (context.mounted) _message(context, 'تعذر إعادة تسمية المجموعة');
    }
  }

  Future<void> _deleteCollection(
    BuildContext context,
    RadioCollection collection,
  ) async {
    final confirmed = await confirmRadioCollectionDeletion(
      context,
      collection.name,
    );
    if (!confirmed) return;
    try {
      await scope.repository.deleteCollection(collectionId: collection.id);
      if (context.mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    } on Object {
      if (context.mounted) _message(context, 'تعذر حذف المجموعة');
    }
  }

  Future<void> _addStations(BuildContext context, RadioCollection collection) {
    return showRadioStationPickerSheet(
      context: context,
      scope: scope,
      collectionName: collection.name,
      onPicked: (station) => unawaited(
        scope.repository
            .addStationToCollection(
              collectionId: collection.id,
              stationId: station.stationId,
            )
            .catchError((Object _) {}),
      ),
    );
  }

  Future<void> _reorder(
    BuildContext context,
    RadioCollection collection,
    int oldIndex,
    int newIndex,
  ) async {
    final ids = [...collection.stationIds];
    if (newIndex < 0 || newIndex >= ids.length) return;
    final moved = ids.removeAt(oldIndex);
    ids.insert(newIndex, moved);
    try {
      await scope.repository.reorderCollectionStations(
        collectionId: collection.id,
        orderedStationIds: ids,
      );
    } on Object {
      if (context.mounted) {
        _message(context, 'تعذر تغيير ترتيب الإذاعات في المجموعة');
      }
    }
  }

  Future<void> _removeStation(
    BuildContext context,
    RadioCollection collection,
    String stationId,
  ) async {
    try {
      await scope.repository.removeStationFromCollection(
        collectionId: collection.id,
        stationId: stationId,
      );
    } on Object {
      if (context.mounted) _message(context, 'تعذر إزالة الإذاعة من المجموعة');
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: scope.repository,
    builder: (context, _) {
      final collection = _collection;
      if (collection == null) {
        // The collection was deleted elsewhere; leave gracefully.
        return const RadioScreenShell(
          title: 'مجموعة',
          body: Center(child: Text('هذه المجموعة لم تعد موجودة')),
        );
      }
      final repository = scope.repository;
      final stations = collection.stationIds
          .map(repository.stationById)
          .whereType<RadioStation>()
          .toList(growable: false);
      return RadioScreenShell(
        title: collection.name,
        subtitle: '${collection.stationIds.length} إذاعة',
        actions: [
          IconButton(
            key: const ValueKey('radio-collection-add'),
            tooltip: 'إضافة إذاعة إلى المجموعة',
            onPressed: () => unawaited(_addStations(context, collection)),
            icon: const Icon(Icons.playlist_add_rounded),
          ),
          PopupMenuButton<String>(
            tooltip: 'خيارات المجموعة',
            onSelected: (action) {
              if (action == 'rename') {
                unawaited(_renameCollection(context, collection));
              } else if (action == 'delete') {
                unawaited(_deleteCollection(context, collection));
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'rename',
                child: ListTile(
                  minTileHeight: 44,
                  dense: true,
                  leading: Icon(Icons.edit_rounded),
                  title: Text('إعادة تسمية'),
                ),
              ),
              const PopupMenuItem(
                value: 'delete',
                child: ListTile(
                  minTileHeight: 44,
                  dense: true,
                  leading: Icon(Icons.delete_outline_rounded),
                  title: Text('حذف المجموعة'),
                ),
              ),
            ],
          ),
        ],
        body: collection.stationIds.isEmpty
            ? _CollectionDetailEmpty(
                collectionName: collection.name,
                onAdd: () => unawaited(_addStations(context, collection)),
                onBrowse: onBrowse,
              )
            : Column(
                children: [
                  _CollectionHeader(collection: collection),
                  Expanded(
                    child: ReorderableListView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 36),
                      buildDefaultDragHandles: false,
                      onReorderItem: (oldIndex, newIndex) => unawaited(
                        _reorder(context, collection, oldIndex, newIndex),
                      ),
                      itemCount: collection.stationIds.length,
                      proxyDecorator: (child, index, animation) => Material(
                        borderRadius: BorderRadius.circular(18),
                        elevation: 4,
                        child: child,
                      ),
                      itemBuilder: (context, index) {
                        final id = collection.stationIds[index];
                        final station = repository.stationById(id);
                        // Whole-row long-press drag plus the accessible move
                        // buttons below.
                        return ReorderableDragStartListener(
                          key: ValueKey('radio-collection-item-$id'),
                          index: index,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: station == null
                                      ? _UnavailableMember(
                                          onRemove: () => unawaited(
                                            _removeStation(
                                              context,
                                              collection,
                                              id,
                                            ),
                                          ),
                                        )
                                      : RadioStationTile(
                                          scope: scope,
                                          station: station,
                                          tuningScope: stations,
                                          scopeLabel: collection.name,
                                        ),
                                ),
                                _MemberMoveColumn(
                                  canMoveUp: index > 0,
                                  canMoveDown:
                                      index < collection.stationIds.length - 1,
                                  onMoveUp: () => unawaited(
                                    _reorder(
                                      context,
                                      collection,
                                      index,
                                      index - 1,
                                    ),
                                  ),
                                  onMoveDown: () => unawaited(
                                    _reorder(
                                      context,
                                      collection,
                                      index,
                                      index + 1,
                                    ),
                                  ),
                                  onRemove: () => unawaited(
                                    _removeStation(context, collection, id),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
      );
    },
  );
}

class _CollectionHeader extends StatelessWidget {
  const _CollectionHeader({required this.collection});

  final RadioCollection collection;

  @override
  Widget build(BuildContext context) {
    final tokens = RadioVisualTokens.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 14),
      child: Container(
        height: 104,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: tokens.brass.withValues(alpha: .55)),
          boxShadow: [
            BoxShadow(
              color: tokens.enclosureShadow.withValues(alpha: .22),
              blurRadius: 12,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: RadioCategoryArtwork(
          category: radioCollectionCoverCategory(collection.name),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(18, 14, 18, 14),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 28,
                  height: 2.4,
                  decoration: BoxDecoration(
                    color: tokens.brassHighlight,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  collection.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppFonts.primary,
                    fontSize: 24,
                    height: 1.15,
                    fontWeight: FontWeight.w700,
                    color: tokens.lcdText,
                  ),
                ),
                Text(
                  '${collection.stationIds.length} إذاعة بترتيبك الخاص',
                  style: TextStyle(
                    fontFamily: AppFonts.ui,
                    fontSize: 12,
                    color: tokens.lcdMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Accessible alternative to drag reordering plus per-member removal.
/// The 48-logical-pixel buttons satisfy minimum touch targets.
class _MemberMoveColumn extends StatelessWidget {
  const _MemberMoveColumn({
    required this.canMoveUp,
    required this.canMoveDown,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onRemove,
  });

  final bool canMoveUp;
  final bool canMoveDown;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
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
            SizedBox.square(
              dimension: 38,
              child: IconButton(
                tooltip: 'إزالة من المجموعة',
                onPressed: onRemove,
                iconSize: 18,
                color: colors.textSecondary,
                icon: const Icon(Icons.remove_circle_outline_rounded),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Saved reference whose station is currently unavailable: it stays
/// visible and ordered but cannot play.
class _UnavailableMember extends StatelessWidget {
  const _UnavailableMember({required this.onRemove});

  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      enabled: false,
      label: 'إذاعة غير متاحة حاليًا',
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
                  'إذاعة غير متاحة حاليًا',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: colors.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              SizedBox.square(
                dimension: 38,
                child: IconButton(
                  tooltip: 'إزالة من المجموعة',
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

class _CollectionDetailEmpty extends StatelessWidget {
  const _CollectionDetailEmpty({
    required this.collectionName,
    required this.onAdd,
    required this.onBrowse,
  });

  final String collectionName;
  final VoidCallback onAdd;
  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context) => RadioLibraryEmptyState(
    icon: Icons.playlist_add_rounded,
    category: radioCollectionCoverCategory(collectionName),
    title: 'مجموعة «$collectionName» فارغة',
    body: 'أضف أي إذاعة متاحة إلى المجموعة بترتيبك الخاص.',
    primaryLabel: 'إضافة إذاعة',
    onPrimary: onAdd,
    secondaryLabel: 'استكشف الإذاعات',
    onSecondary: onBrowse,
  );
}
