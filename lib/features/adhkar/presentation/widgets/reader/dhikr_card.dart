part of '../../screens/wird_reader_screen.dart';

class _DhikrCard extends StatelessWidget {
  const _DhikrCard({
    required this.categoryId,
    required this.item,
    required this.remaining,
    required this.enabled,
    this.onTap,
    this.audio,
    this.onAudioPressed,
    super.key,
  });
  final String categoryId;
  final DhikrItem item;
  final int remaining;
  final bool enabled;
  final VoidCallback? onTap;
  final DhikrAudioController? audio;
  final ValueChanged<DhikrItem>? onAudioPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final conciseSource = _conciseSource(item);
    final virtuePreview = item.virtuePreview ?? _virtuePreview(item.virtue);
    final hasMetadata = conciseSource.isNotEmpty || virtuePreview != null;
    final isAudioActive = audio?.isCurrent(item.id) ?? false;
    final card = AppGlassSurface(
      borderRadius: BorderRadius.circular(22),
      level: AppGlassSurfaceLevel.reader,
      borderColor: isAudioActive ? colors.progress : colors.outlineStrong,
      child: InkWell(
        onTap: enabled ? onTap : null,
        splashFactory: NoSplash.splashFactory,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        child: Container(
          width: double.infinity,
          height: double.infinity,
          padding: const EdgeInsets.fromLTRB(24, 26, 24, 22),
          child: Column(
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: _DhikrCounter(item: item, remaining: remaining),
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (item.instruction != null) ...[
                          _PracticeInstruction(text: item.instruction!),
                          const SizedBox(height: 12),
                        ],
                        Text(
                          item.text,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: AppFonts.editorialFor(item.text),
                            height: 1.85,
                            fontWeight: FontWeight.w400,
                          ).copyWith(fontSize: _dhikrFontSize(item)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Divider(color: colors.divider.withValues(alpha: .55)),
              const SizedBox(height: 8),
              if (!item.isPrelude && onAudioPressed != null)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: _DhikrAudioAction(
                    active: audio?.isCurrent(item.id) ?? false,
                    phase: audio?.phase,
                    status: audio?.status,
                    onPressed: () => onAudioPressed!(item),
                  ),
                ),
              if (hasMetadata)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (conciseSource.isNotEmpty)
                        Text(
                          conciseSource,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                fontFamily: AppFonts.ui,
                                color: colors.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      if (virtuePreview != null) ...[
                        if (conciseSource.isNotEmpty) const SizedBox(height: 3),
                        Text(
                          'الفضل: $virtuePreview',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                fontFamily: AppFonts.ui,
                                color: colors.textSecondary,
                                height: 1.45,
                              ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (!enabled) return card;
    return _DhikrDetailsTransition(item: item, child: card);
  }
}

/// Counter pill: remaining is the hero number, with done/original and a
/// calm progress bar so every tap gives instant, readable feedback.
class _DhikrCounter extends StatelessWidget {
  const _DhikrCounter({
    required this.item,
    required this.remaining,
    this.compact = false,
  });

  final DhikrItem item;
  final int remaining;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final total = item.repeatCount;
    final safeRemaining = remaining.clamp(0, total);
    final done = total - safeRemaining;
    final complete = !item.isPrelude && safeRemaining == 0;
    return Container(
      width: item.isPrelude
          ? null
          : (compact ? 176 : 216) *
                MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.7),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 14,
        vertical: compact ? 8 : 10,
      ),
      decoration: BoxDecoration(
        color: colors.counterSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: complete
              ? colors.progress
              : colors.outline.withValues(alpha: .7),
        ),
      ),
      child: item.isPrelude
          ? Text(
              'مقدمة الورد',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: colors.secondary,
                fontWeight: FontWeight.w700,
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (complete)
                      Icon(
                        Icons.check_circle_rounded,
                        size: compact ? 22 : 26,
                        color: colors.progress,
                      )
                    else
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        transitionBuilder: (child, animation) =>
                            ScaleTransition(
                              scale: Tween<double>(
                                begin: 1.25,
                                end: 1,
                              ).animate(animation),
                              child: FadeTransition(
                                opacity: animation,
                                child: child,
                              ),
                            ),
                        child: Text(
                          ArabicNumerals.integer(safeRemaining),
                          key: ValueKey(safeRemaining),
                          style: TextStyle(
                            fontFamily: AppFonts.ui,
                            fontSize: compact ? 22 : 26,
                            height: 1,
                            fontWeight: FontWeight.w800,
                            color: colors.secondary,
                          ),
                        ),
                      ),
                    const SizedBox(width: 6),
                    Text(
                      complete ? 'اكتمل' : 'متبقية',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'تم ${ArabicNumerals.integer(done)} من ${ArabicNumerals.integer(total)}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                TweenAnimationBuilder<double>(
                  tween: Tween(end: total == 0 ? 0 : done / total),
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, _) => ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: value,
                      minHeight: 5,
                      backgroundColor: colors.outline.withValues(alpha: .35),
                      color: colors.progress,
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _PracticeInstruction extends StatelessWidget {
  const _PracticeInstruction({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: TextAlign.center,
    style: Theme.of(context).textTheme.bodySmall?.copyWith(
      fontFamily: AppFonts.ui,
      color: context.appColors.textSecondary,
      height: 1.55,
      fontWeight: FontWeight.w600,
    ),
  );
}

int _dhikrLength(DhikrItem item) => item.text.runes.length;

bool _isLongDhikr(DhikrItem item) => _dhikrLength(item) > 600;

bool _isMediumDhikr(DhikrItem item) => _dhikrLength(item) > 360;

double _dhikrFontSize(DhikrItem item) {
  if (_isLongDhikr(item)) return 22;
  if (_isMediumDhikr(item)) return 24;
  return 26;
}

String _conciseSource(DhikrItem item) {
  if (item.surah != null) {
    final ayah = item.ayahFrom == null
        ? ''
        : item.ayahTo != null && item.ayahTo != item.ayahFrom
        ? ': ${ArabicNumerals.integer(item.ayahFrom!)}–${ArabicNumerals.integer(item.ayahTo!)}'
        : ': ${ArabicNumerals.integer(item.ayahFrom!)}';
    return '${item.surah}$ayah';
  }
  return item.source ?? '';
}

String? _virtuePreview(String? virtue) {
  if (virtue == null) return null;
  var preview = virtue.trim();
  if (preview.isEmpty) return null;

  // A leading bracketed citation is useful in the details sheet, but the card
  // already has a dedicated concise source line.
  preview = preview.replaceFirst(RegExp(r'^\[[^\]]+\]\s*'), '').trim();
  if (preview.isEmpty) return null;
  const limit = 150;
  if (preview.runes.length <= limit) return preview;

  final shortened = String.fromCharCodes(preview.runes.take(limit));
  RegExpMatch? sentenceEnd;
  for (final match in RegExp(r'[.!؟؛]').allMatches(shortened)) {
    sentenceEnd = match;
  }
  if (sentenceEnd != null && sentenceEnd.end >= 70) {
    return shortened.substring(0, sentenceEnd.end).trim();
  }
  return '${shortened.trimRight()}…';
}
