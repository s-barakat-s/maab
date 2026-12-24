import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/shared/widgets/app_decorative_background.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('Material route backdrop matches $brightness app background', (
      tester,
    ) async {
      final theme =
          (brightness == Brightness.light ? AppTheme.light() : AppTheme.dark())
              .copyWith(platform: TargetPlatform.android);
      final colors = theme.extension<AppColors>()!;
      final transition =
          theme.pageTransitionsTheme.builders[TargetPlatform.android]!
              as PredictiveBackPageTransitionsBuilder;
      expect(transition.fallbackColor, colors.background);
      expect(theme.scaffoldBackgroundColor, colors.background);
      expect(colors.surface, isNot(colors.background));

      final navigatorKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          theme: theme,
          builder: (context, child) => AppDecorativeBackground(child: child!),
          home: const Scaffold(backgroundColor: Colors.transparent),
        ),
      );

      final route = MaterialPageRoute<void>(
        builder: (_) => const Scaffold(backgroundColor: Colors.transparent),
      );
      expect(route.opaque, isTrue);
      navigatorKey.currentState!.push(route);

      void expectTransitionBackdrop() {
        final boxes = tester.widgetList<ColoredBox>(find.byType(ColoredBox));
        expect(boxes.any((box) => box.color == colors.background), isTrue);
        expect(boxes.any((box) => box.color == colors.surface), isFalse);
      }

      void expectCompletedBackdrop() {
        final boxes = tester.widgetList<ColoredBox>(find.byType(ColoredBox));
        expect(boxes.any((box) => box.color == colors.surface), isFalse);
        expect(
          tester
              .widgetList<Scaffold>(find.byType(Scaffold))
              .every(
                (scaffold) => scaffold.backgroundColor == Colors.transparent,
              ),
          isTrue,
        );
        if (brightness == Brightness.light) {
          expect(boxes.any((box) => box.color == colors.background), isTrue);
        } else {
          final decorations = tester.widgetList<DecoratedBox>(
            find.byType(DecoratedBox),
          );
          expect(
            decorations.any(
              (box) =>
                  (box.decoration as BoxDecoration?)?.gradient
                      is LinearGradient &&
                  ((box.decoration as BoxDecoration).gradient!
                              as LinearGradient)
                          .colors
                          .last ==
                      colors.background,
            ),
            isTrue,
          );
        }
      }

      await tester.pump(); // First transition frame.
      expectTransitionBackdrop();
      await tester.pump(const Duration(milliseconds: 225)); // Midpoint.
      expectTransitionBackdrop();
      await tester.pumpAndSettle(); // Completed push.
      expect(route.isActive, isTrue);
      expectCompletedBackdrop();

      navigatorKey.currentState!.pop();
      await tester.pump(); // First reverse frame.
      expectTransitionBackdrop();
      await tester.pump(const Duration(milliseconds: 225)); // Reverse midpoint.
      expectTransitionBackdrop();
      await tester.pumpAndSettle(); // Completed pop.
      expect(route.isActive, isFalse);
      expectCompletedBackdrop();
    });
  }
}
