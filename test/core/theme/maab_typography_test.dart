import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/core/theme/rafiqi_palette.dart';

void main() {
  for (final brightness in Brightness.values) {
    test('$brightness uses Maab typography for inherited text and AppBar', () {
      final theme = buildRafiqiTheme(
        palette: RafiqiPalette.rafiqi,
        brightness: brightness,
      );

      expect(theme.textTheme.bodyMedium?.fontFamily, AppFonts.primary);
      expect(theme.textTheme.titleLarge?.fontFamily, AppFonts.primary);
      expect(theme.primaryTextTheme.bodyMedium?.fontFamily, AppFonts.primary);
      expect(theme.appBarTheme.titleTextStyle?.fontFamily, AppFonts.primary);
      expect(theme.appBarTheme.titleTextStyle?.fontWeight, FontWeight.w700);
    });
  }

  test('editorial Arabic avoids missing Quranic marks in Adhkar', () {
    expect(AppFonts.editorialFor('سبحان الله وبحمده'), AppFonts.editorial);
    expect(AppFonts.editorialFor('وَٱذْكُرُوا اللَّهَ'), AppFonts.secondary);
    expect(AppFonts.editorialFor('ۢ'), AppFonts.secondary);
    expect(AppFonts.editorialFor('ۥ'), AppFonts.secondary);
    expect(AppFonts.editorialFor('ﷺ'), AppFonts.secondary);
  });
}
