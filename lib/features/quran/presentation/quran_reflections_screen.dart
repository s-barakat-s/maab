import 'package:flutter/material.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/data/annotations/quran_annotation_store.dart';
import 'package:tasbeh/features/quran/domain/annotations/quran_annotation.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'package:tasbeh/features/quran/presentation/uthmanic_ayah_text.dart';

enum QuranReflectionFilter { all, notes, highlights }

@immutable
final class QuranReflectionEntry {
  const QuranReflectionEntry({
    required this.annotation,
    required this.surahName,
    required this.ayahText,
  });

  final QuranAnnotation annotation;
  final String surahName;
  final String ayahText;
  AyahKey get key => annotation.ayahStart!;
}

List<QuranReflectionEntry> filterQuranReflections(
  Iterable<QuranReflectionEntry> entries,
  QuranReflectionFilter filter,
) => List.unmodifiable(
  entries.where(
    (entry) => switch (filter) {
      QuranReflectionFilter.all => true,
      QuranReflectionFilter.notes => entry.annotation.hasNote,
      QuranReflectionFilter.highlights => entry.annotation.hasHighlight,
    },
  ),
);

final class QuranReflectionsScreen extends StatefulWidget {
  const QuranReflectionsScreen({
    required this.repository,
    required this.store,
    @visibleForTesting this.entryLoader,
    this.embedded = false,
    this.notesOnly = false,
    this.onOpenAyah,
    this.activation = 0,
    @visibleForTesting this.annotationUpserter,
    @visibleForTesting this.annotationDeleter,
    super.key,
  });

  final QuranRepository repository;
  final QuranAnnotationStore store;
  final Future<List<QuranReflectionEntry>> Function()? entryLoader;
  final bool embedded;
  final bool notesOnly;
  final Future<void> Function(AyahKey key)? onOpenAyah;

  /// Bumped by the hosting Hub whenever this screen's tab is activated
  /// again (tab switch or return from a pushed route). A changed value
  /// triggers exactly one silent reload of personal data.
  final int activation;
  final Future<void> Function(QuranAnnotation annotation)? annotationUpserter;
  final Future<void> Function(String id)? annotationDeleter;

  @override
  State<QuranReflectionsScreen> createState() => _QuranReflectionsScreenState();
}

final class _QuranReflectionsScreenState extends State<QuranReflectionsScreen> {
  late Future<List<QuranReflectionEntry>> _entries;
  var _filter = QuranReflectionFilter.all;

  @override
  void initState() {
    super.initState();
    _entries = _load();
    KfgqpcUthmanicHafsFont.load().ignore();
  }

