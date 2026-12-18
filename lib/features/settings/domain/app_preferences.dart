import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/rafiqi_palette.dart';
import 'package:tasbeh/features/adhkar/domain/entities/wird_reader_mode.dart';

@immutable
class AppPreferences {
  const AppPreferences({
    this.themeMode = ThemeMode.light,
    this.palette = RafiqiPalette.rafiqi,
    this.adhkarVibrationEnabled = true,
    this.adhkarSoundEnabled = true,
    this.readerMode = WirdReaderMode.focus,
    this.quranAutoFollowEnabled = true,
    this.quranLiveTranslationVisible = false,
    this.quranWordMeaningsEnabled = false,
  });

  final ThemeMode themeMode;
  final RafiqiPalette palette;
  final bool adhkarVibrationEnabled;
  final bool adhkarSoundEnabled;
  final WirdReaderMode readerMode;
  final bool quranAutoFollowEnabled;
  final bool quranLiveTranslationVisible;
  final bool quranWordMeaningsEnabled;

  bool get isDarkMode => themeMode == ThemeMode.dark;

  AppPreferences copyWith({
    ThemeMode? themeMode,
    RafiqiPalette? palette,
    bool? adhkarVibrationEnabled,
    bool? adhkarSoundEnabled,
    WirdReaderMode? readerMode,
    bool? quranAutoFollowEnabled,
    bool? quranLiveTranslationVisible,
    bool? quranWordMeaningsEnabled,
  }) => AppPreferences(
    themeMode: themeMode ?? this.themeMode,
    palette: palette ?? this.palette,
    adhkarVibrationEnabled:
        adhkarVibrationEnabled ?? this.adhkarVibrationEnabled,
    adhkarSoundEnabled: adhkarSoundEnabled ?? this.adhkarSoundEnabled,
    readerMode: readerMode ?? this.readerMode,
    quranAutoFollowEnabled:
        quranAutoFollowEnabled ?? this.quranAutoFollowEnabled,
    quranLiveTranslationVisible:
        quranLiveTranslationVisible ?? this.quranLiveTranslationVisible,
    quranWordMeaningsEnabled:
        quranWordMeaningsEnabled ?? this.quranWordMeaningsEnabled,
  );
}
