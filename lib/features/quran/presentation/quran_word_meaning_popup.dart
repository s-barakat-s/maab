import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/application/meanings/offline_seraj_meanings.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';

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

  void dismiss() {
    if (value != null) value = null;
  }
}

final class QuranWordMeaningPopupCard extends StatelessWidget {
  const QuranWordMeaningPopupCard({required this.match, super.key});

  final QuranWordMeaningMatch match;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final cream = colors.onPrimary;
    return Semantics(
      container: true,
      liveRegion: true,
      label:
          '${match.entry.sourceText}: ${match.entry.meaning}. '
          'المصدر ${OfflineSerajMeaningsRepository.sourceAttribution}',
      child: Material(
        key: const ValueKey('quran-word-meaning-popup'),
        color: colors.primary,
        elevation: 8,
        shadowColor: Colors.black45,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 13, 16, 11),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${match.entry.sourceText}: ',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      TextSpan(text: match.entry.meaning),
                    ],
                  ),
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontFamily: AppFonts.thmanyahSans,
                    fontSize: 16,
                    height: 1.65,
                    color: cream,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  OfflineSerajMeaningsRepository.sourceAttribution,
                  textAlign: TextAlign.right,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppFonts.thmanyahSans,
                    fontSize: 10.5,
                    height: 1.4,
                    color: cream.withValues(alpha: .72),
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

final class QuranMeaningPointer extends StatelessWidget {
  const QuranMeaningPointer({required this.pointsUp, super.key});

  final bool pointsUp;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size(18, 9),
    painter: _MeaningPointerPainter(
      color: context.appColors.primary,
      pointsUp: pointsUp,
    ),
  );
}

final class QuranAnchoredMeaningPopup extends StatelessWidget {
  const QuranAnchoredMeaningPopup({
    required this.anchorRect,
    required this.match,
    this.onTapOutside,
    super.key,
  });

  final Rect anchorRect;
  final QuranWordMeaningMatch match;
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
            child: QuranWordMeaningPopupCard(match: match),
          ),
        ),
        LayoutId(
          id: _MeaningLayoutId.pointerUp,
          child: QuranMeaningPointer(pointsUp: true),
        ),
        LayoutId(
          id: _MeaningLayoutId.pointerDown,
          child: QuranMeaningPointer(pointsUp: false),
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
    const gap = 10.0;
    const pointerSize = Size(18, 9);
    final safeLeft = safeInsets.left + edge;
    final safeTop = safeInsets.top + edge;
    final safeRight = size.width - safeInsets.right - edge;
    final safeBottom = size.height - safeInsets.bottom - edge;
    final maxCardWidth = (safeRight - safeLeft).clamp(0.0, 320.0);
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
      left + 14,
      left + cardSize.width - pointerSize.width - 14,
    );
    if (placeAbove) {
      positionChild(
        _MeaningLayoutId.pointerDown,
        Offset(pointerLeft, top + cardSize.height - 1),
      );
      positionChild(_MeaningLayoutId.pointerUp, Offset(-100, -100));
    } else {
      positionChild(
        _MeaningLayoutId.pointerUp,
        Offset(pointerLeft, top - pointerSize.height + 1),
      );
      positionChild(_MeaningLayoutId.pointerDown, Offset(-100, -100));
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
        ..moveTo(size.width / 2, 0)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height);
    } else {
      path
        ..moveTo(0, 0)
        ..lineTo(size.width, 0)
        ..lineTo(size.width / 2, size.height);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_MeaningPointerPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.pointsUp != pointsUp;
}
