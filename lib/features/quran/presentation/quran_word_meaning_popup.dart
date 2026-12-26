import 'package:flutter/material.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/features/quran/application/meanings/offline_seraj_meanings.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/presentation/quran_reading_style.dart';

final class QuranMeaningSelectionController extends ValueNotifier<WordKey?> {
  QuranMeaningSelectionController() : super(null);

  bool handleTap(WordKey? tappedWord, {required bool isEligible}) {
    if (value != null) {
      value = !isEligible || tappedWord == value ? null : tappedWord;
      return true;
    }
    if (!isEligible || tappedWord == null) return false;
    value = tappedWord;
    return true;
  }

  /// Moves straight to another meaning, from the arrows of the open card.
  void select(WordKey word) => value = word;

  void dismiss() {
    if (value != null) value = null;
  }
}

/// Where the open meaning sits among the meanings of its page.
@immutable
final class QuranMeaningSteps {
  const QuranMeaningSteps({
    required this.position,
    required this.total,
    this.onPrevious,
    this.onNext,
  });

  final int position;
  final int total;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
}

final class QuranWordMeaningPopupCard extends StatelessWidget {
  const QuranWordMeaningPopupCard({
    required this.match,
    this.steps,
    this.showSourceText = true,
    super.key,
  });

  final QuranWordMeaningMatch match;
  final QuranMeaningSteps? steps;

  /// False where the word itself stays lit on the page behind the card.
  final bool showSourceText;

