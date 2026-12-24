import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import '../../domain/bead_style.dart';

/// Decoded images used by the painter. Load once and keep.
class MisbahaAssets {
  MisbahaAssets._(this.beads, this.imams, this.imamShadow, this.softLight);

  final Map<BeadStyle, ui.Image> beads;
  final Map<BeadStyle, ui.Image> imams;

  /// Blurred white silhouette of the imam, tinted by the painter.
  final ui.Image imamShadow;

  /// Soft white radial spot, tinted by the painter (shadows, glow, sweep).
  final ui.Image softLight;

  static MisbahaAssets? _loaded;
  static MisbahaAssets? get loaded => _loaded;
  static Future<MisbahaAssets>? _cache;

  static Future<MisbahaAssets> load() => _cache ??= _load();

  static Future<MisbahaAssets> _load() async {
    Future<ui.Image> image(String key) async {
      final data = await rootBundle.load(key);
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      return (await codec.getNextFrame()).image;
    }

    final beads = <BeadStyle, ui.Image>{};
    final imams = <BeadStyle, ui.Image>{};
    for (final style in BeadStyle.values) {
      beads[style] = await image(style.beadAsset);
      imams[style] = await image(style.imamAsset);
    }
    return _loaded = MisbahaAssets._(
      beads,
      imams,
      await image('assets/tasbeeh/imam_shadow.png'),
      await image('assets/tasbeeh/soft_light.png'),
    );
  }
}
