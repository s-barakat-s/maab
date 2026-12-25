import 'package:flutter/material.dart';
import 'package:tasbeh/features/quran/domain/personal/quran_personal_models.dart';

import 'khatmah_controls.dart';
import 'khatmah_names.dart';
import 'khatmah_plan.dart';
import 'khatmah_style.dart';

enum KhatmahMenuChoice { lastRead, delete }

/// What does not belong on the page itself: where the reader stopped, the
/// khatmahs already finished, and the way to give this one up.
Future<KhatmahMenuChoice?> showKhatmahMenu(
  BuildContext context, {
  required QuranKhatmah? active,
  required List<QuranKhatmah> history,
  required QuranReadingPosition? position,
}) {
  final style = KhatmahStyle.of(context);
  final page = position?.pageNumber;
  final offersPage = page != null && active != null && page != active.nextPage;
  return showModalBottomSheet<KhatmahMenuChoice>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: style.sheet,
    constraints: const BoxConstraints(maxWidth: 520),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
    ),
    clipBehavior: Clip.antiAlias,
    builder: (context) => SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        26,
        12,
        26,
        22 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: style.line,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          if (offersPage)
            _Line(
              title: 'آخر موضع قراءة: صفحة $page',
              note:
                  '${KhatmahNames.surah(KhatmahMushaf.surahOfPage(page))}'
                  '، لا يُحتسب ضمن الختمة',
              icon: KhatmahGlyph.bookmark,
              onTap: () => Navigator.pop(context, KhatmahMenuChoice.lastRead),
            ),
          if (active != null)
            _Line(
              title: 'إنهاء وحذف الختمة',
              icon: KhatmahGlyph.trash,
              color: style.danger,
              onTap: () => Navigator.pop(context, KhatmahMenuChoice.delete),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 18, bottom: 4),
            child: Text('الختمات المكتملة', style: style.serif(21)),
          ),
          if (history.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'ستظهر هنا كل ختمة تتمها إن شاء الله.',
                style: style.sans(14.5, color: style.faint),
              ),
            )
          else
            KhatmahHistory(history: history),
        ],
      ),
    ),
  );
}

class KhatmahHistory extends StatelessWidget {
  const KhatmahHistory({required this.history, super.key});

  final List<QuranKhatmah> history;

  @override
  Widget build(BuildContext context) {
    final style = KhatmahStyle.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, khatmah) in history.indexed)
          Container(
            constraints: const BoxConstraints(minHeight: 66),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              border: i == history.length - 1
                  ? null
                  : Border(bottom: BorderSide(color: style.line)),
            ),
            child: Row(
              children: [
                Expanded(child: Text(khatmah.name, style: style.serif(18))),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    khatmahEnding(khatmah),
                    textAlign: TextAlign.end,
                    style: style.sans(13.5, color: style.faint),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// «12 يناير 2026، في 51 يومًا».
String khatmahEnding(QuranKhatmah khatmah) {
  final end = khatmah.completedAt?.toLocal();
  if (end == null) return '';
  return '${end.day} ${KhatmahWords.month(end)} ${end.year}، '
      'في ${KhatmahWords.daysAfterPreposition(khatmahDays(khatmah))}';
}

/// Days a finished khatmah took, the first and the last included.
int khatmahDays(QuranKhatmah khatmah) {
  final from = khatmah.startedAt.toLocal();
  final to = (khatmah.completedAt ?? DateTime.now()).toLocal();
  return DateTime.utc(
        to.year,
        to.month,
        to.day,
      ).difference(DateTime.utc(from.year, from.month, from.day)).inDays +
      1;
}

class _Line extends StatelessWidget {
  const _Line({
    required this.title,
    required this.icon,
    required this.onTap,
    this.note,
    this.color,
  });

  final String title;
  final String? note;
  final KhatmahGlyph icon;
  final Color? color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = KhatmahStyle.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        constraints: const BoxConstraints(minHeight: 62),
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: style.fill,
              ),
              child: KhatmahIcon(icon, color: color ?? style.accent, size: 19),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: style.sans(16, bold: true, color: color)),
                  if (note case final note?)
                    Text(note, style: style.sans(13, color: style.faint)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Giving a khatmah up is never one touch away.
Future<bool> confirmKhatmahDeletion(BuildContext context) async {
  final style = KhatmahStyle.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: style.sheet,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
      title: Text('إنهاء وحذف الختمة', style: style.serif(22)),
      content: Text(
        'ستُحذف هذه الختمة وكل صفحاتها المسجلة نهائيًا، ولن يمكن التراجع. '
        'الختمات المكتملة لن تتأثر.',
        style: style.sans(15, color: style.soft).copyWith(height: 1.6),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text('إلغاء', style: style.sans(15, color: style.soft)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(
            'حذف',
            style: style.sans(15, bold: true, color: style.danger),
          ),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
