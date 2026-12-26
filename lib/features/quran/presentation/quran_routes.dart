import 'package:flutter/material.dart';
import 'package:tasbeh/features/quran/presentation/quran_reading_style.dart';

const quranReaderRouteName = '/quran/reader';

/// The paper and ink of the Quran pages, for a full screen.
final class QuranPaper extends StatelessWidget {
  const QuranPaper({required this.builder, super.key});

  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: QuranReadingStyle.of(context).page,
    child: Theme(
      data: quranSheetTheme(context),
      child: Builder(builder: builder),
    ),
  );
}

Route<T> quranFadeRoute<T>(
  WidgetBuilder builder, {
  bool readerSurface = false,
}) => PageRouteBuilder<T>(
  settings: readerSurface
      ? const RouteSettings(name: quranReaderRouteName)
      : null,
  transitionDuration: const Duration(milliseconds: 180),
  reverseTransitionDuration: const Duration(milliseconds: 160),
  pageBuilder: (context, animation, secondaryAnimation) =>
      QuranPaper(builder: builder),
  transitionsBuilder: (context, animation, secondaryAnimation, child) =>
      FadeTransition(
        opacity: CurvedAnimation(
          parent: animation,
          curve: Curves.easeOut,
          reverseCurve: Curves.easeIn,
        ),
        child: child,
      ),
);
