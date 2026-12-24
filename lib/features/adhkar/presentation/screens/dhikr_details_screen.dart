import 'package:flutter/material.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/adhkar/domain/entities/adhkar.dart';

class DhikrDetailsScreen extends StatelessWidget {
  const DhikrDetailsScreen({required this.item, super.key});

  final DhikrItem item;

  @override
  Widget build(BuildContext context) {
    final sections = _sections(item);
    final colors = context.appColors;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                    child: Row(
                      children: [
                        Material(
                          color: colors.surfaceElevated,
                          shape: CircleBorder(
                            side: BorderSide(color: colors.outlineStrong),
                          ),
                          child: IconButton(
                            onPressed: () => Navigator.of(context).pop(),
                            tooltip: 'رجوع',
                            icon: const Icon(Icons.arrow_forward_rounded),
                          ),
                        ),
                        const Expanded(
                          child: Text(
                            'تفاصيل الذكر',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: AppFonts.primary,
                              fontSize: 28,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 48),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
                  sliver: SliverList.list(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: colors.surfaceElevated,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: colors.outlineStrong),
                          boxShadow: [
                            BoxShadow(
                              color: colors.primary.withValues(alpha: .08),
                              blurRadius: 18,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        padding: const EdgeInsets.fromLTRB(22, 18, 22, 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                _Chip(
                                  icon: Icons.repeat_rounded,
                                  label: _countText(item),
                                ),
                                if (_quranText(item) != null)
                                  _Chip(
                                    icon: Icons.menu_book_rounded,
                                    label: _quranText(item)!,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            SelectionArea(
                              child: Text(
                                item.text,
                                textAlign: TextAlign.start,
                                style: TextStyle(
                                  fontFamily: AppFonts.editorialFor(item.text),
                                  fontSize: 27,
                                  height: 1.95,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      for (final section in sections) ...[
                        const SizedBox(height: 14),
                        _DhikrDetailsSection(
                          title: section.$1,
                          value: section.$2,
                          icon: section.$3,
                        ),
                      ],
                    ],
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

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: colors.surfaceSoft,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colors.outlineStrong),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: colors.primary),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DhikrDetailsSection extends StatelessWidget {
  const _DhikrDetailsSection({
    required this.title,
    required this.value,
    required this.icon,
  });

  final String title;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineStrong),
      ),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: colors.surfaceSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 20, color: colors.primary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SelectionArea(
            child: Text(
              value,
              style: Theme.of(
                context,
              ).textTheme.bodyLarge?.copyWith(
                fontFamily: AppFonts.editorialFor(value),
                height: 1.8,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

List<(String, String, IconData)> _sections(DhikrItem item) => [
  if (_present(item.instruction))
    ('طريقة الذكر', item.instruction!.trim(), Icons.route_rounded),
  if (_present(_sourceText(item)))
    ('المصدر والتخريج', _sourceText(item)!, Icons.library_books_rounded),
  if (_present(_virtueText(item)))
    ('الفضل', _virtueText(item)!, Icons.auto_awesome_rounded),
  if (_present(item.hadithText))
    ('نص الحديث والدليل', item.hadithText!.trim(), Icons.format_quote_rounded),
  if (_present(item.explanation))
    ('الشرح', item.explanation!.trim(), Icons.lightbulb_outline_rounded),
  if (_present(_quranText(item)))
    ('الموضع من القرآن', _quranText(item)!, Icons.menu_book_rounded),
  if (item.appliesTo.isNotEmpty)
    (
      'يُقال بعد',
      item.appliesTo.map(_prayerName).join('، '),
      Icons.mosque_rounded,
    ),
];

String _countText(DhikrItem item) =>
    item.countDescription?.trim().isNotEmpty == true
    ? item.countDescription!.trim()
    : item.repeatCount == 1
    ? 'يُقال مرة'
    : 'يُقال ${ArabicNumerals.integer(item.repeatCount)} مرات';

String? _sourceText(DhikrItem item) {
  final short = item.source?.trim();
  final full = item.fullSource?.trim();
  if (_present(full)) {
    if (_present(short) && !full!.contains(short!)) return '$short\n\n$full';
    return full;
  }
  return _present(short) ? short : null;
}

String? _quranText(DhikrItem item) {
  if (item.isQuran != true || !_present(item.surah)) return null;
  final from = item.ayahFrom;
  final to = item.ayahTo;
  if (from == null) return 'سورة ${item.surah}';
  final range = to != null && to != from
      ? '${ArabicNumerals.integer(from)}–${ArabicNumerals.integer(to)}'
      : ArabicNumerals.integer(from);
  return 'سورة ${item.surah}: $range';
}

String _prayerName(String value) => switch (value) {
  'fajr' => 'صلاة الفجر',
  'dhuhr' => 'صلاة الظهر',
  'asr' => 'صلاة العصر',
  'maghrib' => 'صلاة المغرب',
  'isha' => 'صلاة العشاء',
  _ => value,
};

bool _present(String? value) => value != null && value.trim().isNotEmpty;

String? _virtueText(DhikrItem item) {
  if (_present(item.virtue)) return item.virtue!.trim();
  return _present(item.virtuePreview) ? item.virtuePreview!.trim() : null;
}
