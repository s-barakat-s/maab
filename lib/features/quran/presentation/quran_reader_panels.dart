import 'package:flutter/material.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/features/quran/application/meanings/offline_seraj_meanings.dart';
import 'package:tasbeh/features/quran/presentation/quran_reading_style.dart';

String _number(int value) =>
    ArabicNumerals.integer(value, groupThousands: false);

/// Paper card that floats over the mushaf: controls, ayah actions, Tajweed.
final class QuranFloatingPanel extends StatelessWidget {
  const QuranFloatingPanel({
    required this.child,
    this.surfaceKey,
    this.padding = const EdgeInsets.fromLTRB(16, 14, 16, 12),
    super.key,
  });

  final Widget child;
  final Key? surfaceKey;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final style = QuranReadingStyle.of(context);
    final radius = BorderRadius.circular(30);
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: style.shadow,
          ),
          child: Material(
            key: surfaceKey,
            color: style.sheet,
            shape: RoundedRectangleBorder(
              borderRadius: radius,
              side: BorderSide(color: style.line),
            ),
            clipBehavior: Clip.antiAlias,
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: Padding(padding: padding, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

/// Back, the name of the surah and the page bookmark. The room at the outer
/// edge belongs to the ribbon.
final class QuranReaderTopBar extends StatelessWidget {
  const QuranReaderTopBar({
    required this.surahName,
    required this.subtitle,
    required this.bookmarked,
    required this.onBack,
    required this.onToggleBookmark,
    this.extraAction,
    super.key,
  });

  static const height = 58.0;

  final String surahName;
  final String subtitle;
  final bool bookmarked;
  final VoidCallback onBack;
  final VoidCallback onToggleBookmark;
  final Widget? extraAction;

  @override
  Widget build(BuildContext context) {
    final style = QuranReadingStyle.of(context);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: SizedBox(
          height: height,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 106),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(surahName, maxLines: 1, style: style.title(19)),
                      Text(
                        subtitle,
                        maxLines: 1,
                        style: style.sans(12.5, color: style.soft),
                      ),
                    ],
                  ),
                ),
              ),
              PositionedDirectional(
                start: 56,
                child: QuranRoundButton(
                  key: const ValueKey('quran-reader-back'),
                  glyph: QuranGlyph.back,
                  label: 'فهرس القرآن',
                  onPressed: onBack,
                ),
              ),
              PositionedDirectional(
                end: 14,
                child: Row(
                  children: [
                    ?extraAction,
                    QuranRoundButton(
                      key: const ValueKey('quran-reader-bookmark'),
                      glyph: bookmarked
                          ? QuranGlyph.bookmarkFilled
                          : QuranGlyph.bookmark,
                      label: bookmarked ? 'إزالة علامة الصفحة' : 'حفظ علامة',
                      toggled: bookmarked,
                      color: bookmarked ? style.gold : null,
                      onPressed: onToggleBookmark,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The reader's controls: where you are, a slider over the whole mushaf and
/// the tools, each with its name.
final class QuranReaderControlPanel extends StatefulWidget {
  const QuranReaderControlPanel({
    required this.pageNumber,
    required this.pageCount,
    required this.onPageChosen,
    required this.tools,
    this.onQuickJump,
    this.reciterName,
    this.onReciter,
    super.key,
  });

  final int pageNumber;
  final int pageCount;
  final ValueChanged<int> onPageChosen;
  final VoidCallback? onQuickJump;
  final String? reciterName;
  final Future<void> Function()? onReciter;
  final List<QuranTool> tools;

  @override
  State<QuranReaderControlPanel> createState() =>
      _QuranReaderControlPanelState();
}

final class _QuranReaderControlPanelState
    extends State<QuranReaderControlPanel> {
  double? _dragPage;
  bool _openingReciter = false;

  Future<void> _openReciter() async {
    final open = widget.onReciter;
    if (open == null || _openingReciter) return;
    _openingReciter = true;
    try {
      await open();
    } finally {
      _openingReciter = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = QuranReadingStyle.of(context);
    final page = _dragPage?.round() ?? widget.pageNumber;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            _PanelChip(
              key: const ValueKey('quran-quick-jump'),
              label: 'صفحة ${_number(page)}',
              hint: 'الانتقال السريع',
              glyph: QuranGlyph.jump,
              onTap: widget.onQuickJump,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: widget.reciterName == null
                  ? Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: Text(
                        'من ${_number(widget.pageCount)}',
                        style: style.sans(13, color: style.faint),
                      ),
                    )
                  : Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: _PanelChip(
                        key: const ValueKey('quran-primary-reciter'),
                        label: widget.reciterName!,
                        hint: 'اختيار القارئ، ${widget.reciterName}',
                        glyph: QuranGlyph.chevronDown,
                        quiet: true,
                        onTap: widget.onReciter == null ? null : _openReciter,
                      ),
                    ),
            ),
          ],
        ),
        SizedBox(
          height: 34,
          child: SliderTheme(
            data: SliderThemeData(
              trackHeight: 3,
              activeTrackColor: style.accent,
              inactiveTrackColor: style.line,
              thumbColor: style.primary.first,
              overlayShape: SliderComponentShape.noOverlay,
              thumbShape: const RoundSliderThumbShape(
                enabledThumbRadius: 9.5,
                elevation: 2,
                pressedElevation: 4,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            child: Slider(
              key: const ValueKey('quran-page-slider'),
              min: 1,
              max: widget.pageCount.toDouble(),
              value: page.toDouble().clamp(1, widget.pageCount.toDouble()),
              semanticFormatterCallback: (value) =>
                  'صفحة ${_number(value.round())}',
              onChanged: (value) => setState(() => _dragPage = value),
              onChangeEnd: (value) {
                setState(() => _dragPage = null);
                widget.onPageChosen(value.round());
              },
            ),
          ),
        ),
        const SizedBox(height: 6),
        QuranToolRow(tools: widget.tools),
      ],
    );
  }
}

final class _PanelChip extends StatelessWidget {
  const _PanelChip({
    required this.label,
    required this.hint,
    required this.glyph,
    required this.onTap,
    this.quiet = false,
    super.key,
  });

  final String label;
  final String hint;
  final QuranGlyph glyph;
  final VoidCallback? onTap;
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final style = QuranReadingStyle.of(context);
    final color = quiet ? style.soft : style.text;
    final text = Flexible(
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style.sans(quiet ? 13.5 : 14.5, bold: !quiet, color: color),
      ),
    );
    final icon = QuranIcon(glyph, size: 17, color: color);
    return Semantics(
      button: onTap != null,
      label: hint,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: quiet ? Colors.transparent : style.fill,
        borderRadius: BorderRadius.circular(19),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 38),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: quiet ? 6 : 13),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: quiet
                    ? [text, const SizedBox(width: 5), icon]
                    : [icon, const SizedBox(width: 8), text],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Everything one can do with the chosen ayah, or range of ayahs.
