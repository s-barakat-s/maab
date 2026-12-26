import 'package:flutter/material.dart';

/// Even rows of cards. A short last row stretches, so there is never a hole.
class FeatureGrid extends StatelessWidget {
  const FeatureGrid({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = (constraints.maxWidth / 200).ceil().clamp(2, 4);
      return Column(
        children: [
          for (var start = 0; start < children.length; start += columns)
            Padding(
              padding: EdgeInsets.only(top: start == 0 ? 0 : 12),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 14,
                  children: [
                    for (final child in children.skip(start).take(columns))
                      Expanded(child: child),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}
