import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:tasbeh/features/radio/domain/radio_category.dart';

/// R10-A editorial category artwork.
///
/// Every category gets its own procedural "cover": a deep editorial
/// gradient in the Maab family (forest green, sage, walnut, muted brass
/// and restrained companion tones) with a geometric motif drawn in code.
/// No image assets; the artwork is resolution-independent and identical
/// in light and dark, like a printed book cover.
@immutable
class RadioCategoryArt {
  const RadioCategoryArt({
    required this.top,
    required this.bottom,
    required this.motif,
    required this.ink,
  });

  final Color top;
  final Color bottom;
  final RadioCategoryMotif motif;

  /// Line-work colour used by the motif painter.
  final Color ink;

  static const _ivory = Color(0xFFF1EBD8);
  static const _brass = Color(0xFFD8C6A0);

  static RadioCategoryArt of(RadioCategory category) => switch (category) {
    RadioCategory.reciters => const RadioCategoryArt(
      top: Color(0xFF2E5C43),
      bottom: Color(0xFF173325),
      motif: RadioCategoryMotif.arches,
      ink: _brass,
    ),
    RadioCategory.quranTranslations => const RadioCategoryArt(
      top: Color(0xFF2F5A5E),
      bottom: Color(0xFF1B3538),
      motif: RadioCategoryMotif.meridians,
      ink: _ivory,
    ),
    RadioCategory.qiraat => const RadioCategoryArt(
      top: Color(0xFF6B4A2E),
      bottom: Color(0xFF3E2A1A),
      motif: RadioCategoryMotif.rings,
      ink: _brass,
    ),
    RadioCategory.featuredRecitations => const RadioCategoryArt(
      top: Color(0xFF6E6A35),
      bottom: Color(0xFF3F3D1E),
      motif: RadioCategoryMotif.waves,
      ink: _ivory,
    ),
    RadioCategory.tafsirQuranSciences => const RadioCategoryArt(
      top: Color(0xFF2A4A4A),
      bottom: Color(0xFF162B2B),
      motif: RadioCategoryMotif.manuscript,
      ink: _brass,
    ),
    RadioCategory.seerahStories => const RadioCategoryArt(
      top: Color(0xFF8A5A3C),
      bottom: Color(0xFF54341F),
      motif: RadioCategoryMotif.dunes,
      ink: _ivory,
    ),
    RadioCategory.sunnahHadith => const RadioCategoryArt(
      top: Color(0xFF6B3A40),
      bottom: Color(0xFF3E2126),
      motif: RadioCategoryMotif.stars,
      ink: _brass,
    ),
    RadioCategory.duaAdhkar => const RadioCategoryArt(
      top: Color(0xFF66784A),
      bottom: Color(0xFF3C4A2A),
      motif: RadioCategoryMotif.dawn,
      ink: _ivory,
    ),
    RadioCategory.seasonal => const RadioCategoryArt(
      top: Color(0xFF2C3E50),
      bottom: Color(0xFF18222E),
      motif: RadioCategoryMotif.crescent,
      ink: _brass,
    ),
    RadioCategory.ruqyah => const RadioCategoryArt(
      top: Color(0xFF4A6A58),
      bottom: Color(0xFF2A4034),
      motif: RadioCategoryMotif.hexagons,
      ink: _ivory,
    ),
    RadioCategory.fatwas => const RadioCategoryArt(
      top: Color(0xFF4E5A4E),
      bottom: Color(0xFF2C352C),
      motif: RadioCategoryMotif.columns,
      ink: _brass,
    ),
    RadioCategory.officialBroadcasters => const RadioCategoryArt(
      top: Color(0xFF24503C),
      bottom: Color(0xFF122A1F),
      motif: RadioCategoryMotif.broadcast,
      ink: _brass,
    ),
    RadioCategory.countryStations => const RadioCategoryArt(
      top: Color(0xFF1E4A38),
      bottom: Color(0xFF0F2A1F),
      motif: RadioCategoryMotif.broadcast,
      ink: _brass,
    ),
    RadioCategory.unclassified => const RadioCategoryArt(
      top: Color(0xFF4A5548),
      bottom: Color(0xFF2A332A),
      motif: RadioCategoryMotif.stars,
      ink: _ivory,
    ),
  };
}

enum RadioCategoryMotif {
  arches,
  meridians,
  rings,
  waves,
  manuscript,
  dunes,
  stars,
  dawn,
  crescent,
  hexagons,
  columns,
  broadcast,
}

/// Full-bleed procedural cover art for a category. The child (title,
/// count) is laid out by the caller on top of the artwork.
class RadioCategoryArtwork extends StatelessWidget {
  const RadioCategoryArtwork({
    required this.category,
    this.child,
    super.key,
  });

  final RadioCategory category;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final art = RadioCategoryArt.of(category);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [art.top, art.bottom],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(painter: RadioCategoryMotifPainter(art)),
          ),
          // Soft top light so the cover feels printed, not flat.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.center,
                colors: [Color(0x14FFFFFF), Color(0x00000000)],
              ),
            ),
          ),
          ?child,
        ],
      ),
    );
  }
}