final class QuranAyahActionsPanel extends StatelessWidget {
  const QuranAyahActionsPanel({
    required this.title,
    required this.saving,
    required this.copying,
    required this.loadingTafsir,
    required this.loadingTranslation,
    required this.listening,
    required this.canCancelListening,
    required this.onListen,
    required this.onCancelListening,
    required this.reciterName,
    required this.onReciter,
    required this.onTafsir,
    required this.onTranslation,
    required this.onHighlight,
    required this.onSave,
    required this.onCopy,
    required this.onShare,
    required this.onClose,
    super.key,
  });

  final String title;
  final bool saving;
  final bool copying;
  final bool loadingTafsir;
  final bool loadingTranslation;
  final bool listening;
  final bool canCancelListening;

  /// Null hides listening, for builds without recitation.
  final VoidCallback? onListen;
  final VoidCallback onCancelListening;

  /// Null when this build offers no choice of reciter.
  final String? reciterName;
  final VoidCallback onReciter;
  final VoidCallback onTafsir;
  final VoidCallback onTranslation;
  final VoidCallback onHighlight;
  final VoidCallback onSave;
  final VoidCallback onCopy;
  final VoidCallback onShare;
  final VoidCallback onClose;

  Widget _listenButton(VoidCallback? onListen) => QuranPrimaryButton(
    key: const ValueKey('mushaf-selection-listen'),
    glyph: QuranGlyph.play,
    height: 48,
    busy: listening,
    label: !listening
        ? 'تشغيل'
        : canCancelListening
        ? 'إلغاء'
        : 'لحظة…',
    onPressed: canCancelListening ? onCancelListening : onListen,
  );

