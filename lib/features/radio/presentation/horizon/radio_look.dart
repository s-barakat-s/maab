import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/domain/radio_category.dart';

/// Colours and type of the horizon radio pages, one set per brightness.
///
/// Dark is a night sky; light is «اللؤلؤة»: ivory paper with the colour
/// gathered at the horizon.
@immutable
class RadioLook {
  const RadioLook._({
    required this.dark,
    required this.ground,
    required this.text,
    required this.soft,
    required this.faint,
    required this.line,
    required this.fill,
    required this.skyFill,
    required this.card,
    required this.cardLine,
    required this.sheet,
    required this.accent,
    required this.primary,
    required this.primaryShadow,
    required this.onPrimary,
    required this.nightPrimary,
    required this.nightShadow,
    required this.onNight,
    required this.skyText,
    required this.nightText,
    required this.nightRing,
    required this.cardShadow,
  });

  factory RadioLook.of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? _dark : _light;

  final bool dark;
  final Color ground, text, soft, faint, line, fill;

  /// Round buttons that sit on the sky.
  final Color skyFill;
  final Color card, cardLine, sheet, accent;
  final List<Color> primary;
  final List<BoxShadow> primaryShadow;
  final Color onPrimary;

  /// The sleep timer's own button.
  final List<Color> nightPrimary;
  final List<BoxShadow> nightShadow;
  final Color onNight;

  /// Titles written on the green and on the blue sky.
  final Color skyText, nightText;
  final Color nightRing;
  final List<BoxShadow> cardShadow;

  static const heart = Color(0xFFE5383B);
  static const waiting = Color(0xFFE9A23B);

  static const _dark = RadioLook._(
    dark: true,
    ground: Color(0xFF04100E),
    text: Color(0xFFEEF0DF),
    soft: Color(0xBDEEF0DF),
    faint: Color(0x94EEF0DF),
    line: Color(0x1AEEF0DF),
    fill: Color(0x13EEF0DF),
    skyFill: Color(0x13EEF0DF),
    card: Color(0x0DEEF0DF),
    cardLine: Color(0x14EEF0DF),
    sheet: Color(0xFF0A1D19),
    accent: Color(0xFF5BD6A3),
    primary: [Color(0xFFF6F8EE), Color(0xFFDDE3CE)],
    primaryShadow: [],
    onPrimary: Color(0xFF07201A),
    nightPrimary: [Color(0xFFF6F8EE), Color(0xFFDDE3CE)],
    nightShadow: [],
    onNight: Color(0xFF07201A),
    skyText: Color(0xFFEEF0DF),
    nightText: Color(0xFFEEF0DF),
    nightRing: Color(0xFF8FB2FA),
    cardShadow: [
      BoxShadow(
        color: Color(0x66000000),
        blurRadius: 30,
        offset: Offset(0, 14),
        spreadRadius: -14,
      ),
    ],
  );

  static const _light = RadioLook._(
    dark: false,
    ground: Color(0xFFFBFAF5),
    text: Color(0xFF0C2A21),
    soft: Color(0xCC0C2A21),
    faint: Color(0xA60C2A21),
    line: Color(0x21143C2D),
    fill: Color(0x16185842),
    skyFill: Color(0xB3FFFFFF),
    card: Color(0xFFFFFFFF),
    cardLine: Color(0x12144634),
    sheet: Color(0xFFFFFFFF),
    accent: Color(0xFF14785A),
    primary: [Color(0xFF1F6A53), Color(0xFF134A39)],
    primaryShadow: [
      BoxShadow(
        color: Color(0x8C134A39),
        blurRadius: 24,
        offset: Offset(0, 14),
        spreadRadius: -10,
      ),
    ],
    onPrimary: Color(0xFFF7F5EC),
    nightPrimary: [Color(0xFF1D3A92), Color(0xFF0A1748)],
    nightShadow: [
      BoxShadow(
        color: Color(0x990A1748),
        blurRadius: 24,
        offset: Offset(0, 14),
        spreadRadius: -10,
      ),
    ],
    onNight: Color(0xFFFFFFFF),
    skyText: Color(0xFF07402F),
    nightText: Color(0xFF0F1D54),
    nightRing: Color(0xFF5480DA),
    cardShadow: [
      BoxShadow(
        color: Color(0x4D124230),
        blurRadius: 34,
        offset: Offset(0, 18),
        spreadRadius: -18,
      ),
    ],
  );

  /// Names and titles.
  TextStyle serif(double size, {Color? color, double height = 1.4}) =>
      TextStyle(
        fontFamily: AppFonts.thmanyahSerifDisplay,
        fontWeight: FontWeight.w700,
        fontSize: size,
        height: height,
        color: color ?? text,
      );

  TextStyle sans(
    double size, {
    Color? color,
    FontWeight weight = FontWeight.w500,
    double height = 1.4,
  }) => TextStyle(
    fontFamily: AppFonts.thmanyahSans,
    fontWeight: weight,
    fontSize: size,
    height: height,
    color: color ?? text,
  );

  static TextStyle digits(TextStyle base) => base.copyWith(
    fontFamily: 'Outfit',
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

/// The colour of a section. It never changes with the station or the reciter:
/// each colour always means the same section.
@immutable
class RadioTint {
  const RadioTint(this.deep, this.mid, this.light, this.pale);

  final Color deep, mid, light, pale;

  static const emerald = RadioTint(
    Color(0xFF064A38),
    Color(0xFF0F7A59),
    Color(0xFF38B98A),
    Color(0xFFBDF3D8),
  );
  static const amber = RadioTint(
    Color(0xFFB4560E),
    Color(0xFFD27A1A),
    Color(0xFFF9B544),
    Color(0xFFFFEDBE),
  );
  static const rose = RadioTint(
    Color(0xFF4E2566),
    Color(0xFFA83C6B),
    Color(0xFFF4775A),
    Color(0xFFFFDDB4),
  );
  static const night = RadioTint(
    Color(0xFF0A1748),
    Color(0xFF1D3A92),
    Color(0xFF5480DA),
    Color(0xFFD5E5FF),
  );
  static const sky = RadioTint(
    Color(0xFF0A5F9C),
    Color(0xFF1E97C4),
    Color(0xFF74D3E0),
    Color(0xFFEAFFFB),
  );
  static const dawn = RadioTint(
    Color(0xFF2A3A93),
    Color(0xFF6A67C6),
    Color(0xFFD98FBE),
    Color(0xFFFFD9CC),
  );

  static RadioTint of(RadioCategory category) => switch (category) {
    RadioCategory.reciters ||
    RadioCategory.duaAdhkar ||
    RadioCategory.officialBroadcasters ||
    RadioCategory.countryStations ||
    RadioCategory.unclassified => emerald,
    RadioCategory.qiraat ||
    RadioCategory.sunnahHadith ||
    RadioCategory.seasonal => amber,
    RadioCategory.seerahStories => rose,
    RadioCategory.tafsirQuranSciences || RadioCategory.fatwas => night,
    RadioCategory.quranTranslations || RadioCategory.ruqyah => sky,
    RadioCategory.featuredRecitations => dawn,
  };
}
