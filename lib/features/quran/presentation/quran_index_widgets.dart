import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/presentation/quran_ayah_share_image.dart';
import 'package:tasbeh/features/quran/presentation/quran_reading_style.dart';
import 'package:tasbeh/features/quran/presentation/uthmanic_ayah_text.dart';

String _number(int value) =>
    ArabicNumerals.integer(value, groupThousands: false);

/// The name of a surah as the mushaf writes it, from the bundled QPC font.
final class QuranSurahName extends StatelessWidget {
  const QuranSurahName({
    required this.number,
    required this.name,
    this.size = 31,
    this.color,
    super.key,
  });

  final int number;
  final String name;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: AlignmentDirectional.centerStart,
    child: Text(
      String.fromCharCode(0xe000 + number),
      semanticsLabel: 'سورة $name',
      maxLines: 1,
      style: TextStyle(
        fontFamily: quranShareSurahNameFont,
        fontSize: size,
        height: 1.35,
        color: color ?? QuranReadingStyle.of(context).text,
      ),
    ),
  );
}

/// A number inside the twelve pointed star of the ayah marker.
final class QuranStarNumber extends StatelessWidget {
  const QuranStarNumber(this.number, {this.size = 42, super.key});

  final int number;
  final double size;

  @override
  Widget build(BuildContext context) {
    final style = QuranReadingStyle.of(context);
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _StarPainter(style.gold.withValues(alpha: .75)),
        child: Center(
          child: Text(
            _number(number),
            textScaler: MediaQuery.textScalerOf(
              context,
            ).clamp(maxScaleFactor: 1.15),
            style: style.sans(13.5, color: style.soft).copyWith(height: 1.2),
          ),
        ),
      ),
    );
  }
}

final class _StarPainter extends CustomPainter {
  const _StarPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    final points = [
      for (var k = 0; k < 24; k++)
        Offset(
          side / 2 +
              side *
                  (k.isOdd ? .40 : .475) *
                  math.cos(math.pi * k / 12 + math.pi / 12),
          side / 2 +
              side *
                  (k.isOdd ? .40 : .475) *
                  math.sin(math.pi * k / 12 + math.pi / 12),
        ),
    ];
    canvas.drawPath(
      Path()..addPolygon(points, true),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 1.1,
    );
  }

  @override
  bool shouldRepaint(_StarPainter oldDelegate) => color != oldDelegate.color;
}

/// How much of the hizb has passed: a quarter, a half, three quarters.
final class _QuarterPainter extends CustomPainter {
  const _QuarterPainter(this.quarters, this.color);

  final int quarters;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - .6;
    canvas
      ..drawCircle(
        center,
        radius,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      )
      ..drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        math.pi / 2 * quarters,
        true,
        Paint()..color = color,
      );
  }

  @override
  bool shouldRepaint(_QuarterPainter oldDelegate) =>
      quarters != oldDelegate.quarters || color != oldDelegate.color;
}

/// Calligraphic title and the few tools of the index.
final class QuranIndexHeader extends StatelessWidget {
  const QuranIndexHeader({required this.actions, super.key});

  final List<({QuranGlyph glyph, String label, VoidCallback onPressed})>
  actions;

  @override
  Widget build(BuildContext context) {
    final style = QuranReadingStyle.of(context);
    final narrow = MediaQuery.sizeOf(context).width < 350;
    final button = narrow ? 42.0 : 46.0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
      child: Row(
        children: [
          if (Navigator.of(context).canPop()) ...[
            QuranRoundButton(
              glyph: QuranGlyph.back,
              label: MaterialLocalizations.of(context).backButtonTooltip,
              size: button,
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Semantics(
                header: true,
                label: 'القرآن الكريم',
                child: SvgPicture.asset(
                  'assets/icons/svg/quran_kareem.svg',
                  height: narrow ? 42 : 48,
                  excludeFromSemantics: true,
                  colorFilter: ColorFilter.mode(style.text, BlendMode.srcIn),
                ),
              ),
            ),
          ),
          for (final action in actions) ...[
            SizedBox(width: narrow ? 5 : 8),
            QuranRoundButton(
              glyph: action.glyph,
              label: action.label,
              size: button,
              onPressed: action.onPressed,
            ),
          ],
        ],
      ),
    );
  }
}