  @override
  Widget build(BuildContext context) {
    final busy =
        saving || copying || loadingTafsir || loadingTranslation || listening;
    VoidCallback? whenIdle(VoidCallback action) => busy ? null : action;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        QuranSheetHeader(
          title: title,
          closeKey: const ValueKey('mushaf-selection-close'),
          closeLabel: 'إغلاق شريط التحديد',
          onClose: whenIdle(onClose),
        ),
        if (onListen case final listen?) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              // «تشغيل» is always whole; the reciter's name takes the rest.
              if (reciterName == null)
                Expanded(child: _listenButton(whenIdle(listen)))
              else ...[
                ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: MediaQuery.sizeOf(context).width < 360 ? 0 : 136,
                  ),
                  child: _listenButton(whenIdle(listen)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ReciterButton(
                    key: const ValueKey('mushaf-selection-reciter'),
                    name: reciterName!,
                    onPressed: whenIdle(onReciter),
                  ),
                ),
              ],
            ],
          ),
        ],
        const SizedBox(height: 12),
        QuranToolRow(
          tools: [
            QuranTool(
              key: const ValueKey('mushaf-selection-tafsir'),
              glyph: QuranGlyph.tafsir,
              label: 'التفسير',
              busy: loadingTafsir,
              onPressed: whenIdle(onTafsir),
            ),
            QuranTool(
              key: const ValueKey('mushaf-selection-translation'),
              glyph: QuranGlyph.translation,
              label: 'الترجمة',
              busy: loadingTranslation,
              onPressed: whenIdle(onTranslation),
            ),
            QuranTool(
              key: const ValueKey('mushaf-selection-highlight'),
              glyph: QuranGlyph.highlight,
              label: 'تمييز',
              hint: 'تمييز وملاحظة',
              busy: saving,
              onPressed: whenIdle(onHighlight),
            ),
            QuranTool(
              key: const ValueKey('mushaf-selection-save'),
              glyph: QuranGlyph.bookmark,
              label: 'حفظ',
              hint: 'حفظ الآيات',
              onPressed: whenIdle(onSave),
            ),
            QuranTool(
              key: const ValueKey('mushaf-selection-copy'),
              glyph: QuranGlyph.copy,
              label: 'نسخ',
              busy: copying,
              onPressed: whenIdle(onCopy),
            ),
            QuranTool(
              key: const ValueKey('mushaf-selection-share'),
              glyph: QuranGlyph.share,
              label: 'مشاركة',
              onPressed: whenIdle(onShare),
            ),
          ],
        ),
      ],
    );
  }
}

/// Who recites, beside the play button: a tap changes the reciter.
final class _ReciterButton extends StatelessWidget {
  const _ReciterButton({
    required this.name,
    required this.onPressed,
    super.key,
  });