class RadioCategoryMotifPainter extends CustomPainter {
  const RadioCategoryMotifPainter(this.art);

  final RadioCategoryArt art;

  Paint _line(double alpha, [double width = 1.1]) => Paint()
    ..color = art.ink.withValues(alpha: alpha)
    ..style = PaintingStyle.stroke
    ..strokeWidth = width;

  @override
  void paint(Canvas canvas, Size size) {
    switch (art.motif) {
      case RadioCategoryMotif.arches:
        _arches(canvas, size);
      case RadioCategoryMotif.meridians:
        _meridians(canvas, size);
      case RadioCategoryMotif.rings:
        _rings(canvas, size);
      case RadioCategoryMotif.waves:
        _waves(canvas, size);
      case RadioCategoryMotif.manuscript:
        _manuscript(canvas, size);
      case RadioCategoryMotif.dunes:
        _dunes(canvas, size);
      case RadioCategoryMotif.stars:
        _stars(canvas, size);
      case RadioCategoryMotif.dawn:
        _dawn(canvas, size);
      case RadioCategoryMotif.crescent:
        _crescent(canvas, size);
      case RadioCategoryMotif.hexagons:
        _hexagons(canvas, size);
      case RadioCategoryMotif.columns:
        _columns(canvas, size);
      case RadioCategoryMotif.broadcast:
        _broadcast(canvas, size);
    }
  }

  /// Rows of mihrab arches, like a recitation hall colonnade.
  void _arches(Canvas canvas, Size size) {
    const w = 34.0;
    const h = 52.0;
    for (var row = 0; row * h < size.height + h; row++) {
      for (var col = -1; col * w < size.width + w; col++) {
        final x = col * w + (row.isOdd ? w / 2 : 0);
        final y = row * h;
        final path = Path()
          ..moveTo(x, y + h)
          ..lineTo(x, y + h * .42)
          ..quadraticBezierTo(x, y, x + w / 2, y)
          ..quadraticBezierTo(x + w, y, x + w, y + h * .42)
          ..lineTo(x + w, y + h);
        canvas.drawPath(path, _line(.20));
      }
    }
  }

  /// Globe meridians for translations.
  void _meridians(Canvas canvas, Size size) {
    final center = Offset(size.width * .78, size.height * .30);
    final r = size.height * .85;
    canvas.drawCircle(center, r, _line(.26));
    for (final f in [.66, .36]) {
      canvas.drawOval(
        Rect.fromCenter(center: center, width: r * 2 * f, height: r * 2),
        _line(.20),
      );
    }
    for (final f in [-.55, 0.0, .55]) {
      final dy = r * f;
      final half = math.sqrt(math.max(0, r * r - dy * dy));
      canvas.drawLine(
        Offset(center.dx - half, center.dy + dy),
        Offset(center.dx + half, center.dy + dy),
        _line(.18),
      );
    }
  }

  /// Concentric manuscript rings for the ten qira'at.
  void _rings(Canvas canvas, Size size) {
    final center = Offset(size.width * .82, size.height * .18);
    for (var r = 14.0; r < size.width; r += 17) {
      canvas.drawCircle(center, r, _line(r % 34 < 17 ? .24 : .13));
    }
    canvas.drawCircle(center, 4, Paint()..color = art.ink.withValues(alpha: .5));
  }

  /// Sound waves for featured recitations.
  void _waves(Canvas canvas, Size size) {
    for (var i = 0; i < 5; i++) {
      final y = size.height * (.22 + i * .16);
      final path = Path()..moveTo(-10, y);
      for (var x = -10.0; x <= size.width + 10; x += 8) {
        path.lineTo(
          x,
          y + math.sin((x / size.width) * math.pi * 3 + i) * 7,
        );
      }
      canvas.drawPath(path, _line(.16 + i * .035));
    }
  }

  /// Ruled manuscript lines with a margin rule, for tafsir.
  void _manuscript(Canvas canvas, Size size) {
    for (var y = 16.0; y < size.height; y += 15) {
      final indent = (y ~/ 15).isEven ? 0.0 : 26.0;
      canvas.drawLine(
        Offset(14 + indent, y),
        Offset(size.width - 14, y),
        _line(.17),
      );
    }
    canvas.drawLine(
      Offset(size.width - 30, 8),
      Offset(size.width - 30, size.height - 8),
      _line(.30, 1.4),
    );
  }

  /// Desert dune curves for seerah and stories.
  void _dunes(Canvas canvas, Size size) {
    for (var i = 0; i < 4; i++) {
      final base = size.height * (.38 + i * .2);
      final path = Path()
        ..moveTo(-10, base)
        ..quadraticBezierTo(
          size.width * .35,
          base - size.height * .34,
          size.width * .72,
          base - size.height * .05,
        )
        ..quadraticBezierTo(
          size.width * .92,
          base + size.height * .1,
          size.width + 10,
          base - size.height * .04,
        );
      canvas.drawPath(path, _line(.22));
    }
    canvas.drawCircle(
      Offset(size.width * .2, size.height * .24),
      13,
      _line(.4, 1.3),
    );
  }

