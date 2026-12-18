import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/data/radio_search.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/radio_presentation_utils.dart';

/// Prompts for a personal collection display name.
///
/// Names are trimmed and must be non-empty; Arabic and mixed-language names
/// are fully supported. Returns null when cancelled.
Future<String?> promptRadioCollectionName(
  BuildContext context, {
  String? initialName,
  String title = 'اسم المجموعة',
}) {
  final controller = TextEditingController(text: initialName ?? '');
  final formKey = GlobalKey<FormState>();
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: Text(title),
        content: Form(
          key: formKey,
          child: TextFormField(
            key: const ValueKey('radio-collection-name-input'),
            controller: controller,
            autofocus: true,
            maxLength: 60,
            decoration: const InputDecoration(
              labelText: 'اسم المجموعة',
              border: OutlineInputBorder(),
            ),
            validator: (value) {
              final trimmed = value?.trim() ?? '';
              if (trimmed.isEmpty) return 'أدخل اسمًا للمجموعة';
              return null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            key: const ValueKey('radio-collection-name-apply'),
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              Navigator.pop(dialogContext, controller.text.trim());
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    ),
  );
}

/// Confirms destructive collection deletion. Collection deletion never
/// deletes favorite stations, other collections, or catalog records.
Future<bool> confirmRadioCollectionDeletion(
  BuildContext context,
  String collectionName,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: const Text('حذف المجموعة'),
        content: Text(
          'سيُحذف "$collectionName" وترتيب إذاعاتها. '
          'لن تُحذف أي إذاعة من المفضلة أو الفهرس.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    ),
  );
  return confirmed ?? false;
}

/// Picks a collection to add [station] to, or creates a new one inline.
///
/// Stations already in a collection keep that row visible but disabled so
/// duplicate membership is impossible.
Future<void> showRadioAddToCollectionSheet({
  required BuildContext context,
  required RadioFeatureScope scope,
  required RadioStation station,
}) async {
  final repository = scope.repository;
  final selected = await showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (sheetContext) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: .58,
      minChildSize: .42,
      maxChildSize: .9,
      builder: (context, scrollController) {
        final collections = repository.collections;
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  'إضافة «${radioStationDisplayName(station)}» إلى مجموعة',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
            ),
            Expanded(
              child: collections.isEmpty
                  ? const _NoCollectionsYet()
                  : ListView.builder(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                      itemCount: collections.length,
                      itemBuilder: (context, index) {
                        final collection = collections[index];
                        final alreadyMember = collection.stationIds.contains(
                          station.stationId,
                        );
                        return ListTile(
                          minTileHeight: 58,
                          leading: Icon(
                            alreadyMember
                                ? Icons.check_circle_rounded
                                : Icons.library_music_rounded,
                            color: alreadyMember
                                ? context.appColors.primary
                                : null,
                          ),
                          title: Text(collection.name),
                          subtitle: Text(
                            '${collection.stationIds.length} إذاعة'
                            '${alreadyMember ? ' · موجودة في المجموعة' : ''}',
                          ),
                          enabled: !alreadyMember,
                          onTap: alreadyMember
                              ? null
                              : () => Navigator.pop(sheetContext, collection.id),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 18),
              child: OutlinedButton.icon(
                key: const ValueKey('radio-add-collection-new'),
                onPressed: () => Navigator.pop(sheetContext, '__new__'),
                icon: const Icon(Icons.add_rounded),
                label: const Text('مجموعة جديدة'),
              ),
            ),
          ],
        );
      },
    ),
  );
  if (selected == null || !context.mounted) return;
  if (selected == '__new__') {
    final name = await promptRadioCollectionName(
      context,
      title: 'اسم المجموعة الجديدة',
    );
    if (name == null || name.isEmpty || !context.mounted) return;
    try {
      await repository.createCollection(name: name);
      final collections = repository.collections;
      final newId = collections.isEmpty ? null : collections.last.id;
      if (newId != null) {
        await repository.addStationToCollection(
          collectionId: newId,
          stationId: station.stationId,
        );
      }
    } on Object {
      if (context.mounted) _radioSheetMessage(context, 'تعذر إنشاء المجموعة');
      return;
    }
  } else {
    try {
      await repository.addStationToCollection(
        collectionId: selected,
        stationId: station.stationId,
      );
    } on Object {
      if (context.mounted) {
        _radioSheetMessage(context, 'تعذر الإضافة إلى المجموعة');
      }
      return;
    }
  }
  if (context.mounted) {
    _radioSheetMessage(context, 'تمت إضافة الإذاعة إلى المجموعة');
  }
}

/// Picks any eligible station (not only favorites) to add to a collection.
/// Uses the existing local search; no network access.
Future<void> showRadioStationPickerSheet({
  required BuildContext context,
  required RadioFeatureScope scope,
  required String collectionName,
  required void Function(RadioStation station) onPicked,
}) {
  return showModalBottomSheet<RadioStation>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (sheetContext) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: .7,
      minChildSize: .45,
      maxChildSize: .94,
      builder: (sheetContext, scrollController) =>
          _RadioStationPickerSheetBody(
        scope: scope,
        title: 'إضافة إذاعة إلى «$collectionName»',
        scrollController: scrollController,
        onPicked: (station) => Navigator.pop(sheetContext, station),
      ),
    ),
  ).then((picked) {
    if (picked != null) onPicked(picked);
  });
}

class _RadioStationPickerSheetBody extends StatefulWidget {
  const _RadioStationPickerSheetBody({
    required this.scope,
    required this.title,
    required this.scrollController,
    required this.onPicked,
  });

  final RadioFeatureScope scope;
  final String title;
  final ScrollController scrollController;
  final ValueChanged<RadioStation> onPicked;

  @override
  State<_RadioStationPickerSheetBody> createState() =>
      _RadioStationPickerSheetBodyState();
}

class _RadioStationPickerSheetBodyState
    extends State<_RadioStationPickerSheetBody> {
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
    final results = RadioSearch.search(
      stations: repository.eligibleStations,
      query: _query,
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
          child: TextField(
            key: const ValueKey('radio-station-picker-search'),
            controller: _searchController,
            textDirection: TextDirection.rtl,
            decoration: InputDecoration(
              hintText: 'ابحث بالاسم أو القارئ أو الرواية',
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
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 22),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              '${results.length} إذاعة',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: context.appColors.textSecondary,
              ),
            ),
          ),
        ),
        Expanded(
          child: results.isEmpty
              ? Center(
                  child: Text(
                    'لا توجد نتائج مطابقة',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: context.appColors.textSecondary,
                    ),
                  ),
                )
              : ListView.builder(
                  controller: widget.scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                  itemCount: results.length,
                  itemBuilder: (context, index) {
                    final station = results[index];
                    final metadata = radioStationMetadata(station);
                    return ListTile(
                      minTileHeight: 56,
                      leading: const Icon(Icons.radio_rounded),
                      title: Text(
                        radioStationDisplayName(station),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: metadata == null
                          ? Text(station.category.arabicLabel)
                          : Text(
                              metadata,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                      onTap: () => widget.onPicked(station),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _NoCollectionsYet extends StatelessWidget {
  const _NoCollectionsYet();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
    child: Column(
      children: [
        Icon(
          Icons.library_music_outlined,
          size: 44,
          color: context.appColors.textSecondary,
        ),
        const SizedBox(height: 10),
        const Text(
          'لا توجد مجموعات بعد. أنشئ مجموعة لتنظيم إذاعاتك المفضلة.',
          textAlign: TextAlign.center,
        ),
      ],
    ),
  );
}

void _radioSheetMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(message)));
}