  @override
  Widget build(BuildContext context) {
    final style = QuranReadingStyle.of(context);
    final foreground = style.onBubble;
    final steps = this.steps;
    return Semantics(
      container: true,
      liveRegion: true,
      label:
          '${match.entry.sourceText}: ${match.entry.meaning}. '
          'المصدر ${OfflineSerajMeaningsRepository.sourceAttribution}',
      child: Material(
        key: const ValueKey('quran-word-meaning-popup'),
        color: style.bubble,
        elevation: 10,
        shadowColor: Colors.black54,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        if (showSourceText)
                          TextSpan(
                            text: '${match.entry.sourceText}: ',
                            style: const TextStyle(fontWeight: FontWeight.w500),
                          ),
                        TextSpan(text: match.entry.meaning),
                      ],
                    ),
                    textAlign: TextAlign.center,
                    style: style.title(18, color: foreground),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 2, 12, 11),
                child: Row(
                  children: [
                    if (steps != null)
                      _MeaningStepButton(
                        key: const ValueKey('quran-meaning-previous'),
                        label: 'المعنى السابق',
                        glyph: QuranGlyph.back,
                        onPressed: steps.onPrevious,
                      ),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (steps != null)
                            Text(
                              'المعنى '
                              '${ArabicNumerals.integer(steps.position)} من '
                              '${ArabicNumerals.integer(steps.total)}',
                              maxLines: 1,
                              style: style.sans(
                                12,
                                color: foreground.withValues(alpha: .78),
                              ),
                            ),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              OfflineSerajMeaningsRepository.sourceAttribution,
                              maxLines: 1,
                              style: style.sans(
                                9.5,
                                color: foreground.withValues(alpha: .62),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (steps != null)
                      _MeaningStepButton(
                        key: const ValueKey('quran-meaning-next'),
                        label: 'المعنى التالي',
                        glyph: QuranGlyph.chevron,
                        onPressed: steps.onNext,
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

final class _MeaningStepButton extends StatelessWidget {
  const _MeaningStepButton({
    required this.label,
    required this.glyph,
    required this.onPressed,
    super.key,
  });

  final String label;
  final QuranGlyph glyph;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final foreground = QuranReadingStyle.of(context).onBubble;
    return QuranRoundButton(
      glyph: glyph,
      label: label,
      size: 40,
      iconSize: 17,
      color: foreground,
      background: foreground.withValues(alpha: .09),
      onPressed: onPressed,
    );
  }
}

final class QuranMeaningPointer extends StatelessWidget {
  const QuranMeaningPointer({required this.pointsUp, super.key});

  final bool pointsUp;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size(18, 9),
    painter: _MeaningPointerPainter(
      color: QuranReadingStyle.of(context).bubble,
      pointsUp: pointsUp,
    ),
  );
}

final class QuranAnchoredMeaningPopup extends StatelessWidget {
  const QuranAnchoredMeaningPopup({
    required this.anchorRect,
    required this.match,
    this.steps,
    this.showSourceText = true,
    this.onTapOutside,
    super.key,
  });

  final Rect anchorRect;
  final QuranWordMeaningMatch match;
  final QuranMeaningSteps? steps;
  final bool showSourceText;
  final VoidCallback? onTapOutside;

  @override
  Widget build(BuildContext context) => TapRegion(
    onTapUpOutside: onTapOutside == null ? null : (_) => onTapOutside!(),
    child: CustomMultiChildLayout(
      delegate: _AnchoredMeaningLayoutDelegate(
        anchorRect,
        MediaQuery.paddingOf(context),
      ),
      children: [
        LayoutId(
          id: _MeaningLayoutId.card,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {},
            child: QuranWordMeaningPopupCard(
              match: match,
              steps: steps,
              showSourceText: showSourceText,
            ),
          ),
        ),
        LayoutId(
          id: _MeaningLayoutId.pointerUp,
          child: const QuranMeaningPointer(pointsUp: true),
        ),
        LayoutId(
          id: _MeaningLayoutId.pointerDown,
          child: const QuranMeaningPointer(pointsUp: false),
        ),
      ],
    ),
  );
}

enum _MeaningLayoutId { card, pointerUp, pointerDown }

final class _AnchoredMeaningLayoutDelegate extends MultiChildLayoutDelegate {
  _AnchoredMeaningLayoutDelegate(this.anchorRect, this.safeInsets);

  final Rect anchorRect;
  final EdgeInsets safeInsets;

  @override
  void performLayout(Size size) {
    const edge = 12.0;
    const gap = 12.0;
    const pointerSize = Size(18, 9);
    final safeLeft = safeInsets.left + edge;
    final safeTop = safeInsets.top + edge;
    final safeRight = size.width - safeInsets.right - edge;
    final safeBottom = size.height - safeInsets.bottom - edge;
    final maxCardWidth = (safeRight - safeLeft).clamp(0.0, 300.0);
    final availableCardHeight = (safeBottom - safeTop).clamp(0.0, 230.0);
    final maxCardHeight = (size.height * .34).clamp(0.0, availableCardHeight);
    final cardSize = layoutChild(
      _MeaningLayoutId.card,
      BoxConstraints(
        minWidth: maxCardWidth < 220 ? maxCardWidth : 220,
        maxWidth: maxCardWidth,
        maxHeight: maxCardHeight,
      ),
    );
    layoutChild(_MeaningLayoutId.pointerUp, BoxConstraints.tight(pointerSize));
    layoutChild(
      _MeaningLayoutId.pointerDown,
      BoxConstraints.tight(pointerSize),
    );

    final roomAbove = anchorRect.top - safeTop;
    final placeAbove = roomAbove >= cardSize.height + gap;
    final unclampedTop = placeAbove
        ? anchorRect.top - cardSize.height - gap
        : anchorRect.bottom + gap;
    final top = unclampedTop.clamp(
      safeTop,
      (safeBottom - cardSize.height).clamp(safeTop, safeBottom),
    );
    final left = (anchorRect.center.dx - cardSize.width / 2).clamp(
      safeLeft,
      (safeRight - cardSize.width).clamp(safeLeft, safeRight),
    );
    positionChild(_MeaningLayoutId.card, Offset(left, top));

    final pointerLeft = (anchorRect.center.dx - pointerSize.width / 2).clamp(
      left + 20,
      left + cardSize.width - pointerSize.width - 20,
    );
    if (placeAbove) {
      positionChild(
        _MeaningLayoutId.pointerDown,
        Offset(pointerLeft, top + cardSize.height - 1),
      );
      positionChild(_MeaningLayoutId.pointerUp, const Offset(-100, -100));
    } else {
      positionChild(
        _MeaningLayoutId.pointerUp,
        Offset(pointerLeft, top - pointerSize.height + 1),
      );
      positionChild(_MeaningLayoutId.pointerDown, const Offset(-100, -100));
    }
  }

  @override
  bool shouldRelayout(_AnchoredMeaningLayoutDelegate oldDelegate) =>
      oldDelegate.anchorRect != anchorRect ||
      oldDelegate.safeInsets != safeInsets;
}

final class _MeaningPointerPainter extends CustomPainter {
  const _MeaningPointerPainter({required this.color, required this.pointsUp});

  final Color color;
  final bool pointsUp;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    if (pointsUp) {
      path
        ..moveTo(0, size.height)
        ..quadraticBezierTo(size.width * .36, size.height, size.width / 2, 0)
        ..quadraticBezierTo(
          size.width * .64,
          size.height,
          size.width,
          size.height,
        );
    } else {
      path
        ..moveTo(0, 0)
        ..quadraticBezierTo(size.width * .36, 0, size.width / 2, size.height)
        ..quadraticBezierTo(size.width * .64, 0, size.width, 0);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_MeaningPointerPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.pointsUp != pointsUp;
}
