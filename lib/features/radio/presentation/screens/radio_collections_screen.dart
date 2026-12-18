import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/domain/radio_collection.dart';
import 'package:tasbeh/features/radio/presentation/radio_collection_actions.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/radio_routes.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_collection_detail_screen.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_screen_shell.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_category_artwork.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_library_components.dart';

/// Personal collections list with complete local management: create,
/// rename, delete (with confirmation), and open. Deleting a collection
/// never deletes favorites, other collections, or catalog records.
class RadioCollectionsScreen extends StatelessWidget {
  const RadioCollectionsScreen({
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

  Future<void> _createCollection(BuildContext context) async {
    final name = await promptRadioCollectionName(
      context,
      title: 'مجموعة جديدة',
    );
    if (name == null || name.isEmpty) return;
    try {
      await scope.repository.createCollection(name: name);
    } on Object {
      if (context.mounted) _message(context, 'تعذر إنشاء المجموعة');
    }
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
      // Deleting never interrupts active playback; it only removes the
      // local ordered references.
      await scope.repository.deleteCollection(collectionId: collection.id);
    } on Object {
      if (context.mounted) _message(context, 'تعذر حذف المجموعة');
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: scope.repository,
    builder: (context, _) {
      final collections = scope.repository.collections;
      return RadioScreenShell(
        title: 'مجموعاتي',
        subtitle: collections.isEmpty
            ? 'نظّم إذاعاتك في مجموعات خاصة'
            : '${collections.length} مجموعة',
        actions: [
          IconButton(
            key: const ValueKey('radio-collections-create'),
            tooltip: 'إنشاء مجموعة',
            onPressed: () => unawaited(_createCollection(context)),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
        body: collections.isEmpty
            ? _CollectionsEmpty(
              onCreate: () => unawaited(_createCollection(context)),
              onBrowse: onBrowse,
            )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 36),
                itemCount: collections.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final collection = collections[index];
                  return _CollectionCard(
                    collection: collection,
                    onTap: () => Navigator.of(context).push(
                      radioFadeRoute(
                        RadioCollectionDetailScreen(
                          scope: scope,
                          collectionId: collection.id,
                          onBrowse: onBrowse,
                        ),
                      ),
                    ),
                    onRename: () =>
                        unawaited(_renameCollection(context, collection)),
                    onDelete: () =>
                        unawaited(_deleteCollection(context, collection)),
                  );
                },
              ),
      );
    },
  );
}

class _CollectionCard extends StatelessWidget {
  const _CollectionCard({
    required this.collection,
    required this.onTap,
    required this.onRename,
    required this.onDelete,
  });

  final RadioCollection collection;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final tokens = RadioVisualTokens.of(context);
    final cover = radioCollectionCoverCategory(collection.name);
    return Semantics(
      button: true,
      label: '${collection.name}، ${collection.stationIds.length} إذاعة',
      child: Material(
        color: colors.surfaceElevated,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: tokens.brass.withValues(alpha: .35)),
        ),
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 92),
            child: Row(
              children: [
                // Shelf spine: procedural cover with a brass edge.
                SizedBox(
                  width: 72,
                  height: 92,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      RadioCategoryArtwork(category: cover),
                      PositionedDirectional(
                        end: 0,
                        top: 0,
                        bottom: 0,
                        child: Container(width: 2.5, color: tokens.brass),
                      ),
                      Center(
                        child: Icon(
                          Icons.library_music_rounded,
                          color: tokens.brassHighlight,
                          size: 26,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          collection.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppFonts.thmanyahSans,
                            fontSize: 17,
                            height: 1.25,
                            fontWeight: FontWeight.w700,
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          collection.stationIds.isEmpty
                              ? 'مجموعة فارغة — أضف إذاعاتك'
                              : '${collection.stationIds.length} إذاعة بترتيبك الخاص',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'خيارات المجموعة',
                  onSelected: (action) {
                    if (action == 'rename') onRename();
                    if (action == 'delete') onDelete();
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
            ),
          ),
        ),
      ),
    );
  }
}

class _CollectionsEmpty extends StatelessWidget {
  const _CollectionsEmpty({required this.onCreate, required this.onBrowse});

  final VoidCallback onCreate;
  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context) => RadioLibraryEmptyState(
    icon: Icons.library_music_rounded,
    title: 'لا توجد مجموعات بعد',
    body: 'أنشئ مجموعة وضمّ إليها إذاعاتك المفضلة بترتيبك الخاص، كرفّ في مكتبتك.',
    primaryLabel: 'إنشاء مجموعة',
    onPrimary: onCreate,
    secondaryLabel: 'استكشف الإذاعات',
    onSecondary: onBrowse,
  );
}
