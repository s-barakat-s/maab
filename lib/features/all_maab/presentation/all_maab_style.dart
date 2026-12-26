import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';

/// Colours and type of the page. The light theme has its own art direction
/// (ivory sky, colour at the horizon); it is not the dark one inverted.
class AllMaabStyle {
  const AllMaabStyle._({
    required this.page,
    required this.text,
    required this.muted,
    required this.accent,
    required this.fill,
    required this.card,
    required this.cardLine,
    required this.cardShadow,
    required this.skyText,
    required this.skyLine,
    required this.skyShadow,
    required this.action,
    required this.onAction,
    required this.actionShadow,
    required this.sheet,
  });

  static AllMaabStyle of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;

  /// Top and bottom of the page.
  final List<Color> page;
  final Color text, muted, accent;

  /// Round buttons and the search field.
  final Color fill;
  final Color card, cardLine;
  final List<BoxShadow> cardShadow;

  /// Words on the sky of the reading card, and that card's edge.
  final Color skyText, skyLine;
  final List<BoxShadow> skyShadow;

  final List<Color> action;
  final Color onAction;
  final List<BoxShadow> actionShadow;
  final Color sheet;

  static const dark = AllMaabStyle._(
    page: [Color(0xFF0B2B22), Color(0xFF04100E)],
    text: Color(0xFFEEF0DF),
    muted: Color(0x99EEF0DF),
    accent: Color(0xFF7BE8BC),
    fill: Color(0x13EEF0DF),
    card: Color(0x0DEEF0DF),
    cardLine: Color(0x0AEEF0DF),
    cardShadow: [],
    skyText: Color(0xFFF3F6EA),
    skyLine: Color(0x0FEEF0DF),
    skyShadow: [
      BoxShadow(
        color: Color(0xCC000000),
        blurRadius: 40,
        spreadRadius: -22,
        offset: Offset(0, 26),
      ),
    ],
    action: [Color(0xFFF6F8EE), Color(0xFFDDE3CE)],
    onAction: Color(0xFF07201A),
    actionShadow: [],
    sheet: Color(0xFF0A1D19),
  );

  static const light = AllMaabStyle._(
    page: [Color(0xFFF1F6EF), Color(0xFFFAF9F3)],
    text: Color(0xFF0C2A21),
    muted: Color(0xA80C2A21),
    accent: Color(0xFF0F7A59),
    fill: Color(0xCCFFFFFF),
    card: Color(0xFFFFFFFF),
    cardLine: Color(0x12144634),
    cardShadow: [
      BoxShadow(
        color: Color(0x40124230),
        blurRadius: 34,
        spreadRadius: -18,
        offset: Offset(0, 18),
      ),
    ],
    skyText: Color(0xFF06382A),
    skyLine: Color(0x140B7A57),
    skyShadow: [
      BoxShadow(
        color: Color(0x66064A38),
        blurRadius: 40,
        spreadRadius: -22,
        offset: Offset(0, 24),
      ),
    ],
    action: [Color(0xFF1F6A53), Color(0xFF134A39)],
    onAction: Color(0xFFF7F5EC),
    actionShadow: [
      BoxShadow(
        color: Color(0x73134A39),
        blurRadius: 20,
        spreadRadius: -8,
        offset: Offset(0, 10),
      ),
    ],
    sheet: Color(0xFFFFFFFF),
  );

  static TextStyle serif(double size, Color color) => TextStyle(
    fontFamily: AppFonts.expressive,
    fontSize: size,
    fontWeight: FontWeight.w700,
    height: 1.35,
    color: color,
  );

  /// Outfit has the digits only; Arabic falls through to Thmanyah.
  static TextStyle sans(double size, Color color) => TextStyle(
    fontFamily: 'Outfit',
    fontFamilyFallback: const [AppFonts.primary],
    fontSize: size,
    fontWeight: FontWeight.w500,
    height: 1.4,
    color: color,
  );
}
