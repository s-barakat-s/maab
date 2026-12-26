import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'appearance_model.dart';

/// The night version of a sky: a thin line of light over a dark planet.
class NightSky {
  const NightSky({
    required this.hot,
    required this.mid,
    required this.far,
    required this.farAmount,
    required this.top,
    required this.low,
    required this.width,
    required this.stars,
    this.starSide = 0,
    this.rays = 0,
  });

  final Color hot, mid, far, top, low;
  final double farAmount, width, stars, starSide, rays;
}

/// Every colour of one sky, in both modes.
class SkyPalette {
  const SkyPalette({
    required this.night,
    required this.near,
    required this.above,
    required this.ink,
    required this.jewel,
  });

  final NightSky night;

  /// Light mode: the colour on the horizon, and just above it.
  final Color near, above;

  /// Light mode: the writing on this sky.
  final Color ink;

  /// Deep, full and pale. Used by the circles and the buttons.
  final (Color, Color, Color) jewel;

  static SkyPalette of(AppearanceSky sky) => _all[sky]!;

  static const _all = {
    AppearanceSky.emerald: SkyPalette(
      night: NightSky(
        hot: Color(0xFFF1FFF6),
        mid: Color(0xFF4CC393),
        far: Color(0xFF0F6B4D),
        farAmount: .13,
        top: Color(0xFF04140F),
        low: Color(0xFF07281F),
        width: .70,
        stars: .42,
      ),
      near: Color(0xFF19A878),
      above: Color(0xFF159D70),
      ink: Color(0xFF07402F),
      jewel: (Color(0xFF064A38), Color(0xFF0F7A59), Color(0xFFBDF3D8)),
    ),
    AppearanceSky.night: SkyPalette(
      night: NightSky(
        hot: Color(0xFFEEF4FF),
        mid: Color(0xFF7FA6F5),
        far: Color(0xFF33539E),
        farAmount: .30,
        top: Color(0xFF040A1C),
        low: Color(0xFF0F2150),
        width: .46,
        stars: 1,
      ),
      near: Color(0xFF5F8CE6),
      above: Color(0xFF507AD4),
      ink: Color(0xFF0F1D54),
      jewel: (Color(0xFF0A1748), Color(0xFF1D3A92), Color(0xFFD5E5FF)),
    ),
    AppearanceSky.dawn: SkyPalette(
      night: NightSky(
        hot: Color(0xFFFFF1E6),
        mid: Color(0xFF8E9BF0),
        far: Color(0xFFC58AB8),
        farAmount: .30,
        top: Color(0xFF0A0C28),
        low: Color(0xFF2A2458),
        width: .60,
        stars: 1,
      ),
      near: Color(0xFFE88FB6),
      above: Color(0xFFDC8ABC),
      ink: Color(0xFF241F66),
      jewel: (Color(0xFF2A3A93), Color(0xFF6A67C6), Color(0xFFFFD9CC)),
    ),
    AppearanceSky.noon: SkyPalette(
      night: NightSky(
        hot: Color(0xFFF6FFFF),
        mid: Color(0xFF58C4CE),
        far: Color(0xFF1C7683),
        farAmount: .34,
        top: Color(0xFF03161B),
        low: Color(0xFF0C3B45),
        width: .70,
        stars: .30,
      ),
      near: Color(0xFF3CC3D6),
      above: Color(0xFF30B4CF),
      ink: Color(0xFF08384F),
      jewel: (Color(0xFF0A5F9C), Color(0xFF1E97C4), Color(0xFFEAFFFB)),
    ),
    AppearanceSky.gold: SkyPalette(
      night: NightSky(
        hot: Color(0xFFFFF3D6),
        mid: Color(0xFFFFB04A),
        far: Color(0xFFD8761E),
        farAmount: .32,
        top: Color(0xFF120E06),
        low: Color(0xFF3A2508),
        width: .62,
        stars: .55,
        starSide: -1,
        rays: 1,
      ),
      near: Color(0xFFFFB936),
      above: Color(0xFFF9AF2F),
      ink: Color(0xFF4A2503),
      jewel: (Color(0xFFB4560E), Color(0xFFD27A1A), Color(0xFFFFEDBE)),
    ),
    AppearanceSky.sunset: SkyPalette(
      night: NightSky(
        hot: Color(0xFFFFF1E2),
        mid: Color(0xFFFF8A4C),
        far: Color(0xFF9C3448),
        farAmount: .42,
        top: Color(0xFF0B0A20),
        low: Color(0xFF4A1C34),
        width: .66,
        stars: .50,
        starSide: 1,
      ),
      near: Color(0xFFFF7F55),
      above: Color(0xFFF77459),
      ink: Color(0xFF4F1130),
      jewel: (Color(0xFF4E2566), Color(0xFFA83C6B), Color(0xFFFFDDB4)),
    ),
  };
}

/// The calm colours of the page itself, the same under every sky.
class AppearanceTone {
  const AppearanceTone._({
    required this.dark,
    required this.ground,
    required this.text,
    required this.soft,
    required this.faint,
    required this.fill,
    required this.round,
  });

  static const night = AppearanceTone._(
    dark: true,
    ground: Color(0xFF04100E),
    text: Color(0xFFEEF0DF),
    soft: Color(0xBDEEF0DF),
    faint: Color(0x99EEF0DF),
    fill: Color(0x13EEF0DF),
    round: Color(0x1AFFFFFF),
  );

  static const day = AppearanceTone._(
    dark: false,
    ground: Color(0xFFFBFAF5),
    text: Color(0xFF0C2A21),
    soft: Color(0xCC0C2A21),
    faint: Color(0xAD0C2A21),
    fill: Color(0x16185842),
    round: Color(0xA6FFFFFF),
  );

  final bool dark;
  final Color ground, text, soft, faint, fill;

  /// The round button in the header.
  final Color round;

  /// The writing on a sky.
  Color ink(AppearanceSky sky) =>
      dark ? const Color(0xFFF4F6EA) : SkyPalette.of(sky).ink;

  /// The selected segment, top and bottom.
  (Color, Color) pill(AppearanceSky sky) {
    if (dark) return const (Color(0xFFF6F8EE), Color(0xFFDDE3CE));
    final (deep, full, _) = SkyPalette.of(sky).jewel;
    return (full, deep);
  }

  Color get onPill => dark ? const Color(0xFF07201A) : const Color(0xFFFFFFFF);

  /// The switch when it is on.
  Color track(AppearanceSky sky) {
    final (_, full, pale) = SkyPalette.of(sky).jewel;
    return dark ? Color.lerp(full, pale, .22)! : full;
  }
}

/// sRGB to linear, the space the night sky is lit in.
double toLinear(double v) => math.pow(v, 2.2).toDouble();
