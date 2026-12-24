import 'package:flutter/widgets.dart';

import '../../domain/bead_style.dart';
import 'tasbeeh_theme.dart';

/// Content of "شكل السبحة": six bead materials, bead count, save.
class BeadStyleSheet extends StatelessWidget {
  const BeadStyleSheet({
    super.key,
    required this.theme,
    required this.style,
    required this.target,
    required this.onStyle,
    required this.onTarget,
    required this.onSave,
  });

  final TasbeehTheme theme;
  final BeadStyle style;
  final int target;
  final ValueChanged<BeadStyle> onStyle;
  final ValueChanged<int> onTarget;
  final VoidCallback onSave;

  static const double height = 480;
  static const List<int> counts = [33, 99, 100];

  @override
  Widget build(BuildContext context) {
    const styles = BeadStyle.values;
    return Container(
      height: height,
      padding: const EdgeInsets.fromLTRB(24, 30, 24, 0),
      decoration: BoxDecoration(
        color: theme.sheet,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(34)),
        boxShadow: [
          BoxShadow(
            color: theme.sheetShadow,
            blurRadius: 46,
            offset: const Offset(0, -16),
          ),
        ],
      ),
      child: Column(
        children: [
          for (var row = 0; row < styles.length; row += 3) ...[
            if (row > 0) const SizedBox(height: 18),
            Row(
              children: [
                for (final s in styles.skip(row).take(3))
                  Expanded(
                    child: _BeadOption(theme, s, s == style, () => onStyle(s)),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 26),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('عدد الحبات', style: theme.sans(16, bold: true)),
                ),
              ),
              _CountSwitch(theme, target, onTarget),
            ],
          ),
          const SizedBox(height: 26),
          TasbeehButton(
            key: const ValueKey('save-bead-appearance'),
            theme: theme,
            label: 'حفظ',
            onTap: onSave,
          ),
        ],
      ),
    );
  }
}

class _BeadOption extends StatelessWidget {
  const _BeadOption(this.theme, this.style, this.selected, this.onTap);

  final TasbeehTheme theme;
  final BeadStyle style;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      key: ValueKey('bead-style-${style.name}'),
      onTap: onTap,
      child: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            width: 76,
            height: 76,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                width: 2,
                color: selected ? theme.text : theme.text.withAlpha(0),
              ),
            ),
            child: Image.asset(
              style.beadAsset,
              width: 58,
              height: 58,
              filterQuality: FilterQuality.medium,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            style.label,
            style: theme.sans(
              14,
              bold: selected,
              color: selected ? theme.text : theme.textSoft,
            ),
          ),
        ],
      ),
    ),
  );
}

class _CountSwitch extends StatelessWidget {
  const _CountSwitch(this.theme, this.value, this.onChanged);

  final TasbeehTheme theme;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    width: 210,
    height: 48,
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: theme.fill,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Row(
      children: [
        for (final n in BeadStyleSheet.counts)
          Expanded(
            child: Semantics(
              button: true,
              selected: n == value,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(n),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: n == value
                        ? theme.primary
                        : theme.primary.withAlpha(0),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '$n',
                    style: theme.number(
                      16,
                      weight: n == value ? FontWeight.w600 : FontWeight.w500,
                      color: n == value ? theme.onPrimary : theme.textSoft,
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

/// Full-width pill button shared by the sheet and the completion page.
class TasbeehButton extends StatelessWidget {
  const TasbeehButton({
    super.key,
    required this.theme,
    required this.label,
    required this.onTap,
  });

  final TasbeehTheme theme;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        height: 54,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: theme.primary,
          borderRadius: BorderRadius.circular(27),
        ),
        child: Text(
          label,
          style: theme.sans(16.5, bold: true, color: theme.onPrimary),
        ),
      ),
    ),
  );
}
