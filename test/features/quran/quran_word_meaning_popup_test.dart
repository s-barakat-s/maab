import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/core/theme/rafiqi_palette.dart';
import 'package:tasbeh/features/quran/application/meanings/offline_seraj_meanings.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/presentation/quran_reading_style.dart';
import 'package:tasbeh/features/quran/presentation/quran_word_meaning_popup.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('meaning selection opens, switches, and toggles one popup', () {
    final controller = QuranMeaningSelectionController();
    addTearDown(controller.dispose);
    final first = WordKey(1, 1, 1);
    final second = WordKey(1, 1, 2);

    expect(controller.handleTap(first, isEligible: true), isTrue);
    expect(controller.value, first);
    expect(controller.handleTap(second, isEligible: true), isTrue);
    expect(controller.value, second);
    expect(controller.handleTap(second, isEligible: true), isTrue);
    expect(controller.value, isNull);
  });

  test('missing meanings do not open and dismissal clears selection', () {
    final controller = QuranMeaningSelectionController();
    addTearDown(controller.dispose);
    final eligible = WordKey(1, 1, 1);
    final missing = WordKey(1, 1, 2);

    expect(controller.handleTap(missing, isEligible: false), isFalse);
    expect(controller.value, isNull);
    expect(controller.handleTap(eligible, isEligible: true), isTrue);

    controller.dismiss();

    expect(controller.value, isNull);
  });

  testWidgets('tap outside the compact card invokes dismissal', (tester) async {
    var dismissals = 0;
    await _pumpPopup(tester, onTapOutside: () => dismissals++);

    final cardRect = tester.getRect(
      find.byKey(const ValueKey('quran-word-meaning-popup')),
    );
    const outsidePoint = Offset(16, 620);
    expect(cardRect.contains(outsidePoint), isFalse);

    await tester.tapAt(outsidePoint);
    await tester.pump();

    expect(dismissals, 1);
  });

  testWidgets('outside dismissal waits for tap up', (tester) async {
    var dismissals = 0;
    await _pumpPopup(tester, onTapOutside: () => dismissals++);
    const outsidePoint = Offset(16, 620);

    final gesture = await tester.startGesture(outsidePoint);
    await tester.pump();
    expect(dismissals, 0);

    await gesture.up();
    await tester.pump();
    expect(dismissals, 1);
  });

  testWidgets('popup card stays inside MediaQuery safe areas', (tester) async {
    await _pumpPopup(
      tester,
      anchorRect: const Rect.fromLTWH(170, 180, 40, 30),
      safeInsets: const EdgeInsets.only(top: 80, bottom: 40),
    );

    final cardRect = tester.getRect(
      find.byKey(const ValueKey('quran-word-meaning-popup')),
    );

    expect(cardRect.top, greaterThanOrEqualTo(92));
    expect(cardRect.bottom, lessThanOrEqualTo(588));
  });

  testWidgets('long verbatim meaning is bounded at a screen edge', (
    tester,
  ) async {
    const longMeaning =
        'معنى محلي طويل محفوظ كما ورد في المصدر، '
        'معنى محلي طويل محفوظ كما ورد في المصدر، '
        'معنى محلي طويل محفوظ كما ورد في المصدر، '
        'معنى محلي طويل محفوظ كما ورد في المصدر.';
    const match = QuranWordMeaningMatch(
      entry: QuranWordMeaningEntry(
        sourceText: 'عبارة موثقة',
        meaning: longMeaning,
      ),
      startWord: 1,
      endWord: 2,
    );
    await _pumpPopup(
      tester,
      anchorRect: const Rect.fromLTWH(330, 300, 28, 30),
      safeInsets: const EdgeInsets.fromLTRB(20, 30, 24, 40),
      match: match,
    );

    final cardFinder = find.byKey(const ValueKey('quran-word-meaning-popup'));
    final cardRect = tester.getRect(cardFinder);
    final richText = tester
        .widgetList<RichText>(
          find.descendant(of: cardFinder, matching: find.byType(RichText)),
        )
        .map((widget) => widget.text.toPlainText())
        .join();

    expect(cardRect.left, greaterThanOrEqualTo(32));
    expect(cardRect.right, lessThanOrEqualTo(324));
    expect(cardRect.height, lessThanOrEqualTo(218));
    expect(richText, contains('عبارة موثقة'));
    expect(richText, contains(longMeaning));
    expect(
      find.text(OfflineSerajMeaningsRepository.sourceAttribution),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('dark theme keeps cream popup and forest-green ink', (
    tester,
  ) async {
    await _pumpPopup(tester, brightness: Brightness.dark);
    final cardFinder = find.byKey(
      const ValueKey('quran-word-meaning-popup'),
    );
    final card = tester.widget<Material>(cardFinder);
    final meaningText = tester
        .widgetList<RichText>(
          find.descendant(of: cardFinder, matching: find.byType(RichText)),
        )
        .firstWhere((widget) => widget.text.toPlainText().contains('نُعَاسٌ'));

    final style = QuranReadingStyle.of(tester.element(cardFinder));
    expect(style.dark, isTrue);
    expect(card.color, style.bubble);
    expect(meaningText.text.style?.color, style.onBubble);
  });
}

const _match = QuranWordMeaningMatch(
  entry: QuranWordMeaningEntry(sourceText: 'سِنَةٌ', meaning: 'نُعَاسٌ.'),
  startWord: 3,
  endWord: 3,
);

Future<void> _pumpPopup(
  WidgetTester tester, {
  VoidCallback? onTapOutside,
  Rect anchorRect = const Rect.fromLTWH(170, 300, 40, 30),
  EdgeInsets safeInsets = EdgeInsets.zero,
  QuranWordMeaningMatch match = _match,
  Brightness brightness = Brightness.light,
}) async {
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.binding.setSurfaceSize(const Size(360, 640));
  await tester.pumpWidget(
    MaterialApp(
      theme: buildRafiqiTheme(
        palette: RafiqiPalette.rafiqi,
        brightness: brightness,
      ),
      home: Scaffold(
        body: MediaQuery(
          data: MediaQueryData(size: const Size(360, 640), padding: safeInsets),
          child: QuranAnchoredMeaningPopup(
            anchorRect: anchorRect,
            match: match,
            onTapOutside: onTapOutside,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}
