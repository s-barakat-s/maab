import 'package:flutter/material.dart';
import 'package:tasbeh/features/home/presentation/widgets/dome/home_card.dart';
import 'package:tasbeh/features/home/presentation/widgets/dome/home_style.dart';

/// Half-width card: a small drawing, a title and one quiet line.
class HomeTile extends StatelessWidget {
  const HomeTile({
    required this.mark,
    required this.title,
    required this.detail,
    required this.onTap,
    super.key,
  });

  final Widget mark;
  final String title;

  /// Empty while it is still loading; it fades in without moving the title.
  final String detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final style = HomeStyle.of(context);
    return HomeCard(
      onTap: onTap,
      semanticLabel: detail.isEmpty ? title : '$title، $detail',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 13, 20, 15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox.square(dimension: 48, child: mark),
            const SizedBox(height: 13),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style.title(17.5),
            ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              layoutBuilder: (child, previous) => Stack(
                alignment: AlignmentDirectional.centerStart,
                children: [...previous, ?child],
              ),
              child: Text(
                detail,
                key: ValueKey(detail),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style.sans(14, color: style.faint),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The small planet of the adhkar pages, morning or evening.
class HomePlanet extends StatelessWidget {
  const HomePlanet({required this.categoryId, super.key});

  final String categoryId;

  @override
  Widget build(BuildContext context) {
    final mode = HomeStyle.of(context).dark ? 'dark' : 'light';
    return OverflowBox(
      maxWidth: 66,
      maxHeight: 66,
      child: Image.asset(
        'assets/adhkar_horizon/planet_${categoryId}_$mode.png',
        width: 66,
        height: 66,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        excludeFromSemantics: true,
      ),
    );
  }
}

/// How much of today's wird is done. The ring grows to its new value.
class HomeProgressRing extends StatelessWidget {
  const HomeProgressRing({required this.progress, super.key});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final style = HomeStyle.of(context);
    return Center(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: progress.clamp(0, 1)),
        duration: const Duration(milliseconds: 1100),
        curve: Curves.easeOutCubic,
        builder: (context, value, _) => SizedBox.square(
          dimension: 38,
          child: CircularProgressIndicator(
            value: value,
            strokeWidth: 3.5,
            strokeCap: StrokeCap.round,
            backgroundColor: style.line,
            color: style.accent,
          ),
        ),
      ),
    );
  }
}
