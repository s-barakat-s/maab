import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Draws a supplied physical-material asset with manual nine-slicing.
///
/// Flutter's image cache owns the decoded [ui.Image]. The painter only issues
/// up to nine cheap drawImageRect operations and never performs per-pixel work
/// or creates an offscreen layer. A center slice touching the top/bottom edges
/// naturally becomes a horizontal three-slice.
class RadioAssetPatch extends StatefulWidget {
  const RadioAssetPatch({
    required this.asset,
    required this.centerSlice,
    this.fallback,
    this.filterQuality = FilterQuality.medium,
    super.key,
  });

  final String asset;
  final Rect centerSlice;
  final Widget? fallback;
  final FilterQuality filterQuality;

  @override
  State<RadioAssetPatch> createState() => _RadioAssetPatchState();
}

class _RadioAssetPatchState extends State<RadioAssetPatch> {
  ui.Image? _image;
  ImageStream? _stream;
  ImageStreamListener? _listener;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant RadioAssetPatch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.asset != widget.asset) {
      _detach();
      _image = null;
      _resolve();
    }
  }

  void _resolve() {
    if (_stream != null) return;
    _stream = AssetImage(
      widget.asset,
    ).resolve(createLocalImageConfiguration(context));
    _listener = ImageStreamListener(
      (info, _) {
        if (mounted) setState(() => _image = info.image);
      },
      onError: (_, _) {
        if (mounted) setState(() => _image = null);
      },
    );
    _stream!.addListener(_listener!);
  }

  void _detach() {
    final listener = _listener;
    if (listener != null) _stream?.removeListener(listener);
    _listener = null;
    _stream = null;
  }

  @override
  void dispose() {
    _detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (image == null) widget.fallback ?? const SizedBox.expand(),
        if (image != null)
          CustomPaint(
            painter: _RadioAssetPatchPainter(
              image: image,
              centerSlice: widget.centerSlice,
              filterQuality: widget.filterQuality,
            ),
          ),
      ],
    );
  }
}

class _RadioAssetPatchPainter extends CustomPainter {
  const _RadioAssetPatchPainter({
    required this.image,
    required this.centerSlice,
    required this.filterQuality,
  });

  final ui.Image image;
  final Rect centerSlice;
  final FilterQuality filterQuality;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final sourceWidth = image.width.toDouble();
    final sourceHeight = image.height.toDouble();
    final slice = Rect.fromLTRB(
      centerSlice.left.clamp(0, sourceWidth).toDouble(),
      centerSlice.top.clamp(0, sourceHeight).toDouble(),
      centerSlice.right.clamp(0, sourceWidth).toDouble(),
      centerSlice.bottom.clamp(0, sourceHeight).toDouble(),
    );
    if (slice.left > slice.right || slice.top > slice.bottom) return;

    final uniformScale = math.min(
      size.width / sourceWidth,
      size.height / sourceHeight,
    );
    var left = slice.left * uniformScale;
    var right = (sourceWidth - slice.right) * uniformScale;
    var top = slice.top * uniformScale;
    var bottom = (sourceHeight - slice.bottom) * uniformScale;

    final horizontalCaps = left + right;
    if (horizontalCaps > size.width && horizontalCaps > 0) {
      final factor = size.width / horizontalCaps;
      left *= factor;
      right *= factor;
    }
    final verticalCaps = top + bottom;
    if (verticalCaps > size.height && verticalCaps > 0) {
      final factor = size.height / verticalCaps;
      top *= factor;
      bottom *= factor;
    }

    final sourceX = [0.0, slice.left, slice.right, sourceWidth];
    final sourceY = [0.0, slice.top, slice.bottom, sourceHeight];
    final targetX = [0.0, left, size.width - right, size.width];
    final targetY = [0.0, top, size.height - bottom, size.height];
    final paint = Paint()..filterQuality = filterQuality;

    for (var row = 0; row < 3; row++) {
      for (var column = 0; column < 3; column++) {
        final source = Rect.fromLTRB(
          sourceX[column],
          sourceY[row],
          sourceX[column + 1],
          sourceY[row + 1],
        );
        final target = Rect.fromLTRB(
          targetX[column],
          targetY[row],
          targetX[column + 1],
          targetY[row + 1],
        );
        if (source.width <= 0 ||
            source.height <= 0 ||
            target.width <= 0 ||
            target.height <= 0) {
          continue;
        }
        canvas.drawImageRect(image, source, target, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RadioAssetPatchPainter oldDelegate) =>
      oldDelegate.image != image ||
      oldDelegate.centerSlice != centerSlice ||
      oldDelegate.filterQuality != filterQuality;
}
