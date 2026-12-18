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
    this.pageNumber,
  });

  final QuranAnnotation annotation;
  final String surahName;
  final String ayahText;
  final int? pageNumber;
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
    this.pageForAyah,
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
  final Future<int?> Function(AyahKey key)? pageForAyah;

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
    final value = await showDialog<String?>(
      context: context,
      builder: (_) => _EditNoteDialog(entry: entry),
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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        icon: Icon(
          Icons.delete_outline_rounded,
          color: Theme.of(context).colorScheme.error,
        ),
        title: const Text(
          'حذف الملاحظة؟',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: AppFonts.thmanyahSans,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: Text(
          'سيُحذف التمييز ونص الملاحظة المرتبطان بـ${entry.surahName}، '
          'الآية ${ArabicNumerals.integer(entry.key.ayahNumber, groupThousands: false)} نهائيًا.',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: AppFonts.thmanyahSans,
            height: 1.6,
          ),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.errorContainer,
              foregroundColor: Theme.of(context).colorScheme.onErrorContainer,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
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
      var ayahText = ayah.textUthmani;
      final end = annotation.ayahEnd;
      if (end != null && end != key) {
        final range = await widget.repository.getAyahRange(key, end);
        if (range.isNotEmpty) {
          ayahText = range.map((item) => item.textUthmani).join(' ');
        }
      }
      final surahName = surahNames[key.surahNumber] ??=
          (await widget.repository.getSurah(key.surahNumber))?.nameArabic ??
          'سورة ${ArabicNumerals.integer(key.surahNumber)}';
      entries.add(
        QuranReflectionEntry(
          annotation: annotation,
          surahName: surahName,
          ayahText: ayahText,
          pageNumber: await widget.pageForAyah?.call(key),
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
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _NotesHeader(count: entries.length, notesOnly: widget.notesOnly),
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
                      title: 'لا توجد ملاحظات بعد',
                      message:
                          'افتح المصحف واختر آية لتكتب عليها ملاحظة، '
                          'وستجدها هنا مرتبطة بموضعها.',
                    )
                  : ListView.separated(
                      key: const PageStorageKey<String>('quran-notes-scroll'),
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                      itemCount: entries.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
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

final class _NotesHeader extends StatelessWidget {
  const _NotesHeader({required this.count, required this.notesOnly});
  final int count;
  final bool notesOnly;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(
              Icons.edit_note_rounded,
              color: colors.onPrimaryContainer ?? colors.primary,
              size: 28,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  notesOnly ? 'ملاحظاتي' : 'تأملاتي',
                  style: TextStyle(
                    fontFamily: AppFonts.thmanyahSans,
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'ملاحظاتك وتمييزك مرتبطة بمواضعها في المصحف.',
                  style: TextStyle(
                    fontFamily: AppFonts.thmanyahSans,
                    fontSize: 13.5,
                    height: 1.5,
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (count > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                ArabicNumerals.integer(count, groupThousands: false),
                style: TextStyle(
                  fontFamily: AppFonts.thmanyahSans,
                  fontWeight: FontWeight.w800,
                  color: colors.onPrimaryContainer ?? colors.primary,
                ),
              ),
            ),
        ],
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
    final end = annotation.ayahEnd;
    final ayahLabel = end != null && end != entry.key
        ? 'الآيات ${ArabicNumerals.integer(entry.key.ayahNumber, groupThousands: false)}'
              '–${ArabicNumerals.integer(end.ayahNumber, groupThousands: false)}'
        : 'الآية ${ArabicNumerals.integer(entry.key.ayahNumber, groupThousands: false)}';
    final accent = annotation.colorId == null
        ? colors.primary
        : _reflectionColor(annotation.colorId!);
    return Semantics(
      button: true,
      label: '${entry.surahName}، $ayahLabel',
      child: Material(
        key: ValueKey('reflection-${entry.key.serialize()}'),
        color: colors.surfaceElevated,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: colors.outline.withValues(alpha: .55)),
        ),
        child: InkWell(
          onTap: () => onOpen(entry.key),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  key: annotation.colorId == null
                      ? null
                      : ValueKey('reflection-color-${entry.key.serialize()}'),
                  width: 6,
                  color: accent.withValues(alpha: .85),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                entry.surahName,
                                style: TextStyle(
                                  fontFamily: AppFonts.thmanyahSans,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: colors.textPrimary,
                                ),
                              ),
                            ),
                            _MetaChip(label: ayahLabel),
                            if (entry.pageNumber case final page?) ...[
                              const SizedBox(width: 6),
                              _MetaChip(
                                label:
                                    'صفحة ${ArabicNumerals.integer(page, groupThousands: false)}',
                              ),
                            ],
                            if (onEdit != null && onDelete != null)
                              PopupMenuButton<String>(
                                tooltip: 'إدارة الملاحظة',
                                icon: Icon(
                                  Icons.more_vert_rounded,
                                  color: colors.textSecondary,
                                ),
                                onSelected: (action) => action == 'edit'
                                    ? onEdit!(entry)
                                    : onDelete!(entry),
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: 'edit',
                                    child: ListTile(
                                      leading: Icon(Icons.edit_outlined),
                                      title: Text('تعديل'),
                                      contentPadding: EdgeInsets.zero,
                                    ),
                                  ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: ListTile(
                                      leading: Icon(Icons.delete_outline),
                                      title: Text('حذف'),
                                      contentPadding: EdgeInsets.zero,
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: colors.primaryContainer.withValues(
                              alpha: .55,
                            ),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            entry.ayahText,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            textDirection: TextDirection.rtl,
                            style: TextStyle(
                              fontFamily: KfgqpcUthmanicHafsFont.family,
                              fontSize: 20,
                              height: 1.7,
                              color: colors.textPrimary,
                            ),
                          ),
                        ),
                        if (annotation.hasNote) ...[
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Icon(
                                Icons.sticky_note_2_outlined,
                                size: 16,
                                color: colors.primary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'ملاحظتي',
                                style: TextStyle(
                                  fontFamily: AppFonts.thmanyahSans,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: colors.primary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            annotation.comment!,
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                            textDirection: TextDirection.rtl,
                            textAlign: TextAlign.start,
                            style: TextStyle(
                              fontFamily: AppFonts.thmanyahSans,
                              fontSize: 15,
                              height: 1.65,
                              color: colors.textPrimary,
                            ),
                          ),
                        ] else ...[
                          const SizedBox(height: 10),
                          Text(
                            'تمييز بلا ملاحظة مكتوبة',
                            style: TextStyle(
                              fontFamily: AppFonts.thmanyahSans,
                              fontSize: 13,
                              color: colors.textSecondary,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Icon(
                              Icons.calendar_today_outlined,
                              size: 14,
                              color: colors.textSecondary,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              _formatReflectionDate(annotation.lastModifiedAt),
                              style: TextStyle(
                                fontFamily: AppFonts.thmanyahSans,
                                fontSize: 12,
                                color: colors.textSecondary,
                              ),
                            ),
                            const Spacer(),
                            Icon(
                              Icons.menu_book_rounded,
                              size: 16,
                              color: colors.primary,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'فتح في المصحف',
                              style: TextStyle(
                                fontFamily: AppFonts.thmanyahSans,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: colors.primary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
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

final class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: colors.surfaceSoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: AppFonts.thmanyahSans,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: colors.textSecondary,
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
    this.title,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String message;
  final String? title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
          decoration: BoxDecoration(
            color: colors.surfaceSoft,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: colors.outline.withValues(alpha: .5)),
          ),
          child: Column(
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  color: colors.surfaceElevated,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 40,
                  color: colors.onPrimaryContainer ?? colors.primary,
                ),
              ),
              const SizedBox(height: 18),
              if (title != null) ...[
                Text(
                  title!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppFonts.thmanyahSans,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppFonts.thmanyahSans,
                  fontSize: 14.5,
                  height: 1.7,
                  color: colors.textSecondary,
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 16),
                FilledButton(onPressed: onAction, child: Text(actionLabel!)),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

final class _EditNoteDialog extends StatefulWidget {
  const _EditNoteDialog({required this.entry});
  final QuranReflectionEntry entry;

  @override
  State<_EditNoteDialog> createState() => _EditNoteDialogState();
}

final class _EditNoteDialogState extends State<_EditNoteDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.entry.annotation.comment ?? '',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final entry = widget.entry;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.edit_note_rounded, color: colors.primary),
              const SizedBox(width: 8),
              const Text(
                'تعديل الملاحظة',
                style: TextStyle(
                  fontFamily: AppFonts.thmanyahSans,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${entry.surahName} · الآية '
            '${ArabicNumerals.integer(entry.key.ayahNumber, groupThousands: false)}'
            '${entry.pageNumber == null ? '' : ' · صفحة ${ArabicNumerals.integer(entry.pageNumber!, groupThousands: false)}'}',
            style: TextStyle(
              fontFamily: AppFonts.thmanyahSans,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: TextField(
          key: const ValueKey('edit-note-field'),
          controller: _controller,
          autofocus: true,
          minLines: 4,
          maxLines: 8,
          textDirection: TextDirection.rtl,
          decoration: const InputDecoration(
            labelText: 'الملاحظة',
            hintText: 'اكتب تأملك أو فائدتك من الآية…',
            alignLabelWithHint: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.all(Radius.circular(16)),
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          icon: const Icon(Icons.check_rounded, size: 18),
          label: const Text('حفظ'),
        ),
      ],
    );
  }
}

Color _reflectionColor(QuranHighlightColorId color) => switch (color) {
  QuranHighlightColorId.yellow => const Color(0xFFE9C75A),
  QuranHighlightColorId.green => const Color(0xFF86B58A),
  QuranHighlightColorId.blue => const Color(0xFF7EAAC7),
  QuranHighlightColorId.pink => const Color(0xFFD9A0AD),
  QuranHighlightColorId.purple => const Color(0xFFB29AC8),
};
