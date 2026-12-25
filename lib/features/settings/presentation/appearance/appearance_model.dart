import 'package:flutter/foundation.dart';

/// The six skies. Every colour and every prayer wears one of them.
enum AppearanceSky { emerald, night, dawn, noon, gold, sunset }

/// The colours the user can pick, in the order they are shown.
enum AppearanceColor {
  emerald('الزمرد', AppearanceSky.emerald),
  night('الليل', AppearanceSky.night),
  dawn('الفجر', AppearanceSky.dawn),
  gold('الذهب', AppearanceSky.gold),
  sunset('الغروب', AppearanceSky.sunset);

  const AppearanceColor(this.label, this.sky);

  final String label;
  final AppearanceSky sky;
}

/// The prayers, for when the colour follows them.
enum AppearancePrayer {
  fajr('الفجر', AppearanceSky.dawn),
  dhuhr('الظهر', AppearanceSky.noon),
  asr('العصر', AppearanceSky.gold),
  maghrib('المغرب', AppearanceSky.sunset),
  isha('العشاء', AppearanceSky.night);

  const AppearancePrayer(this.label, this.sky);

  final String label;
  final AppearanceSky sky;
}

enum AppearanceMode {
  light('فاتح'),
  dark('داكن'),
  device('حسب الجهاز');

  const AppearanceMode(this.label);

  final String label;
}

/// What the user has chosen.
@immutable
class AppearanceChoice {
  const AppearanceChoice({
    this.color = AppearanceColor.emerald,
    this.mode = AppearanceMode.light,
    this.followsPrayer = false,
  });

  final AppearanceColor color;
  final AppearanceMode mode;
  final bool followsPrayer;

  AppearanceChoice copyWith({
    AppearanceColor? color,
    AppearanceMode? mode,
    bool? followsPrayer,
  }) => AppearanceChoice(
    color: color ?? this.color,
    mode: mode ?? this.mode,
    followsPrayer: followsPrayer ?? this.followsPrayer,
  );

  @override
  bool operator ==(Object other) =>
      other is AppearanceChoice &&
      other.color == color &&
      other.mode == mode &&
      other.followsPrayer == followsPrayer;

  @override
  int get hashCode => Object.hash(color, mode, followsPrayer);
}

/// Which parts of the page the app can already honour. A control whose choice
/// cannot be saved yet is left out instead of being shown without effect.
@immutable
class AppearanceOptions {
  const AppearanceOptions({
    required this.colors,
    required this.deviceMode,
    required this.followsPrayer,
  });

  /// The approved design, complete.
  static const full = AppearanceOptions(
    colors: true,
    deviceMode: true,
    followsPrayer: true,
  );

  /// V1: colour themes are disabled, and the preferences store light or dark.
  static const v1 = AppearanceOptions(
    colors: false,
    deviceMode: false,
    followsPrayer: false,
  );

  final bool colors;
  final bool deviceMode;
  final bool followsPrayer;
}