  final String name;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final style = QuranReadingStyle.of(context);
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: 'القارئ $name، تغيير القارئ',
      excludeSemantics: true,
      onTap: onPressed,
      child: Opacity(
        opacity: onPressed == null ? .45 : 1,
        child: Material(
          color: style.fill,
          borderRadius: BorderRadius.circular(24),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: style.sans(14).copyWith(height: 1.25),
                      ),
                    ),
                    const SizedBox(width: 8),
                    QuranIcon(
                      QuranGlyph.chevronDown,
                      size: 16,
                      color: style.soft,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Choosing the words to highlight.
final class QuranWordHighlightPanel extends StatelessWidget {
  const QuranWordHighlightPanel({
    required this.hasSelection,
    required this.saving,
    required this.onCancel,
    required this.onContinue,
    super.key,
  });

  final bool hasSelection;
  final bool saving;
  final VoidCallback onCancel;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final style = QuranReadingStyle.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        QuranSheetHeader(
          title: 'تمييز الكلمات',
          closeLabel: 'إلغاء',
          onClose: saving ? null : onCancel,
        ),
        const SizedBox(height: 2),
        Text(
          hasSelection
              ? 'اسحب الطرفين لأي كلمة أو سطر، ثم اختر اللون.'
              : 'المس الكلمة التي تريد تمييزها.',
          style: style.sans(13.5, color: style.soft),
        ),
        const SizedBox(height: 14),
        QuranPrimaryButton(
          key: const ValueKey('mushaf-word-highlight-continue'),
          label: 'اختيار اللون والملاحظة',
          glyph: QuranGlyph.highlight,
          height: 48,
          busy: saving,
          onPressed: hasSelection && !saving ? onContinue : null,
        ),
      ],
    );
  }
}

/// One colour of the printed Tajweed key.
@immutable
final class QuranTajweedRule {
  const QuranTajweedRule({
    required this.name,
    required this.description,
    required this.onLight,
    required this.onDark,
  });

  final String name;
  final String description;

  /// The colour on the light page, from `qpc_tajweed_dark.frag`.
  final Color onLight;

  /// The colour on the dark page, from the same shader.
  final Color onDark;
}

/// The eight colours, in the order the page shader knows them.
///
/// Names follow what the QPC V4 pages actually mark: red is used for the madd
/// before a hamza, whether in the same word or the next one, and orange for the
/// madd that depends on stopping at the end of the word.
const quranTajweedRules = <QuranTajweedRule>[
  QuranTajweedRule(
    name: 'المد اللازم',
    description: 'يُمد ست حركات.',
    onLight: Color(0xFF861822),
    onDark: Color(0xFFDE5A70),
  ),
  QuranTajweedRule(
    name: 'المتصل والمنفصل',
    description: 'حرف مد وبعده همزة؛ يُمد ٤–٥ حركات.',
    onLight: Color(0xFFC62E28),
    onDark: Color(0xFFFF8B78),
  ),
  QuranTajweedRule(
    name: 'المد العارض للسكون',
    description: 'عند الوقف على الكلمة؛ يُمد ٢ أو ٤ أو ٦ حركات.',
    onLight: Color(0xFFCB6810),
    onDark: Color(0xFFFFA552),
  ),
  QuranTajweedRule(
    name: 'المد الطبيعي',
    description: 'يُمد حركتين دون سبب إضافي.',
    onLight: Color(0xFFA27A10),
    onDark: Color(0xFFE2D27E),
  ),
  QuranTajweedRule(
    name: 'الغنة والإخفاء',
    description: 'صوت أنفي يُراعى عند مواضع الغنة والإخفاء.',
    onLight: Color(0xFF1B8443),
    onDark: Color(0xFF75D89A),
  ),
  QuranTajweedRule(
    name: 'القلقلة',
    description: 'اهتزاز صوت أحد حروف «قطب جد» عند سكونه.',
    onLight: Color(0xFF1384B8),
    onDark: Color(0xFF66D7E8),
  ),
  QuranTajweedRule(
    name: 'التفخيم',
    description: 'تغليظ صوت الحرف عند النطق به.',
    onLight: Color(0xFF2F4CB4),
    onDark: Color(0xFF78A8FF),
  ),
  QuranTajweedRule(
    name: 'لا يُنطق',
    description: 'حروف تظهر في الرسم ولا تُنطق في الموضع المحدد.',
    onLight: Color(0xFFA19C90),
    onDark: Color(0xFF8D9A93),
  ),
];

