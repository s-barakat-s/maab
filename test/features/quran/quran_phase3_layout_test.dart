import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/core/theme/rafiqi_palette.dart';
import 'package:tasbeh/features/quran/audio/application/quran_audio_runtime.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'package:tasbeh/features/quran/presentation/quran_audio_downloads_screen.dart';
import 'package:tasbeh/features/quran/presentation/quran_reader_settings_sheet.dart';

void main() {
  for (final configuration in <({double width, Brightness brightness})>[
    (width: 320, brightness: Brightness.light),
    (width: 360, brightness: Brightness.dark),
  ]) {
    testWidgets('download manager fits ${configuration.width}px '
        '${configuration.brightness.name} RTL at 1.3x', (tester) async {
      await _pumpAtSize(
        tester,
        configuration: configuration,
        child: QuranAudioDownloadsScreen(
          repository: _UnusedRepository(),
          runtime: QuranAudioRuntime.instance,
          inventoryLoader: () async => const QuranAudioCacheInventory(
            surahs: [
              QuranAudioSurahCacheStatus(
                surahNumber: 1,
                surahName: 'الفاتحة',
                totalAyahs: 7,
                cachedAyahs: 7,
                cachedBytes: 2048,
              ),
              QuranAudioSurahCacheStatus(
                surahNumber: 2,
                surahName: 'البقرة',
                totalAyahs: 286,
                cachedAyahs: 3,
                cachedBytes: 4096,
              ),
            ],
          ),
        ),
      );
      expect(find.text('التلاوات المحفوظة'), findsOneWidget);
      expect(find.textContaining('متاحة كاملة دون اتصال'), findsOneWidget);
      await tester.tap(find.text('حذف كل تلاوات القرآن المحفوظة'));
      await tester.pumpAndSettle();
      expect(find.text('حذف كل التلاوات المحفوظة؟'), findsOneWidget);
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.textContaining('محفوظة جزئيًا'),
        120,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.textContaining('محفوظة جزئيًا'), findsOneWidget);
      _expectNoException(tester);
    });
  }

  testWidgets('reader settings scroll safely at 320px and large text', (
    tester,
  ) async {
    await _pumpAtSize(
      tester,
      configuration: (width: 320, brightness: Brightness.dark),
      child: Builder(
        builder: (context) => Center(
          child: FilledButton(
            onPressed: () => showQuranReaderSettingsSheet(
              context,
              autoFollowEnabled: true,
              translationVisible: false,
              translationController: null,
              onAutoFollowChanged: (_) {},
              onTranslationVisibilityChanged: (_) {},
            ),
            child: const Text('فتح الإعدادات'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('فتح الإعدادات'));
    await tester.pumpAndSettle();
    expect(find.text('إعدادات عرض المصحف'), findsOneWidget);
    expect(find.text('متابعة التلاوة تلقائيًا'), findsOneWidget);
    expect(find.text('مظهر الصفحة'), findsOneWidget);
    _expectNoException(tester);
  });

  testWidgets('download inventory failure retries without setState errors', (
    tester,
  ) async {
    var loads = 0;
    await _pumpAtSize(
      tester,
      configuration: (width: 360, brightness: Brightness.light),
      child: QuranAudioDownloadsScreen(
        repository: _UnusedRepository(),
        runtime: QuranAudioRuntime.instance,
        inventoryLoader: () {
          loads += 1;
          if (loads == 1) {
            return Future<QuranAudioCacheInventory>.error(
              StateError('inventory unavailable'),
            );
          }
          return Future.value(
            const QuranAudioCacheInventory(
              surahs: [
                QuranAudioSurahCacheStatus(
                  surahNumber: 1,
                  surahName: 'الفاتحة',
                  totalAyahs: 7,
                  cachedAyahs: 0,
                  cachedBytes: 0,
                ),
              ],
            ),
          );
        },
      ),
    );
    expect(find.text('تعذر تحميل التلاوات المحفوظة.'), findsOneWidget);

    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('سورة الفاتحة'), findsOneWidget);
    expect(loads, 2);
    _expectNoException(tester);
  });

  testWidgets('pending download inventory load may finish after disposal', (
    tester,
  ) async {
    final pending = Completer<QuranAudioCacheInventory>();
    await _pumpAtSize(
      tester,
      configuration: (width: 360, brightness: Brightness.dark),
      child: QuranAudioDownloadsScreen(
        repository: _UnusedRepository(),
        runtime: QuranAudioRuntime.instance,
        inventoryLoader: () => pending.future,
      ),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    pending.complete(const QuranAudioCacheInventory(surahs: []));
    await tester.pump();
    _expectNoException(tester);
  });
}

Future<void> _pumpAtSize(
  WidgetTester tester, {
  required ({double width, Brightness brightness}) configuration,
  required Widget child,
}) async {
  tester.view.physicalSize = Size(configuration.width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildRafiqiTheme(
        palette: RafiqiPalette.rafiqi,
        brightness: configuration.brightness,
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: const TextScaler.linear(1.3)),
        child: Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
      home: Scaffold(body: child),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void _expectNoException(WidgetTester tester) {
  final exception = tester.takeException();
  expect(exception, isNull, reason: exception?.toString());
}

final class _UnusedRepository extends Fake implements QuranRepository {}