  /// Eight-point star lattice for sunnah and hadith.
  void _stars(Canvas canvas, Size size) {
    const step = 46.0;
    for (var row = 0; row * step < size.height + step; row++) {
      for (var col = -1; col * step < size.width + step; col++) {
        final c = Offset(
          col * step + (row.isOdd ? step / 2 : 0),
          row * step,
        );
        _star(canvas, c, 13, _line(.20));
        _star(canvas, c, 6.5, _line(.26));
      }
    }
  }

  void _star(Canvas canvas, Offset c, double r, Paint paint) {
    for (final rot in [0.0, math.pi / 4]) {
      final path = Path();
      for (var i = 0; i < 4; i++) {
        final a = rot + i * math.pi / 2;
        final p = c + Offset(math.cos(a) * r, math.sin(a) * r);
        if (i == 0) {
          path.moveTo(p.dx, p.dy);
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }
      path.close();
      canvas.drawPath(path, paint);
    }
  }

  /// Dawn semicircle with rays for dua and adhkar.
  void _dawn(Canvas canvas, Size size) {
    final center = Offset(size.width * .5, size.height * 1.02);
    for (var r = size.height * .34; r < size.width; r += 20) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: r),
        math.pi,
        math.pi,
        false,
        _line(.20),
      );
    }
    for (var i = 0; i <= 8; i++) {
      final a = math.pi + i * math.pi / 8;
      canvas.drawLine(
        center + Offset(math.cos(a), math.sin(a)) * size.height * .4,
        center + Offset(math.cos(a), math.sin(a)) * size.height * .52,
        _line(.34, 1.4),
      );
    }
  }

  /// Crescent and small stars for seasons of goodness.
  void _crescent(Canvas canvas, Size size) {
    final center = Offset(size.width * .76, size.height * .34);
    final r = size.height * .30;
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addOval(Rect.fromCircle(center: center, radius: r))
      ..addOval(
        Rect.fromCircle(
          center: center + Offset(r * .42, -r * .18),
          radius: r * .86,
        ),
      );
    canvas.drawPath(
      path,
      Paint()
        ..color = art.ink.withValues(alpha: .34)
        ..style = PaintingStyle.fill,
    );
    for (final o in const [
      Offset(.16, .22),
      Offset(.34, .52),
      Offset(.58, .16),
      Offset(.9, .72),
      Offset(.12, .78),
    ]) {
      _star(
        canvas,
        Offset(size.width * o.dx, size.height * o.dy),
        6,
        _line(.4),
      );
    }
  }

  /// Hexagon lattice for ruqyah.
  void _hexagons(Canvas canvas, Size size) {
    const r = 17.0;
    final w = r * 1.74;
    for (var row = 0; row * r * 1.5 < size.height + r; row++) {
      for (var col = -1; col * w < size.width + w; col++) {
        final c = Offset(
          col * w + (row.isOdd ? w / 2 : 0),
          row * r * 1.5,
        );
        final path = Path();
        for (var i = 0; i < 6; i++) {
          final a = i * math.pi / 3 + math.pi / 6;
          final p = c + Offset(math.cos(a) * r, math.sin(a) * r);
          if (i == 0) {
            path.moveTo(p.dx, p.dy);
          } else {
            path.lineTo(p.dx, p.dy);
          }
        }
        path.close();
        canvas.drawPath(path, _line(.18));
      }
    }
  }

  /// Quiet columns for fatwas.
  void _columns(Canvas canvas, Size size) {
    for (var x = 18.0; x < size.width; x += 30) {
      canvas.drawLine(Offset(x, 10), Offset(x, size.height - 10), _line(.20));
      canvas.drawLine(
        Offset(x - 6, 10),
        Offset(x + 6, 10),
        _line(.32, 1.4),
      );
      canvas.drawLine(
        Offset(x - 6, size.height - 10),
        Offset(x + 6, size.height - 10),
        _line(.32, 1.4),
      );
    }
  }

  /// Broadcast arcs from a tower point for official broadcasters.
  void _broadcast(Canvas canvas, Size size) {
    final origin = Offset(size.width * .24, size.height * .82);
    for (var r = 22.0; r < size.width * 1.1; r += 24) {
      canvas.drawArc(
        Rect.fromCircle(center: origin, radius: r),
        -math.pi * .52,
        math.pi * .62,
        false,
        _line(.24),
      );
    }
    canvas.drawCircle(
      origin,
      4.5,
      Paint()..color = art.ink.withValues(alpha: .55),
    );
  }

  @override
  bool shouldRepaint(covariant RadioCategoryMotifPainter oldDelegate) =>
      oldDelegate.art != art;
}