/// One choice out of a few, in a quiet capsule.
final class QuranSegments<T> extends StatelessWidget {
  const QuranSegments({
    required this.values,
    required this.selected,
    required this.onSelected,
    this.quiet = false,
    this.height = 48,
    super.key,
  });

  final List<(T, String)> values;
  final T selected;
  final ValueChanged<T> onSelected;

  /// A second level under another row of segments: text only, no capsule.
  final bool quiet;
  final double height;

  @override
  Widget build(BuildContext context) {
    final style = QuranReadingStyle.of(context);
    return Container(
      height: height,
      padding: EdgeInsets.all(quiet ? 0 : 4),
      decoration: BoxDecoration(
        color: quiet ? null : Color.alphaBlend(style.fill, style.page),
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: Row(
        children: [
          for (final (value, label) in values)
            Expanded(
              child: Semantics(
                button: true,
                selected: value == selected,
                child: Material(
                  color: value != selected
                      ? Colors.transparent
                      : quiet
                      ? style.accent.withValues(alpha: .14)
                      : style.dark
                      ? style.text
                      : style.primary.first,
                  borderRadius: BorderRadius.circular(height / 2),
                  child: InkWell(
                    onTap: () => onSelected(value),
                    borderRadius: BorderRadius.circular(height / 2),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Text(
                            label,
                            maxLines: 1,
                            style: style.sans(
                              14.5,
                              bold: value == selected,
                              color: value != selected
                                  ? style.soft
                                  : quiet
                                  ? style.accent
                                  : style.onPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Where the reader stopped: the ayah itself, then the name and one button.
final class QuranContinueHero extends StatelessWidget {
  const QuranContinueHero({
    required this.surahNumber,
    required this.surahName,
    required this.pageNumber,
    required this.ayahNumber,
    required this.ayahs,
    required this.loading,
    required this.started,
    required this.onContinue,
    super.key,
  });

  final int? surahNumber;
  final String surahName;
  final int pageNumber;
  final int? ayahNumber;

  /// The ayah of the reading position and the few after it. May be empty.
  final List<QuranAyah> ayahs;
  final bool loading;
  final bool started;
  final VoidCallback onContinue;

  static const _lineHeight = 43.0;

  /// A phone on its side has no room for a paragraph above the list.
  static int _linesFor(BuildContext context) =>
      MediaQuery.sizeOf(context).height < 560 ? 1 : 4;

  /// Fixed, so the tabs under it know where they stand.
  static double heightFor(BuildContext context) =>
      _lineHeight * _linesFor(context) +
      56 +
      MediaQuery.textScalerOf(context).scale(26);

  @override
  Widget build(BuildContext context) {
    final style = QuranReadingStyle.of(context);
    final place = [
      if (started && ayahNumber != null) 'الآية ${_number(ayahNumber!)}',
      'صفحة ${_number(pageNumber)}',
      if (!started) 'بداية المصحف',
    ].join(' · ');
    return SizedBox(
      height: heightFor(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ExcludeSemantics(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: loading ? null : onContinue,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 360),
                    child: ayahs.isEmpty
                        ? const SizedBox.expand()
                        : _HeroAyahs(
                            key: ValueKey(ayahs.first.key),
                            ayahs: ayahs,
                          ),
                  ),
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (surahNumber case final number?)
                        SizedBox(
                          height: 46,
                          child: QuranSurahName(
                            number: number,
                            name: surahName,
                            size: 39,
                          ),
                        )
                      else
                        SizedBox(
                          height: 46,
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              surahName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: style.title(22),
                            ),
                          ),
                        ),
                      Text(
                        loading ? 'جارٍ تحميل موضع القراءة…' : place,
                        key: const ValueKey('quran-continue-place'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: style.sans(13.5, color: style.soft),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                // Large text shrinks the button before it squeezes the name.
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * .48,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: QuranPrimaryButton(
                      key: const ValueKey('quran-continue'),
                      label: started ? 'أكمل القراءة' : 'ابدأ القراءة',
                      height: 50,
                      onPressed: loading ? null : onContinue,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

final class _HeroAyahs extends StatelessWidget {
  const _HeroAyahs({required this.ayahs, super.key});

  final List<QuranAyah> ayahs;

  @override
  Widget build(BuildContext context) {
    final ink = QuranReadingStyle.of(context).text;
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.white, Colors.white, Colors.transparent],
        stops: [0, .62, 1],
      ).createShader(bounds),
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          physics: const NeverScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Text.rich(
                TextSpan(
                  children: [
                    for (final (index, ayah) in ayahs.indexed)
                      TextSpan(
                        text:
                            '${ayah.textUthmani}\u00A0'
                            '${_number(ayah.key.ayahNumber)} ',
                        // The page goes on, quietly, after the ayah.
                        style: index == 0
                            ? null
                            : TextStyle(color: ink.withValues(alpha: .3)),
                      ),
                  ],
                ),
                maxLines: QuranContinueHero._linesFor(context) + 1,
                overflow: TextOverflow.clip,
                textAlign: TextAlign.center,
                textDirection: TextDirection.rtl,
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontFamily: KfgqpcUthmanicHafsFont.family,
                  fontSize: 24,
                  height: QuranContinueHero._lineHeight / 24,
                  color: ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

final class QuranSurahRow extends StatelessWidget {
  const QuranSurahRow({
    required this.surah,
    required this.page,
    required this.onTap,
    super.key,
  });

  final QuranSurah surah;
  final int? page;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = QuranReadingStyle.of(context);
    final ayahs =
        '${_number(surah.ayahCount)} '
        '${surah.ayahCount >= 3 && surah.ayahCount <= 10 ? 'آيات' : 'آية'}';
    return Semantics(
      button: true,
      label: [
        'سورة ${surah.nameArabic}',
        ayahs,
        if (page != null) 'صفحة ${_number(page!)}',
      ].join('، '),
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 67),
          margin: const EdgeInsets.symmetric(horizontal: 24),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: style.line)),
          ),
          child: Row(
            children: [
              QuranStarNumber(surah.number),
              const SizedBox(width: 16),
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: QuranSurahName(
                    number: surah.number,
                    name: surah.nameArabic,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(ayahs, style: style.sans(14, color: style.soft)),
                  if (page != null)
                    Text(
                      'صفحة ${_number(page!)}',
                      style: style.sans(12.5, color: style.faint),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The first words of an ayah, in the mushaf script. Shows [fallback] when the
/// text or its font is not available in this build.
final class QuranOpeningWords extends StatelessWidget {
  const QuranOpeningWords({
    required this.text,
    required this.fallback,
    this.size = 22,
    this.color,
    super.key,
  });

  final Future<String?> text;
  final String fallback;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final style = QuranReadingStyle.of(context);
    return FutureBuilder<String?>(
      future: text,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return SizedBox(height: size * 1.7);
        }
        final value = snapshot.data;
        if (value == null || value.isEmpty) {
          return Text(fallback, style: style.sans(16, bold: true));
        }
        return SizedBox(
          height: size * 1.9,
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (bounds) => const LinearGradient(
              begin: Alignment.centerRight,
              end: Alignment.centerLeft,
              colors: [Colors.white, Colors.white, Colors.transparent],
              stops: [0, .82, 1],
            ).createShader(bounds),
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.centerRight,
                minWidth: 0,
                maxWidth: double.infinity,
                child: Text(
                  value,
                  maxLines: 1,
                  softWrap: false,
                  textDirection: TextDirection.rtl,
                  textScaler: MediaQuery.textScalerOf(
                    context,
                  ).clamp(maxScaleFactor: 1.1),
                  style: TextStyle(
                    fontFamily: KfgqpcUthmanicHafsFont.family,
                    fontSize: size,
                    height: 1.7,
                    color: color ?? style.text,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// A juz, and under it the starts of its quarters when it is open.
final class QuranJuzRow extends StatelessWidget {
  const QuranJuzRow({
    required this.juz,
    required this.quarters,
    required this.expanded,
    required this.current,
    required this.currentQuarter,
    required this.textFor,
    required this.pageFor,
    required this.surahNameFor,
    required this.onOpen,
    required this.onToggle,
    required this.onQuarter,
    super.key,
  });

  final QuranBoundary juz;

  /// Quarter boundaries inside this juz, each with the number of the hizb it
  /// opens, or null when it is inside one.
  final List<({QuranBoundary rub, QuranBoundary? hizb, int quarter})> quarters;
  final bool expanded;
  final bool current;
  final int? currentQuarter;
  final Future<String?> Function(AyahKey key) textFor;
  final int? Function(AyahKey key) pageFor;
  final String? Function(AyahKey key) surahNameFor;
  final VoidCallback onOpen;
  final VoidCallback onToggle;
  final void Function(QuranBoundary rub, QuranBoundary? hizb) onQuarter;

  @override
  Widget build(BuildContext context) {
    final style = QuranReadingStyle.of(context);
    final page = pageFor(juz.startsAt);
    final title = 'الجزء ${_number(juz.number)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          label: page == null ? title : '$title، صفحة ${_number(page)}',
          child: InkWell(
            onTap: onOpen,
            child: Container(
              constraints: const BoxConstraints(minHeight: 72),
              margin: const EdgeInsets.symmetric(horizontal: 24),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: expanded ? Colors.transparent : style.line,
                  ),
                ),
              ),
              child: Row(
                children: [
                  ExcludeSemantics(child: QuranStarNumber(juz.number)),
                  const SizedBox(width: 15),
                  Expanded(
                    child: QuranOpeningWords(
                      text: textFor(juz.startsAt),
                      fallback: title,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    current
                        ? 'أنت هنا'
                        : page == null
                        ? ''
                        : 'صفحة ${_number(page)}',
                    style: style.sans(
                      13.5,
                      bold: current,
                      color: current ? style.accent : style.faint,
                    ),
                  ),
                  if (quarters.isNotEmpty) ...[
                    const SizedBox(width: 2),
                    Semantics(
                      button: true,
                      expanded: expanded,
                      label: 'أرباع $title',
                      excludeSemantics: true,
                      onTap: onToggle,
                      child: InkResponse(
                        key: ValueKey('quran-juz-toggle-${juz.number}'),
                        onTap: onToggle,
                        radius: 24,
                        child: SizedBox(
                          width: 40,
                          height: 48,
                          child: Center(
                            child: AnimatedRotation(
                              turns: expanded ? .5 : 0,
                              duration: const Duration(milliseconds: 220),
                              child: QuranIcon(
                                QuranGlyph.chevronDown,
                                size: 17,
                                color: style.faint,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: !expanded
              ? const SizedBox(width: double.infinity)
              : Container(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(
                    color: style.fill,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: Column(
                      children: [
                        for (final (index, item) in quarters.indexed)
                          _QuarterRow(
                            item: item,
                            last: index == quarters.length - 1,
                            current: item.rub.number == currentQuarter,
                            text: textFor(item.rub.startsAt),
                            place: [
                              ?surahNameFor(item.rub.startsAt),
                              if (pageFor(item.rub.startsAt) case final page?)
                                _number(page),
                            ].join(' · '),
                            onTap: () => onQuarter(item.rub, item.hizb),
                          ),
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

final class _QuarterRow extends StatelessWidget {
  const _QuarterRow({
    required this.item,
    required this.last,
    required this.current,
    required this.text,
    required this.place,
    required this.onTap,
  });

  final ({QuranBoundary rub, QuranBoundary? hizb, int quarter}) item;
  final bool last;
  final bool current;
  final Future<String?> text;
  final String place;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = QuranReadingStyle.of(context);
    final label = item.hizb == null
        ? 'الربع ${_number(item.rub.number)}'
        : 'الحزب ${_number(item.hizb!.number)}';
    return Semantics(
      button: true,
      label: '$label، $place',
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          margin: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            border: last ? null : Border(bottom: BorderSide(color: style.line)),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 24,
                child: Center(
                  child: item.hizb != null
                      ? ExcludeSemantics(
                          child: FittedBox(
                            child: Text(
                              _number(item.hizb!.number),
                              style: style.sans(
                                14.5,
                                bold: true,
                                color: style.gold,
                              ),
                            ),
                          ),
                        )
                      : SizedBox.square(
                          dimension: 17,
                          child: CustomPaint(
                            painter: _QuarterPainter(item.quarter, style.gold),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: QuranOpeningWords(
                  text: text,
                  fallback: label,
                  size: 18.5,
                  color: current ? style.accent : null,
                ),
              ),
              const SizedBox(width: 10),
              Text(place, style: style.sans(12.5, color: style.faint)),
            ],
          ),
        ),
      ),
    );
  }
}
