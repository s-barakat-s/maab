import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/quran/debug/tasmee_alignment.dart';
import 'package:tasbeh/features/quran/debug/tasmee_debug_screen.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';

class _UnusedRepository implements QuranRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('candidate selector defaults to Whisper and can select NVIDIA', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tester.pumpWidget(
      MaterialApp(
        home: TasmeeDebugScreen(
          repository: _UnusedRepository(),
          start: const AyahKey(1, 1),
        ),
      ),
    );
    final selector = find.byKey(const ValueKey('tasmee-model-selector'));
    expect(
      tester.widget<DropdownButtonFormField<String>>(selector).initialValue,
      'whisper',
    );
    await tester.tap(selector);
    await tester.pumpAndSettle();
    await tester.tap(find.text('NVIDIA').last);
    await tester.pumpAndSettle();
    expect(
      tester.widget<DropdownButtonFormField<String>>(selector).initialValue,
      'nvidia',
    );
    debugDefaultTargetPlatformOverride = null;
  });
  test(
    'comparison ignores Quran marks without changing displayed originals',
    () {
      const canonical = 'بِسْمِ ٱللَّهِ الرَّحْمَٰنِ';
      const raw = 'بسم الله الرحمن';
      final edits = alignTasmeeWords(canonical, raw);
      expect(edits.map((e) => e.kind), everyElement(TasmeeEditKind.match));
      expect(edits.first.reference, 'بِسْمِ');
      expect(edits.first.recognized, 'بسم');
      expect(canonical, 'بِسْمِ ٱللَّهِ الرَّحْمَٰنِ');
    },
  );
  test('missing, inserted and substituted words are distinct', () {
    expect(
      alignTasmeeWords('بسم الله الرحمن', 'بسم الرحمن').map((e) => e.kind),
      [TasmeeEditKind.match, TasmeeEditKind.missing, TasmeeEditKind.match],
    );
    expect(alignTasmeeWords('بسم الله', 'بسم بسم الله').map((e) => e.kind), [
      TasmeeEditKind.inserted,
      TasmeeEditKind.match,
      TasmeeEditKind.match,
    ]);
    final substitution = alignTasmeeWords('الحمد لله', 'الشكر لله');
    expect(substitution.first.kind, TasmeeEditKind.substituted);
    expect(substitution.first.reference, 'الحمد');
    expect(substitution.first.recognized, 'الشكر');
  });
  test('silence reports missing reference and never invents recognition', () {
    final edits = alignTasmeeWords('قل هو الله احد', '');
    expect(edits.length, 4);
    expect(edits.map((e) => e.kind), everyElement(TasmeeEditKind.missing));
    expect(edits.map((e) => e.recognized), everyElement(isNull));
  });
  test('debug entry is Android only', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(tasmeeDebugEnabled, false);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(tasmeeDebugEnabled, true);
    debugDefaultTargetPlatformOverride = null;
  });
}
