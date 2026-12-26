import 'package:flutter/material.dart';
import 'package:tasbeh/features/all_maab/presentation/all_maab_style.dart';
import 'package:tasbeh/features/all_maab/presentation/widgets/horizon_card_painter.dart';
import 'package:tasbeh/features/all_maab/presentation/widgets/pressable.dart';
import 'package:tasbeh/features/quran/domain/personal/quran_personal_models.dart';
import 'package:tasbeh/shared/widgets/rafiqi_svg_icon.dart';

/// The large card: back to the page the user stopped at.
class ContinueReadingCard extends StatelessWidget {
  const ContinueReadingCard({
    required this.position,
    required this.ready,
    required this.rise,
    required this.onTap,
    super.key,
  });

  /// Null when nothing has been read yet.
  final QuranReadingPosition? position;

  /// False until the last position is known; the words wait for it.
  final bool ready;

  /// 0 → 1 while the page opens: the horizon comes up into place.
  final Animation<double> rise;
  final VoidCallback onTap;

  static const _corner = BorderRadius.all(Radius.circular(36));

  @override
  Widget build(BuildContext context) {
    final style = AllMaabStyle.of(context);
    final surah = position?.surahName;
    final title = surah == null ? 'القرآن الكريم' : 'سورة $surah';
    final detail = position == null
        ? 'ابدأ القراءة'
        : 'أكمل القراءة، صفحة ${position!.pageNumber}';
    return Pressable(
      label: '$title، $detail',
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 160),
        decoration: BoxDecoration(
          borderRadius: _corner,
          boxShadow: style.skyShadow,
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: _corner,
          border: Border.all(color: style.skyLine),
        ),
        child: ClipRRect(
          borderRadius: _corner,
          child: Stack(
            children: [
              Positioned.fill(
                top: -_Sky.travel,
                child: _Sky(rise: rise),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(24, 16, 24, 72),
                child: AnimatedOpacity(
                  opacity: ready ? 1 : 0,
                  duration: const Duration(milliseconds: 260),
                  child: Align(
                    alignment: AlignmentDirectional.topStart,
                    heightFactor: 1,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            title,
                            style: AllMaabStyle.serif(34, style.skyText),
                          ),
                        ),
                        Text(
                          detail,
                          style: AllMaabStyle.sans(
                            14.5,
                            style.skyText.withValues(alpha: .88),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              PositionedDirectional(
                end: 18,
                bottom: 16,
                child: _Go(style: style),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Sky extends StatelessWidget {
  const _Sky({required this.rise});

  final Animation<double> rise;

  /// How far below its place the horizon starts. The sky is this much taller
  /// than the card, so its top edge never shows.
  static const travel = 26.0;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedBuilder(
      animation: rise,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, travel * (1 - rise.value)),
        child: child,
      ),
      child: RepaintBoundary(
        child: CustomPaint(
          painter: HorizonCardPainter(dark: dark, overhang: travel),
        ),
      ),
    );
  }
}

class _Go extends StatelessWidget {
  const _Go({required this.style});

  final AllMaabStyle style;

  @override
  Widget build(BuildContext context) => Container(
    width: 48,
    height: 48,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: style.action,
      ),
      boxShadow: style.actionShadow,
    ),
    child: Transform.flip(
      flipX: true,
      child: RafiqiSvgIcon(
        'assets/icons/svg/all_maab_chevron.svg',
        size: 20,
        color: style.onAction,
      ),
    ),
  );
}