/// The Tajweed key, next to the page itself: choosing a colour keeps only its
/// letters lit.
final class QuranTajweedPanel extends StatelessWidget {
  const QuranTajweedPanel({
    required this.selected,
    required this.onSelected,
    required this.onClose,
    super.key,
  });

  final int? selected;
  final ValueChanged<int?> onSelected;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final style = QuranReadingStyle.of(context);
    Widget chip(int index) => _TajweedChip(
      key: ValueKey('quran-tajweed-guide-entry-$index'),
      index: index,
      selected: selected == index,
      onTap: () => onSelected(selected == index ? null : index),
    );
    return Column(
      key: const ValueKey('quran-tajweed-guide'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        QuranSheetHeader(
          title: 'ألوان التجويد',
          titleKey: const ValueKey('quran-tajweed-guide-title'),
          closeKey: const ValueKey('quran-tajweed-guide-close'),
          onClose: onClose,
        ),
        const SizedBox(height: 10),
        for (var row = 0; row < quranTajweedRules.length; row += 2) ...[
          if (row > 0) const SizedBox(height: 7),
          Row(
            children: [
              Expanded(child: chip(row)),
              const SizedBox(width: 7),
              Expanded(child: chip(row + 1)),
            ],
          ),
        ],
        const SizedBox(height: 10),
        SizedBox(
          height: 40,
          child: Center(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 160),
              child: Text(
                selected == null
                    ? 'اختر حكمًا لتظهر مواضعه وحدها في الصفحة.'
                    : quranTajweedRules[selected!].description,
                key: ValueKey(selected),
                textAlign: TextAlign.center,
                maxLines: 2,
                style: style.sans(13, color: style.soft),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// What is left of the Tajweed card while one rule stays lit on the page.
final class QuranTajweedRuleLabel extends StatelessWidget {
  const QuranTajweedRuleLabel({
    required this.rule,
    required this.onOpen,
    required this.onClear,
    super.key,
  });

  final QuranTajweedRule rule;
  final VoidCallback onOpen;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final style = QuranReadingStyle.of(context);
    return DecoratedBox(
      key: const ValueKey('quran-tajweed-rule-label'),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: style.shadow,
      ),
      child: Material(
        color: style.sheet,
        shape: StadiumBorder(side: BorderSide(color: style.line)),
        clipBehavior: Clip.antiAlias,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: SizedBox(
            height: 44,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Semantics(
                    button: true,
                    label: 'حكم ${rule.name}، فتح ألوان التجويد',
                    excludeSemantics: true,
                    onTap: onOpen,
                    child: InkWell(
                      key: const ValueKey('quran-tajweed-rule-open'),
                      onTap: onOpen,
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(
                          start: 16,
                          end: 8,
                        ),
                        child: SizedBox(
                          height: 44,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 11,
                                height: 11,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: style.dark
                                      ? rule.onDark
                                      : rule.onLight,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  rule.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: style.sans(14, bold: true),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Semantics(
                  button: true,
                  label: 'إظهار كل الأحكام',
                  excludeSemantics: true,
                  onTap: onClear,
                  child: InkWell(
                    key: const ValueKey('quran-tajweed-rule-clear'),
                    onTap: onClear,
                    child: SizedBox(
                      width: 46,
                      height: 44,
                      child: Center(
                        child: QuranIcon(
                          QuranGlyph.close,
                          size: 15,
                          color: style.soft,
                        ),
                      ),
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

final class _TajweedChip extends StatelessWidget {
  const _TajweedChip({
    required this.index,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final int index;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = QuranReadingStyle.of(context);
    final rule = quranTajweedRules[index];
    return Semantics(
      button: true,
      selected: selected,
      label: '${rule.name}، ${rule.description}',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected ? style.primary.first : style.fill,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 40,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Container(
                    key: ValueKey('quran-tajweed-guide-color-$index'),
                    width: 11,
                    height: 11,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: style.dark ? rule.onDark : rule.onLight,
                      border: selected
                          ? Border.all(
                              color: style.onPrimary,
                              width: 1.5,
                              strokeAlign: BorderSide.strokeAlignOutside,
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        rule.name,
                        maxLines: 1,
                        style: style.sans(
                          13.5,
                          bold: selected,
                          color: selected ? style.onPrimary : style.text,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A meaning on the open page, with the words drawn from the page itself.
@immutable
final class QuranPageMeaning {
  const QuranPageMeaning({required this.match, required this.words});

  final QuranWordMeaningMatch match;
  final Widget words;
}

/// All the meanings of the open page.
final class QuranPageMeaningsSheet extends StatefulWidget {
  const QuranPageMeaningsSheet({
    required this.meanings,
    required this.marksVisible,
    required this.onMarksChanged,
    super.key,
  });

  final Future<List<QuranPageMeaning>> meanings;
  final bool marksVisible;
  final ValueChanged<bool> onMarksChanged;

  @override
  State<QuranPageMeaningsSheet> createState() => _QuranPageMeaningsSheetState();
}

final class _QuranPageMeaningsSheetState extends State<QuranPageMeaningsSheet> {
  late bool _marksVisible = widget.marksVisible;

  void _setMarks(bool value) {
    setState(() => _marksVisible = value);
    widget.onMarksChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    final style = QuranReadingStyle.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .66,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 6, 20, 14),
            child: QuranSheetHeader(
              title: 'معاني الصفحة',
              onClose: () => Navigator.of(context).pop(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Material(
              color: style.fill,
              borderRadius: BorderRadius.circular(22),
              clipBehavior: Clip.antiAlias,
              child: SwitchListTile.adaptive(
                key: const ValueKey('quran-word-meanings-toggle'),
                contentPadding: const EdgeInsets.symmetric(horizontal: 18),
                title: Text(
                  'إظهار العلامات أثناء القراءة',
                  style: style.sans(15),
                ),
                activeThumbColor: Colors.white,
                activeTrackColor: style.accent,
                value: _marksVisible,
                onChanged: _setMarks,
              ),
            ),
          ),
          Flexible(
            child: FutureBuilder<List<QuranPageMeaning>>(
              future: widget.meanings,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const SizedBox(
                    height: 160,
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final meanings = snapshot.data ?? const <QuranPageMeaning>[];
                if (meanings.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                      snapshot.hasError
                          ? 'تعذر تحميل معاني الصفحة.'
                          : 'لا توجد معانٍ مسجلة لكلمات هذه الصفحة.',
                      textAlign: TextAlign.center,
                      style: style.sans(14.5, color: style.soft),
                    ),
                  );
                }
                return ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(24, 10, 24, 8),
                  itemCount: meanings.length,
                  separatorBuilder: (_, _) =>
                      Divider(height: 1, thickness: 1, color: style.line),
                  itemBuilder: (context, index) =>
                      _MeaningRow(meaning: meanings[index]),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 14),
            child: Text(
              OfflineSerajMeaningsRepository.sourceAttribution,
              textAlign: TextAlign.center,
              style: style.sans(11.5, color: style.faint),
            ),
          ),
        ],
      ),
    );
  }
}

final class _MeaningRow extends StatelessWidget {
  const _MeaningRow({required this.meaning});

  final QuranPageMeaning meaning;

  @override
  Widget build(BuildContext context) {
    final style = QuranReadingStyle.of(context);
    final entry = meaning.match.entry;
    return Semantics(
      label: '${entry.sourceText}: ${entry.meaning}',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(
                flex: 5,
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: meaning.words,
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                flex: 6,
                child: Text(
                  entry.meaning,
                  style: style.sans(14.5, color: style.soft),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
