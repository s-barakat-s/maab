import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/app/navigation/main_shell_screen.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/core/theme/rafiqi_palette.dart';

void main() {
  testWidgets('Quran route covers shell tabs and Back restores them', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildRafiqiTheme(
          palette: RafiqiPalette.rafiqi,
          brightness: Brightness.light,
        ),
        home: const _ShellHarness(),
      ),
    );

    expect(find.byKey(const ValueKey('shell-bottom-tabs')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('open-quran')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('quran-reader')), findsOneWidget);
    expect(find.byKey(const ValueKey('shell-bottom-tabs')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('open-quran-subscreen')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('quran-subscreen')), findsOneWidget);
    expect(find.byKey(const ValueKey('shell-bottom-tabs')), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('quran-reader')), findsOneWidget);
    expect(find.byKey(const ValueKey('shell-bottom-tabs')), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shell-bottom-tabs')), findsOneWidget);
  });
}

final class _ShellHarness extends StatelessWidget {
  const _ShellHarness();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: FilledButton(
        key: const ValueKey('open-quran'),
        onPressed: () =>
            pushQuranAboveMainShell<void>(context, const _QuranReaderFixture()),
        child: const Text('Open Quran'),
      ),
    ),
    bottomNavigationBar: NavigationBar(
      key: const ValueKey('shell-bottom-tabs'),
      selectedIndex: 0,
      destinations: const [
        NavigationDestination(icon: Icon(Icons.home_rounded), label: 'Home'),
        NavigationDestination(
          icon: Icon(Icons.menu_book_rounded),
          label: 'Quran',
        ),
      ],
    ),
  );
}

final class _QuranReaderFixture extends StatelessWidget {
  const _QuranReaderFixture();

  @override
  Widget build(BuildContext context) => Scaffold(
    key: const ValueKey('quran-reader'),
    body: Center(
      child: FilledButton(
        key: const ValueKey('open-quran-subscreen'),
        onPressed: () => Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => const Scaffold(
              key: ValueKey('quran-subscreen'),
              body: SizedBox.expand(),
            ),
          ),
        ),
        child: const Text('Open sub-screen'),
      ),
    ),
  );
}
