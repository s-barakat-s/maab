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
    super.key,
  });

  final QuranRepository repository;
  final QuranAnnotationStore store;
  final Future<List<QuranReflectionEntry>> Function()? entryLoader;

  @override
  State<QuranReflectionsScreen> createState() =>
      _QuranReflectionsScreenState();
}

final class _QuranReflectionsScreenState
    extends State<QuranReflectionsScreen> {
  late Future<List<QuranReflectionEntry>> _entries;
  var _filter = QuranReflectionFilter.all;

  @override
  void initState() {
    super.initState();
    _entries = _load();
    KfgqpcUthmanicHafsFont.load().ignore();
  }

  Future<List<QuranReflectionEntry>> _load() async {
    final entryLoader = widget.entryLoader;
    if (entryLoader != null) return entryLoader();
    final annotations = (await widget.store.load())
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
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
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
      body: FutureBuilder<List<QuranReflectionEntry>>(
        future: _entries,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _ReflectionEmptyState(
              icon: Icons.error_outline_rounded,
              message: 'تعذر تحميل تأملاتك المحفوظة.',
              actionLabel: 'إعادة المحاولة',
              onAction: () => setState(() => _entries = _load()),
            );
          }
          final entries = filterQuranReflections(
            snapshot.data ?? const [],
            _filter,
          );
          return Column(
            children: [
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
                        message: 'لا توجد عناصر محفوظة في هذا القسم بعد.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                        itemCount: entries.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: 10),
                        itemBuilder: (context, index) =>
                            _ReflectionTile(entry: entries[index]),
                      ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

final class _ReflectionTile extends StatelessWidget {
  const _ReflectionTile({required this.entry});

  final QuranReflectionEntry entry;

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
          onTap: () => Navigator.of(context).pop(entry.key),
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
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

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