  @override
  void didUpdateWidget(covariant QuranReflectionsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.activation != oldWidget.activation) _reload();
  }

  Future<void> _open(AyahKey key) async {
    final callback = widget.onOpenAyah;
    if (callback != null) {
      await callback(key);
    } else if (mounted) {
      Navigator.of(context).pop(key);
    }
  }

  void _reload() {
    if (!mounted) return;
    final nextEntries = _load();
    setState(() {
      _entries = nextEntries;
    });
  }

  Future<void> _upsert(QuranAnnotation annotation) =>
      widget.annotationUpserter?.call(annotation) ??
      widget.store.upsert(annotation);

  Future<void> _delete(String id) =>
      widget.annotationDeleter?.call(id) ?? widget.store.delete(id);

  Future<void> _edit(QuranReflectionEntry entry) async {
    var draft = entry.annotation.comment ?? '';
    final value = await showDialog<String?>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تعديل الملاحظة'),
        content: TextFormField(
          initialValue: draft,
          onChanged: (value) => draft = value,
          autofocus: true,
          minLines: 3,
          maxLines: 7,
          decoration: const InputDecoration(labelText: 'الملاحظة'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, draft.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (value == null) return;
    if (value.isEmpty && !entry.annotation.hasHighlight) {
      await _delete(entry.annotation.id);
    } else {
      await _upsert(
        entry.annotation.copyWith(
          comment: value,
          clearComment: value.isEmpty,
          lastModifiedAt: DateTime.now().toUtc(),
        ),
      );
    }
    _reload();
  }

  /// Notes-tab management deletes the ENTIRE reflection — highlight and
  /// text together — through the same full-delete path as the reader.
  /// The edit flow is separate and unchanged: clearing the text of a
  /// highlight entry there still keeps the highlight.
  Future<void> _deleteReflection(QuranReflectionEntry entry) async {
    await _delete(entry.annotation.id);
    _reload();
  }

  Future<List<QuranReflectionEntry>> _load() async {
    final entryLoader = widget.entryLoader;
    if (entryLoader != null) return entryLoader();
    final annotations =
        (await widget.store.load())
            .where(
              (annotation) =>
                  annotation.granularity == QuranAnnotationGranularity.ayah &&
                  annotation.isMeaningful,
            )
            .toList()
          ..sort((a, b) => b.lastModifiedAt.compareTo(a.lastModifiedAt));
    final surahNames = <int, String>{};
    final entries = <QuranReflectionEntry>[];
    for (final annotation in annotations) {
      final key = annotation.ayahStart!;
      final ayah = await widget.repository.getAyah(key);
      if (ayah == null) continue;
      final surahName = surahNames[key.surahNumber] ??=
          (await widget.repository.getSurah(key.surahNumber))?.nameArabic ??
          'سورة ${ArabicNumerals.integer(key.surahNumber)}';
      entries.add(
        QuranReflectionEntry(
          annotation: annotation,
          surahName: surahName,
          ayahText: ayah.textUthmani,
        ),
      );
    }
    return List.unmodifiable(entries);
  }

  @override
  Widget build(BuildContext context) {
    final body = FutureBuilder<List<QuranReflectionEntry>>(
      future: _entries,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _ReflectionEmptyState(
            icon: Icons.error_outline_rounded,
            message: 'تعذر تحميل ملاحظاتك المحفوظة.',
            actionLabel: 'إعادة المحاولة',
            onAction: _reload,
          );
        }
        // Owner decision: the Hub notes tab lists every reflection — text
        // notes and highlight-only entries alike — reusing the same tile
        // rendering and management for both kinds.
        final filter = widget.notesOnly ? QuranReflectionFilter.all : _filter;
        final entries = filterQuranReflections(
          snapshot.data ?? const [],
          filter,
        );
        return Column(
          children: [
            if (!widget.notesOnly)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: SegmentedButton<QuranReflectionFilter>(
                  segments: const [
                    ButtonSegment(
                      value: QuranReflectionFilter.all,
                      label: Text('الكل'),
                    ),
                    ButtonSegment(
                      value: QuranReflectionFilter.notes,
                      label: Text('ملاحظات'),
                    ),
                    ButtonSegment(
                      value: QuranReflectionFilter.highlights,
                      label: Text('تمييز'),
                    ),
                  ],
                  selected: {_filter},
                  onSelectionChanged: (selection) =>
                      setState(() => _filter = selection.single),
                ),
              ),
            Expanded(
              child: entries.isEmpty
                  ? const _ReflectionEmptyState(
                      icon: Icons.edit_note_rounded,
                      message: 'لا توجد ملاحظات محفوظة بعد.',
                    )
                  : ListView.separated(
                      key: const PageStorageKey<String>('quran-notes-scroll'),
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                      itemCount: entries.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) => _ReflectionTile(
                        entry: entries[index],
                        onOpen: _open,
                        onEdit: widget.notesOnly ? _edit : null,
                        onDelete: widget.notesOnly ? _deleteReflection : null,
                      ),
                    ),
            ),
          ],
        );
      },
    );
    return Directionality(
      textDirection: TextDirection.rtl,
      child: widget.embedded
          ? body
          : Scaffold(
              backgroundColor: Colors.transparent,
              appBar: AppBar(
                backgroundColor: Colors.transparent,
                title: const Text(
                  'تأملاتي',
                  style: TextStyle(
                    fontFamily: AppFonts.thmanyahSans,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              body: body,
            ),
    );
  }
}

final class _ReflectionTile extends StatelessWidget {
  const _ReflectionTile({
    required this.entry,
    required this.onOpen,
    this.onEdit,
    this.onDelete,
  });

  final QuranReflectionEntry entry;
  final Future<void> Function(AyahKey key) onOpen;
  final Future<void> Function(QuranReflectionEntry entry)? onEdit;
  final Future<void> Function(QuranReflectionEntry entry)? onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final annotation = entry.annotation;
    return Semantics(
      button: true,
      label:
          '${entry.surahName}، الآية '
          '${ArabicNumerals.integer(entry.key.ayahNumber, groupThousands: false)}',
      child: Card(
        key: ValueKey('reflection-${entry.key.serialize()}'),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onOpen(entry.key),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${entry.surahName} · الآية '
                        '${ArabicNumerals.integer(entry.key.ayahNumber, groupThousands: false)}',
                        style: const TextStyle(
                          fontFamily: AppFonts.thmanyahSans,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (annotation.colorId case final colorId?)
                      Container(
                        key: ValueKey(
                          'reflection-color-${entry.key.serialize()}',
                        ),
                        width: 22,
                        height: 10,
                        decoration: BoxDecoration(
                          color: _reflectionColor(
                            colorId,
                          ).withValues(alpha: .65),
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                    if (onEdit != null && onDelete != null)
                      PopupMenuButton<String>(
                        tooltip: 'إدارة الملاحظة',
                        onSelected: (action) => action == 'edit'
                            ? onEdit!(entry)
                            : onDelete!(entry),
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('تعديل')),
                          PopupMenuItem(value: 'delete', child: Text('حذف')),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  entry.ayahText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                    fontFamily: KfgqpcUthmanicHafsFont.family,
                    fontSize: 20,
                    height: 1.65,
                    color: colors.textPrimary,
                  ),
                ),
                if (annotation.hasNote) ...[
                  const SizedBox(height: 14),
                  Divider(
                    height: 1,
                    thickness: .6,
                    color: colors.outline.withValues(alpha: .45),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    annotation.comment!,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.start,
                    style: TextStyle(
                      fontFamily: AppFonts.thmanyahSans,
                      height: 1.5,
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _formatReflectionDate(annotation.lastModifiedAt),
                    style: TextStyle(
                      fontFamily: AppFonts.thmanyahSans,
                      fontSize: 12,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _formatReflectionDate(DateTime date) =>
    '${ArabicNumerals.integer(date.day)}/'
    '${ArabicNumerals.integer(date.month)}/'
    '${ArabicNumerals.integer(date.year)}';

final class _ReflectionEmptyState extends StatelessWidget {
  const _ReflectionEmptyState({
    required this.icon,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: context.appColors.textSecondary),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(fontFamily: AppFonts.thmanyahSans),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 14),
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    ),
  );
}

Color _reflectionColor(QuranHighlightColorId color) => switch (color) {
  QuranHighlightColorId.yellow => const Color(0xFFE9C75A),
  QuranHighlightColorId.green => const Color(0xFF86B58A),
  QuranHighlightColorId.blue => const Color(0xFF7EAAC7),
  QuranHighlightColorId.pink => const Color(0xFFD9A0AD),
  QuranHighlightColorId.purple => const Color(0xFFB29AC8),
};
