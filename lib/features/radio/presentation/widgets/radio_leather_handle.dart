import 'package:flutter/material.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_material_surface.dart';

class RadioLeatherHandle extends StatelessWidget {
  const RadioLeatherHandle({required this.tokens, super.key});

  final RadioVisualTokens tokens;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: IgnorePointer(
      child: ExcludeSemantics(
        child: Image.asset(
          RadioMaterialAssets.leatherHandle,
          fit: BoxFit.contain,
          alignment: Alignment.bottomCenter,
          filterQuality: FilterQuality.medium,
          // Procedural fallback if the asset ever fails to load.
          errorBuilder: (_, _, _) => CustomPaint(
            painter: _LeatherHandlePainter(tokens),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    ),
  );
}

class _LeatherHandlePainter extends CustomPainter {
  const _LeatherHandlePainter(this.tokens);

  final RadioVisualTokens tokens;

  @override
  void paint(Canvas canvas, Size size) {
    final left = size.width * .24;
    final right = size.width * .76;
    final top = size.height * .12;
    final bottom = size.height * .86;
    final handle = Path()
      ..moveTo(left, bottom)
      ..cubicTo(size.width * .31, top, size.width * .69, top, right, bottom);
    final shadow = Paint()
      ..color = Colors.black.withValues(alpha: .38)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 26
      ..strokeCap = StrokeCap.round;
    canvas.save();
    canvas.translate(0, 4);
    canvas.drawPath(handle, shadow);
    canvas.restore();
    final leather = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [tokens.leather, tokens.leatherDark, tokens.leather],
      ).createShader(Offset.zero & size)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 22
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(handle, leather);
    canvas.drawPath(
      handle,
      Paint()
        ..color = tokens.stitch.withValues(alpha: .88)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round,
    );

    for (final x in [left, right]) {
      final mount = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(x, bottom + 5), width: 42, height: 24),
        const Radius.circular(6),
      );
      canvas.drawRRect(
        mount.shift(const Offset(0, 3)),
        Paint()..color = Colors.black.withValues(alpha: .32),
      );
      canvas.drawRRect(
        mount,
        Paint()
          ..shader = LinearGradient(
            colors: [tokens.brassHighlight, tokens.brass, tokens.woodFrameDark],
          ).createShader(mount.outerRect),
      );
      canvas.drawCircle(
        Offset(x, bottom + 5),
        4,
        Paint()..color = tokens.woodFrameDark,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LeatherHandlePainter oldDelegate) =>
      oldDelegate.tokens != tokens;
}
