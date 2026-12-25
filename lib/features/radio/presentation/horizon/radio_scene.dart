import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_metrics.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_sky.dart';

/// The pages that share one sky and one play button.
enum RadioPlace { home, stations, explore, library, journey, driving, timer }

/// A named list of stations to open as a page.
@immutable
class RadioShelf {
  const RadioShelf({
    required this.title,
    required this.stations,
    this.byReciter = false,
    this.searching = false,
    this.hint = 'ابحث باسم الإذاعة',
  });

  final String title;

  /// Read again whenever the catalogue changes.
  final List<RadioStation> Function() stations;

  /// One row per reciter, with the alphabet at the side.
  final bool byReciter;

  /// Opens with the keyboard ready.
  final bool searching;
  final String hint;
}

/// Everything that is drawn once and shared by all the pages, at one moment.
/// Moving between two pages is moving between two scenes.
@immutable
class RadioScene {
  const RadioScene({
    required this.sky,
    required this.playCentre,
    required this.playSize,
    this.playOpacity = 1,
    this.mini = 0,
    this.wave = 0,
    this.wash = 0,
    this.halo = 0,
    this.cover = 0,
    this.fade = 0,
  });

  final RadioSky sky;
  final Offset playCentre;
  final double playSize, playOpacity;

  /// The mini player's card.
  final double mini;
  final double wave;

  /// A breath of green at the top of the pages without a horizon.
  final double wash;

  /// The round light behind the driving mode.
  final double halo;

  /// The plain ground over a sky that scrolled up behind a fixed header.
  final double cover;

  /// The page dissolving at the bottom edge.
  final double fade;

  static RadioScene of(
    RadioPlace place,
    RadioMetrics m, {
    double scroll = 0,
    bool settled = false,
  }) {
    final gone = RadioSky(apex: -130 * m.skyUnit, veil: 1);
    switch (place) {
      case RadioPlace.home:
        final dock = _dock(scroll, m.homePlayY);
        return RadioScene(
          sky: RadioSky(apex: m.homeApex - scroll),
          playCentre: Offset.lerp(
            Offset(m.width / 2, m.homePlayY - scroll),
            m.miniPlay,
            dock,
          )!,
          playSize: lerpDouble(RadioMetrics.controlsHeight, 46, dock)!,
          mini: dock,
          wave: 1,
          fade: 1,
        );
      case RadioPlace.library:
        final dock = _dock(scroll, m.libraryApex);
        return RadioScene(
          sky: RadioSky(apex: m.libraryApex - scroll, stars: .4),
          playCentre: Offset.lerp(
            Offset(m.width / 2, m.libraryApex - scroll),
            m.miniPlay,
            dock,
          )!,
          playSize: lerpDouble(RadioMetrics.libraryPlay, 46, dock)!,
          mini: dock,
          cover: ((scroll - m.libraryApex * .22) / (m.libraryApex * .38)).clamp(
            0.0,
            1.0,
          ),
          fade: 1,
        );
      case RadioPlace.stations || RadioPlace.explore:
        return RadioScene(
          sky: gone,
          playCentre: m.miniPlay,
          playSize: 46,
          mini: 1,
          wash: place == RadioPlace.explore ? 1 : 0,
          fade: 1,
        );
      case RadioPlace.journey:
        return RadioScene(
          sky: RadioSky(
            apex: m.journeyApex,
            aurora: .4,
            stars: .3,
            spread: .70,
          ),
          playCentre: Offset(m.width / 2, m.homePlayY),
          playSize: 72,
          playOpacity: 0,
        );
      case RadioPlace.driving:
        return RadioScene(
          sky: gone,
          playCentre: Offset(m.width / 2, m.drivingPlayY),
          playSize: m.drivingPlay,
          halo: 1,
        );
      case RadioPlace.timer:
        return RadioScene(
          sky: RadioSky(apex: m.timerApex, night: 1),
          playCentre: Offset(m.width / 2, m.homePlayY),
          playSize: 72,
          playOpacity: 0,
        );
    }
  }

  /// The play button leaves the page for the mini player while it still has
  /// room to travel, before the header reaches it.
  static double _dock(double scroll, double home) {
    final t = ((scroll - home * .15) / (home * .29)).clamp(0.0, 1.0);
    return t < .5 ? 4 * t * t * t : 1 - _cube(-2 * t + 2) / 2;
  }

  static double _cube(double x) => x * x * x;

  static RadioScene lerp(RadioScene a, RadioScene b, double t) {
    if (t <= 0) return a;
    if (t >= 1) return b;
    double mix(double x, double y) => x + (y - x) * t;
    // What disappears leaves early and what arrives comes late, so two pages
    // are never read on top of each other.
    double swap(double x, double y) =>
        x * (1 - (t * 2.3).clamp(0, 1)) + y * (t * 2 - 1).clamp(0, 1);
    return RadioScene(
      sky: RadioSky.lerp(a.sky, b.sky, t),
      playCentre: Offset.lerp(a.playCentre, b.playCentre, t)!,
      playSize: mix(a.playSize, b.playSize),
      playOpacity: a.playOpacity > 0 && b.playOpacity > 0
          ? mix(a.playOpacity, b.playOpacity)
          : swap(a.playOpacity, b.playOpacity),
      mini: mix(a.mini, b.mini),
      wave: swap(a.wave, b.wave),
      wash: mix(a.wash, b.wash),
      halo: mix(a.halo, b.halo),
      cover: mix(a.cover, b.cover),
      fade: mix(a.fade, b.fade),
    );
  }
}
