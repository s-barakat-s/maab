import 'package:flutter/material.dart';
import 'package:tasbeh/shared/horizon/horizon_palette.dart';

/// A name and its value; opens the details behind it.
class JourneySummaryRow extends StatelessWidget {
  const JourneySummaryRow({
    required this.title,
    required this.value,
    required this.onTap,
    super.key,
  });

  final String title, value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = HorizonPalette.of(context);
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Text(title, style: p.serif(19)),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    value,
                    textAlign: TextAlign.end,
                    style: p.sans(14.5, color: p.soft),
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
