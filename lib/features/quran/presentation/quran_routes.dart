import 'package:flutter/material.dart';
import 'package:tasbeh/shared/widgets/app_decorative_background.dart';

const quranReaderRouteName = '/quran/reader';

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
      AppDecorativeBackground(child: builder(context)),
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
