import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/features/adhkar/data/repositories/adhkar_local_repository.dart';
import 'package:tasbeh/features/adhkar/presentation/controllers/wird_reader_controller.dart';
import 'package:tasbeh/features/adhkar_strand/data/maab_wird_session.dart';
import 'package:tasbeh/features/adhkar_strand/data/wird_from_json.dart';
import 'package:tasbeh/features/adhkar_strand/data/mushaf_fonts.dart';
import 'package:tasbeh/features/adhkar_strand/presentation/controllers/wird_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'canonical normalized JSON and existing entities preserve compound steps',
    () async {
      for (final id in ['morning', 'evening', 'after_prayer', 'sleep']) {
        final category = await AdhkarLocalRepository.loadCanonicalCategory(id);
        final decoded =
            jsonDecode(
                  await rootBundle.loadString(
                    'assets/data/adhkar/normalized/$id.json',
                  ),
                )
                as List;
        final original = wirdFromJson(category.title, decoded);
        final integrated = MaabWirdSession.fromCategory(category);
        expect(integrated.steps.length, original.steps.length);
        expect(integrated.slots, original.slots);
        for (var i = 0; i < original.steps.length; i++) {
          expect(integrated.steps[i].count, original.steps[i].count);
          expect(integrated.steps[i].slot, original.steps[i].slot);
          expect(integrated.steps[i].round, original.steps[i].round);
          expect(integrated.steps[i].rounds, original.steps[i].rounds);
          expect(integrated.steps[i].passage, original.steps[i].passage);
          expect(integrated.steps[i].id, category.items[i].id);
        }
      }
    },
  );

  test(
    'rapid callbacks persist once, resume exact step/count, and restart',
    () async {
      final category = await AdhkarLocalRepository.loadCanonicalCategory(
        'morning',
      );
      final reader = WirdReaderController(category: category);
      await reader.initialize();
      final session = MaabWirdSession(reader);
      for (var i = 0; i < 2; i++) {
        session.onProgress(i, session.wird.steps[i].count);
        session.onProgress(i, session.wird.steps[i].count);
      }
      session.onProgress(2, 1);
      await session.flushed;
      final reopened = WirdReaderController(category: category);
      await reopened.initialize();
      final resumed = MaabWirdSession(reopened);
      expect(resumed.initialStep, 2);
      expect(resumed.initialCount, 1);
      expect(reader.isItemCompleted(category.items[0].id), true);
      await resumed.restart();
      expect(reopened.index, 0);
      expect(reopened.remaining, category.items.first.repeatCount);
      reader.dispose();
      reopened.dispose();
    },
  );

  test(
    'whole collection completion persists through the existing reader',
    () async {
      final category = await AdhkarLocalRepository.loadCanonicalCategory(
        'after_prayer',
      );
      final reader = WirdReaderController(category: category);
      await reader.initialize();
      final session = MaabWirdSession(reader);
      for (var i = 0; i < session.wird.steps.length; i++) {
        session.onProgress(i, session.wird.steps[i].count);
      }
      await session.onFinished();
      expect(reader.isComplete, true);
      final restored = WirdReaderController(category: category);
      await restored.initialize();
      expect(restored.isComplete, true);
      reader.dispose();
      restored.dispose();
    },
  );

  test('original controller restores partial counts on navigation', () async {
    final category = await AdhkarLocalRepository.loadCanonicalCategory(
      'morning',
    );
    final reader = WirdReaderController(category: category);
    await reader.initialize();
    final session = MaabWirdSession(reader);
    session.onProgress(2, 1);
    await session.flushed;
    final controller = WirdController(
      vsync: const TestVSync(),
      wird: session.wird,
      manual: true,
      vibration: false,
      countForStep: session.countForStep,
    );
    controller.jump(2);
    expect(controller.count, 1);
    controller.dispose();
    reader.dispose();
  });

  test('supplied Hafs font loads with optional QCF files absent', () async {
    await MushafFonts.load();
    expect(MushafFonts.has(MushafFonts.hafs), true);
    expect(MushafFonts.has('QCF4_Hafs_04'), false);
    expect(MushafFonts.has('QCF4_Hafs_47'), false);
  });
}
