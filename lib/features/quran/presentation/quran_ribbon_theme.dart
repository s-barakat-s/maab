import 'package:flutter/material.dart';

@immutable
final class QuranRibbonColorChoice {
  const QuranRibbonColorChoice(this.id, this.label, this.color);

  final String id;
  final String label;
  final Color color;
}

const quranRibbonColors = <QuranRibbonColorChoice>[
  QuranRibbonColorChoice('maabGreen', 'أخضر مَآب', Color(0xFF236B58)),
  QuranRibbonColorChoice('oceanBlue', 'أزرق', Color(0xFF356FA3)),
  QuranRibbonColorChoice('warmGold', 'ذهبي', Color(0xFFB48732)),
  QuranRibbonColorChoice('plum', 'بنفسجي', Color(0xFF75508A)),
  QuranRibbonColorChoice('terracotta', 'طوبي', Color(0xFFA45145)),
];

Color quranRibbonColor(String colorId) => quranRibbonColors
    .where((choice) => choice.id == colorId)
    .map((choice) => choice.color)
    .firstOrNull ??
    quranRibbonColors.first.color;

