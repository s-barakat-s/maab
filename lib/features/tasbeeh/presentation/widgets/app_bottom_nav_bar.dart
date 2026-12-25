import 'package:flutter/material.dart';
import 'package:tasbeh/core/assets/rafiqi_icons.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/shared/widgets/app_glass_surface.dart';
import 'package:tasbeh/shared/widgets/rafiqi_svg_icon.dart';

class AppBottomNavBar extends StatelessWidget {
  const AppBottomNavBar({
    required this.currentIndex,
    required this.onChanged,
    super.key,
  });

  static const height = 72.0;

  /// The last destination opens over the page rather than in its place.
  static const radioIndex = 4;

  /// Null while a page that has no place on the bar is open.
  final int? currentIndex;
  final ValueChanged<int> onChanged;

  static const _items = [
    (RafiqiIcons.home, 'الرئيسية'),
    (RafiqiIcons.adhkar, 'الأذكار'),
    (RafiqiIcons.quran, 'القرآن'),
    (RafiqiIcons.adhan, 'الأذان'),
    (RafiqiIcons.radio, 'الإذاعة'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final rafiqiCardSurface = colors.isRafiqi
        ? theme.brightness == Brightness.light
              ? AppPalette.rafiqiLightCardSurface
              : AppPalette.rafiqiDarkCardSurface
        : null;
    final radius = BorderRadius.circular(height / 2);
    return AppGlassSurface(
      borderRadius: radius,
      backgroundColor: rafiqiCardSurface,
      child: SizedBox(
        height: height,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              for (final (index, (icon, label)) in _items.indexed)
                Expanded(
                  child: _Destination(
                    icon: icon,
                    label: label,
                    selected: currentIndex == index,
                    onTap: () => onChanged(index),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Destination extends StatelessWidget {
  const _Destination({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String icon, label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: InkResponse(
        onTap: onTap,
        containedInkWell: true,
        customBorder: const StadiumBorder(),
        child: TweenAnimationBuilder<Color?>(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          tween: ColorTween(
            end: selected ? colors.textPrimary : colors.navigationInactive,
          ),
          builder: (context, color, _) => Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              RafiqiSvgIcon(icon, size: 23, color: color!),
              const SizedBox(height: 5),
              // The bar keeps its height, so its words only grow a little.
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.2,
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.fade,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: color,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
