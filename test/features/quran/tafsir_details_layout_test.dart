import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/application/tafsir/quran_tafsir_provider.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'package:tasbeh/features/quran/presentation/tafsir_details_screen.dart';
import 'package:tasbeh/features/quran/presentation/uthmanic_ayah_text.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final fontBytes = await File(
      'quran_resources/single_font_comparison/fonts/uthmanic_hafs_v20.ttf',
    ).readAsBytes();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler('flutter/assets', (message) async {
          if (message == null) return null;
          final bytes = message.buffer.asUint8List(
            message.offsetInBytes,
            message.lengthInBytes,
          );
          final assetKey = utf8.decode(bytes);
          return assetKey == KfgqpcUthmanicHafsFont.assetPath
              ? ByteData.sublistView(Uint8List.fromList(fontBytes))
              : null;
        });
  });

  tearDownAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler('flutter/assets', null);
  });

  testWidgets('bottom actions stay fixed for short and long Tafsir', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(400, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await _pumpScreen(tester, tafsir: 'تفسير قصير.');
    final shortPrevious = tester.getRect(find.text('الآية السابقة'));
    final shortNext = tester.getRect(find.text('الآية التالية'));
    final sourceFinder = find.text(
      'المصدر: التفسير الميسر - '
      'مجمع الملك فهد لطباعة المصحف الشريف - عبر QuranEnc',
    );
    final shortSource = tester.getRect(sourceFinder);

    await _pumpScreen(
      tester,
      tafsir: List.filled(
        100,
        'هذا تفسير طويل لاختبار تمرير المحتوى مع ثبات أدوات التنقل.',
      ).join(' '),
    );
    final longPrevious = tester.getRect(find.text('الآية السابقة'));
    final longNext = tester.getRect(find.text('الآية التالية'));
    final longSource = tester.getRect(sourceFinder);

    expect(longPrevious.top, shortPrevious.top);
    expect(longNext.top, shortNext.top);
    expect(longSource.top, shortSource.top);
    expect(longSource.top, greaterThan(longPrevious.bottom));

    final source = tester.widget<Text>(sourceFinder);
    expect(source.maxLines, 1);
    expect(source.softWrap, isFalse);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await tester.pump();
    expect(tester.getRect(find.text('الآية السابقة')).top, longPrevious.top);
    expect(tester.getRect(find.text('الآية التالية')).top, longNext.top);
  });

  testWidgets('RTL navigation arrows have the requested side and direction', (
    tester,
  ) async {
    await _pumpScreen(tester, tafsir: 'تفسير قصير.');

    final previousButton = find.ancestor(
      of: find.text('الآية السابقة'),
      matching: find.byType(OutlinedButton),
    );
    final nextButton = find.ancestor(
      of: find.text('الآية التالية'),
      matching: find.byType(OutlinedButton),
    );
    final previousIcon = find.descendant(
      of: previousButton,
      matching: find.byIcon(Icons.arrow_forward_rounded),
    );
    final nextIcon = find.descendant(
      of: nextButton,
      matching: find.byIcon(Icons.arrow_back_rounded),
    );

    expect(
      tester.getCenter(previousIcon).dx,
      greaterThan(tester.getCenter(find.text('الآية السابقة')).dx),
    );
    expect(
      tester.getCenter(nextIcon).dx,
      lessThan(tester.getCenter(find.text('الآية التالية')).dx),
    );
    expect(
      tester.widget<OutlinedButton>(previousButton).style?.iconAlignment,
      IconAlignment.start,
    );
    expect(
      tester.widget<OutlinedButton>(nextButton).style?.iconAlignment,
      IconAlignment.end,
    );
  });
}

Future<void> _pumpScreen(WidgetTester tester, {required String tafsir}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: TafsirDetailsScreen(
        initialAyah: const AyahKey(1, 2),
        repository: const _TafsirTestRepository(),
        tafsirProvider: _TafsirTestProvider(tafsir),
      ),
    ),
  );
  for (var frame = 0; frame < 10; frame++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(find.text('الآية السابقة'), findsOneWidget);
}

final class _TafsirTestProvider implements QuranTafsirProvider {
  const _TafsirTestProvider(this.text);

  final String text;

  @override
  Future<List<QuranTafsirEntry>?> getEntries(List<AyahKey> keys) async => [
    QuranTafsirEntry(key: keys.single, translation: text),
  ];

  @override
  Future<QuranTafsirSourceInfo> getSourceInfo() async => _sourceInfo;
}

final class _TafsirTestRepository implements QuranRepository {
  const _TafsirTestRepository();

  @override
  Future<List<QuranSurah>> getSurahs() async => List.generate(
    114,
    (index) => QuranSurah(
      number: index + 1,
      nameArabic: index == 0 ? 'الفاتحة' : 'سورة',
      ayahCount: index == 0 ? 7 : 1,
    ),
    growable: false,
  );

  @override
  Future<QuranAyah?> getAyah(AyahKey key) async => QuranAyah(
    key: key,
    globalIndex: key.ayahNumber,
    textUthmani: 'ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَـٰلَمِينَ',
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _sourceInfo = QuranTafsirSourceInfo(
  distributor: 'QuranEnc',
  originalPublisher: 'مجمع الملك فهد لطباعة المصحف الشريف',
  translationKey: 'arabic_moyassar',
  sourceVersion: 'test',
  sourceVersionStatus: 'test',
  sourceLastModified: 'test',
  browseUrl: 'https://quranenc.com',
  sourceChecksum: 'test',
);
