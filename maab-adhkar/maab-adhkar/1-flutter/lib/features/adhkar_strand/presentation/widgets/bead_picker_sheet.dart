import 'package:flutter/widgets.dart';

import '../../../../../lib/features/tasbeeh/domain/bead_style.dart';
import '../../../../../lib/features/tasbeeh/presentation/widgets/bead_style_sheet.dart' show TasbeehButton;
import '../../../../../lib/features/tasbeeh/presentation/widgets/tasbeeh_theme.dart';

/// The six bead materials in one row, low enough to leave the strand in sight.
class BeadPickerSheet extends StatelessWidget {
  const BeadPickerSheet({
    super.key,
    required this.theme,
    required this.style,
    required this.bottomInset,
    required this.onStyle,
    required this.onSave,
  });

  final TasbeehTheme theme;
  final BeadStyle style;
  final double bottomInset;
  final ValueChanged<BeadStyle> onStyle;
  final VoidCallback onSave;

  /// Without the bottom inset.
  static const double height = 176;

  @override
  Widget build(BuildContext context) => Container(
    height: height + bottomInset,
    padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
    decoration: BoxDecoration(
      color: theme.sheet,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(34)),
      boxShadow: [
        BoxShadow(color: theme.sheetShadow, blurRadius: 46, offset: const Offset(0, -16)),
      ],
    ),
    child: Column(
      children: [
        Row(
          children: [
            for (final s in BeadStyle.values)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: s == style,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onStyle(s),
                    child: Column(
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          width: 52,
                          height: 52,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              width: 2,
                              color: theme.text.withAlpha(s == style ? 255 : 0),
                            ),
                          ),
                          child: Image.asset(
                            s.beadAsset,
                            width: 38,
                            height: 38,
                            filterQuality: FilterQuality.medium,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          s.label,
                          style: theme.sans(
                            12.5,
                            bold: s == style,
                            color: s == style ? theme.text : theme.textSoft,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 22),
        TasbeehButton(theme: theme, label: 'حفظ', onTap: onSave),
      ],
    ),
  );
}
