import 'package:flutter/material.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_home_screen.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_landscape_screen.dart';

/// Route name used by the shared overlay for route-scoped mini-player
/// suppression on the Radio Home, where the embedded cabinet is visible.
const radioHomeRouteName = 'radio_home';
const radioLandscapeRouteName = 'radio_landscape_display';

Widget radioFeatureEntry({RadioFeatureScope? scope}) =>
    RadioHomeScreen(scope: scope ?? RadioFeatureScope.instance);

Route<void> radioFeatureRoute({RadioFeatureScope? scope}) => PageRouteBuilder(
  settings: const RouteSettings(name: radioHomeRouteName),
  transitionDuration: const Duration(milliseconds: 200),
  reverseTransitionDuration: const Duration(milliseconds: 170),
  pageBuilder: (_, _, _) => radioFeatureEntry(scope: scope),
  transitionsBuilder: (_, animation, _, child) => FadeTransition(
    opacity: CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    ),
    child: child,
  ),
);

Route<T> radioFadeRoute<T>(Widget child) => PageRouteBuilder<T>(
  transitionDuration: const Duration(milliseconds: 190),
  reverseTransitionDuration: const Duration(milliseconds: 160),
  pageBuilder: (_, _, _) => child,
  transitionsBuilder: (_, animation, _, child) => FadeTransition(
    opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
    child: child,
  ),
);

Route<void> radioLandscapeRoute({required RadioFeatureScope scope}) =>
    PageRouteBuilder<void>(
      settings: const RouteSettings(name: radioLandscapeRouteName),
      transitionDuration: const Duration(milliseconds: 240),
      reverseTransitionDuration: const Duration(milliseconds: 190),
      pageBuilder: (_, _, _) => RadioLandscapeScreen(scope: scope),
      transitionsBuilder: (_, animation, _, child) => FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
        child: child,
      ),
    );
