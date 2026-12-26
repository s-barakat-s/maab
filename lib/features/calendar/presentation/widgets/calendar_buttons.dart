import 'package:flutter/material.dart';
import 'package:tasbeh/features/adhkar_horizon/presentation/widgets/horizon_icons.dart';

import '../calendar_style.dart';

/// A round button over the sky.
class CalendarButton extends StatelessWidget {
  const CalendarButton({
    super.key,
    required this.style,
    required this.color,
    required this.unit,
    required this.tooltip,
    required this.onTap,
    required this.child,
  });

  final CalendarStyle style;
  final Color color;
  final double unit;
  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        boxShadow: style.buttonShadow,
      ),
      child: Material(
        type: MaterialType.transparency,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox.square(
            dimension: 46 * unit,
            child: Center(child: child),
          ),
        ),
      ),
    ),
  );
}

/// Back, in the direction of the page: right in Arabic.
class BackGlyph extends StatelessWidget {
  const BackGlyph({super.key, required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) =>
      HorizonIcon(HorizonGlyph.back, color: color, size: size);
}

class SearchGlyph extends StatelessWidget {
  const SearchGlyph({super.key, required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) =>
      HorizonIcon(HorizonGlyph.search, color: color, size: size);
}

/// Three lines.
class ListGlyph extends StatelessWidget {
  const ListGlyph({super.key, required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _ListPainter(color));
}

class _ListPainter extends CustomPainter {
  const _ListPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 24;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.8 * u
      ..strokeCap = StrokeCap.round;
    for (final y in const [7.0, 12.0, 17.0]) {
      canvas.drawLine(Offset(4 * u, y * u), Offset(20 * u, y * u), paint);
    }
  }

  @override
  bool shouldRepaint(_ListPainter old) => old.color != color;
}
