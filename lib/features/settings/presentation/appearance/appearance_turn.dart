import 'dart:math' as math;

import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';

import 'appearance_model.dart';

/// One sky, the word written on it, and the circle that stands for it.
@immutable
class AppearanceFace {
  const AppearanceFace(this.sky, this.word, this.slot);

  AppearanceFace.color(AppearanceColor color)
    : this(color.sky, color.label, color.index);

  AppearanceFace.prayer(AppearancePrayer prayer)
    : this(prayer.sky, prayer.label, prayer.index);

  final AppearanceSky sky;
  final String word;
  final int slot;

  @override
  bool operator ==(Object other) =>
      other is AppearanceFace &&
      other.sky == sky &&
      other.word == word &&
      other.slot == slot;

  @override
  int get hashCode => Object.hash(sky, word, slot);
}

/// The sky turning around the centre of the planet, from one face to another.
///
/// [amount] runs from 0 to 1 when the new sky enters from the left, and from 0
/// to -1 when it enters from the right.
@immutable
class AppearanceTurn {
  const AppearanceTurn(this.from, this.to, this.amount);

  const AppearanceTurn.still(AppearanceFace face) : this(face, face, 0);

  final AppearanceFace from, to;
  final double amount;

  static const softness = 11 * math.pi / 180;
  static const _sky = 13 * math.pi / 180;
  static const _word = 25 * math.pi / 180;
  static const _reach = 32 * math.pi / 180;

  double get side => amount < 0 ? -1 : 1;

  /// May pass 1 for a moment while the spring settles.
  double get progress => amount.abs();
  double get _p => progress.clamp(0.0, 1.0);

  /// Pulling past the last colour only leans the sky a little.
  bool get _leaning => from == to;

  AppearanceSky get nearest => _p < .5 ? from.sky : to.sky;

  double get oldSky => _sky * amount;
  double get newSky => _leaning ? oldSky : -side * _sky * (1 - progress);
  double get oldWord => _word * amount;
  double get newWord => -side * _word * (1 - progress);

  /// The angle where the new sky gives way to the old one.
  double get edge {
    if (_leaning || _p <= 0) return -4;
    if (_p >= 1) return 4;
    return _reach * (2 * _p - 1);
  }

  double get oldOpacity => _leaning ? 1 : (1 - _p / .64).clamp(0.0, 1.0);
  double get newOpacity => _leaning ? 0 : (1 - (1 - _p) / .64).clamp(0.0, 1.0);

  /// How much of the new colour the controls wear.
  double get blend => _leaning ? 0 : _p;

  /// The ring around a circle: it leaves one and closes on the other.
  double ring(int slot) {
    if (_leaning) return slot == from.slot ? 1 : 0;
    final leaving = slot == from.slot ? 1 - _p * 1.7 : 0.0;
    final closing = slot == to.slot ? (_p - .42) / .58 : 0.0;
    return math.max(leaving, closing).clamp(0.0, 1.0);
  }

  /// The same picture, told from the side of the face it is closest to.
  AppearanceTurn get settledOnNearest =>
      _p <= .5 ? this : AppearanceTurn(to, from, amount - side);

  @override
  bool operator ==(Object other) =>
      other is AppearanceTurn &&
      other.from == from &&
      other.to == to &&
      other.amount == amount;

  @override
  int get hashCode => Object.hash(from, to, amount);
}

/// Every duration, distance and curve of the page.
abstract final class AppearanceMotion {
  /// Settles with a very small overshoot, in about 0.7 s.
  static final settle = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 78,
    ratio: .84,
  );

  static const open = Duration(milliseconds: 1500);

  /// Used to finish a turn quickly when another colour is already waiting.
  static final hurry = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 420,
  );

  static const daybreak = Duration(milliseconds: 1150);
  static const circles = Duration(milliseconds: 850);
  static const control = Duration(milliseconds: 340);

  static const out = Cubic(.16, .84, .30, 1);

  /// A finger crossing this share of the page changes the colour once.
  static const dragShare = .62;
  static const dragCommit = .30;
  static const flick = 320.0;
}
