import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tasbeh/features/quran/data/annotations/quran_annotation_store.dart';
import 'package:tasbeh/features/quran/domain/annotations/quran_annotation.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';

void main() {
  late Directory root;
  late QuranAnnotationStore store;

  setUp(() async {
    sqfliteFfiInit();
    SharedPreferences.setMockInitialValues({});
    root = await Directory.systemTemp.createTemp('maab-quran-personal-');
    store = QuranAnnotationStore(
      rootProvider: () async => root,
      databaseFactory: databaseFactoryFfi,
    );
  });

  tearDown(() async {
    await store.close();
    await root.delete(recursive: true);
  });

  Future<void> reopen() async {
    await store.close();
    store = QuranAnnotationStore(
      rootProvider: () async => root,
      databaseFactory: databaseFactoryFfi,
    );
  }

  test('Ayah saving is idempotent and removable', () async {
    const key = AyahKey(2, 255);
    await store.saveAyah(key);
    await store.saveAyah(key);
    expect(await store.loadSavedAyahs(), [key]);
    expect(await store.isAyahSaved(key), isTrue);
    await store.removeSavedAyah(key);
    expect(await store.loadSavedAyahs(), isEmpty);
  });

  test('page bookmarks persist across repository reinitialization', () async {
    await store.savePage(42, ayahKey: const AyahKey(2, 34));
    await reopen();
    final bookmark = (await store.loadPageBookmarks()).single;
    expect(bookmark.pageNumber, 42);
    expect(bookmark.ayahKey, const AyahKey(2, 34));
    await store.removeSavedPage(42);
    expect(await store.loadPageBookmarks(), isEmpty);
  });

  test('manual reading position remains canonical and durable', () async {
    await store.saveReadingPosition(
      255,
      ayahKey: const AyahKey(36, 28),
      surahName: 'يس',
    );
    expect((await store.loadReadingPosition())?.ayahKey, const AyahKey(36, 28));
    await reopen();
    expect((await store.loadReadingPosition())?.pageNumber, 255);
    expect((await store.loadReadingPosition())?.surahName, 'يس');
  });

  test(
    'named single and range bookmarks remain distinct and renameable',
    () async {
      const single = AyahKey(2, 255);
      const start = AyahKey(2, 255);
      const end = AyahKey(2, 257);
      await store.saveAyah(single, title: 'آية الكرسي');
      await store.saveRangeBookmark(start, end, title: 'مقطع الحفظ');
      await store.renameAyahBookmark(single, 'المفضلة');
      final range = (await store.loadRangeBookmarks()).single;
      await store.renameRangeBookmark(range.id, 'ورد المساء');
      await reopen();

      expect((await store.loadAyahBookmarks()).single.title, 'المفضلة');
      expect((await store.loadRangeBookmarks()).single.title, 'ورد المساء');
      expect((await store.loadRangeBookmarks()).single.end, end);
    },
  );

  test(
    'reading ribbon is one durable replacement independent of bookmarks',
    () async {
      await store.savePage(42, title: 'موضع محفوظ');
      await store.setReadingRibbon(42, ayahKey: const AyahKey(2, 34));
      await store.setReadingRibbon(45, ayahKey: const AyahKey(2, 43));
      await reopen();

      expect((await store.loadReadingRibbon())?.pageNumber, 45);
      expect((await store.loadPageBookmarks()).single.pageNumber, 42);
    },
  );

  test(
    'named ribbon references keep independent identities on one page',
    () async {
      final first = await store.createRibbonReference(
        name: 'ورد القراءة اليومي',
        colorId: 'maabGreen',
        pageNumber: 42,
        ayahKey: const AyahKey(2, 34),
      );
      final second = await store.createRibbonReference(
        name: 'مراجعة الحفظ',
        colorId: 'oceanBlue',
        pageNumber: 42,
        ayahKey: const AyahKey(2, 35),
      );
      await reopen();

      final references = await store.loadRibbonReferences();
      expect(references, hasLength(2));
      expect(references.map((reference) => reference.id).toSet(), hasLength(2));
      expect(
        references.map((reference) => reference.id),
        containsAll([first.id, second.id]),
      );
      expect(
        references.map((reference) => reference.colorId),
        containsAll(['maabGreen', 'oceanBlue']),
      );
    },
  );

  test('moving a reference preserves ID name and color', () async {
    final created = await store.createRibbonReference(
      name: 'ورد القراءة اليومي',
      colorId: 'maabGreen',
      pageNumber: 42,
    );
    final moved = await store.updateRibbonReferenceLocation(
      id: created.id,
      expectedRevision: created.revision,
      pageNumber: 45,
      ayahKey: const AyahKey(2, 43),
    );
    await reopen();

    final persisted = await store.loadRibbonReference(created.id);
    expect(moved, isNotNull);
    expect(persisted?.id, created.id);
    expect(persisted?.name, created.name);
    expect(persisted?.colorId, created.colorId);
    expect(persisted?.pageNumber, 45);
    expect(persisted?.ayahKey, const AyahKey(2, 43));
    expect(persisted?.revision, created.revision + 1);
  });

  test('versioned move prevents stale undo and deleted resurrection', () async {
    final created = await store.createRibbonReference(
      name: 'المتابعة',
      colorId: 'warmGold',
      pageNumber: 10,
    );
    final firstMove = (await store.updateRibbonReferenceLocation(
      id: created.id,
      expectedRevision: created.revision,
      pageNumber: 11,
    ))!;
    final secondMove = (await store.updateRibbonReferenceLocation(
      id: created.id,
      expectedRevision: firstMove.revision,
      pageNumber: 12,
    ))!;

    expect(
      await store.updateRibbonReferenceLocation(
        id: created.id,
        expectedRevision: firstMove.revision,
        pageNumber: created.pageNumber,
      ),
      isNull,
    );
    expect((await store.loadRibbonReference(created.id))?.pageNumber, 12);
    expect(
      await store.deleteRibbonReference(
        created.id,
        expectedRevision: secondMove.revision,
      ),
      isTrue,
    );
    expect(
      await store.updateRibbonReferenceLocation(
        id: created.id,
        expectedRevision: secondMove.revision,
        pageNumber: 10,
      ),
      isNull,
    );
    expect(await store.loadRibbonReference(created.id), isNull);
  });

  test('schema five singleton ribbon migrates once without deletion', () async {
    await store.close();
    final database = await databaseFactoryFfi.openDatabase(
      '${root.path}/ayah_annotations.sqlite',
      options: OpenDatabaseOptions(
        version: 5,
        singleInstance: false,
        onCreate: (database, _) async {
          await database.execute(
            'CREATE TABLE quran_annotations (id TEXT PRIMARY KEY)',
          );
          await database.execute(
            'CREATE TABLE annotation_metadata (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          );
          await database.execute('''
            CREATE TABLE quran_reading_ribbon (
              singleton INTEGER PRIMARY KEY,
              page_number INTEGER NOT NULL,
              surah_number INTEGER,
              ayah_number INTEGER,
              updated_at TEXT NOT NULL
            )
          ''');
          await database.execute('''
            CREATE TABLE quran_page_bookmarks (
              page_number INTEGER PRIMARY KEY,
              surah_number INTEGER,
              ayah_number INTEGER,
              title TEXT,
              created_at TEXT NOT NULL
            )
          ''');
          await database.execute('''
            CREATE TABLE quran_khatmahs (
              id TEXT PRIMARY KEY,
              name TEXT NOT NULL,
              started_at TEXT NOT NULL,
              target_date TEXT,
              daily_goal_pages INTEGER,
              status TEXT NOT NULL,
              completed_at TEXT
            )
          ''');
          await database.execute('''
            CREATE TABLE quran_khatmah_pages (
              khatmah_id TEXT NOT NULL,
              page_number INTEGER NOT NULL,
              completed_at TEXT NOT NULL,
              PRIMARY KEY (khatmah_id, page_number)
            )
          ''');
          await database.insert('quran_reading_ribbon', {
            'singleton': 1,
            'page_number': 255,
            'surah_number': 36,
            'ayah_number': 28,
            'updated_at': DateTime.utc(2026, 2, 1).toIso8601String(),
          });
          await database.insert('quran_page_bookmarks', {
            'page_number': 42,
            'surah_number': 2,
            'ayah_number': 34,
            'title': 'علامة باقية',
            'created_at': DateTime.utc(2026, 1, 1).toIso8601String(),
          });
          await database.insert('quran_khatmahs', {
            'id': 'legacy-khatmah',
            'name': 'ختمة باقية',
            'started_at': DateTime.utc(2026, 1, 1).toIso8601String(),
            'status': 'active',
          });
          await database.insert('quran_khatmah_pages', {
            'khatmah_id': 'legacy-khatmah',
            'page_number': 1,
            'completed_at': DateTime.utc(2026, 1, 2).toIso8601String(),
          });
        },
      ),
    );
    await database.close();
    store = QuranAnnotationStore(
      rootProvider: () async => root,
      databaseFactory: databaseFactoryFfi,
    );

    var references = await store.loadRibbonReferences();
    expect(references, hasLength(1));
    expect(references.single.id, 'legacy-reading-ribbon');
    expect(references.single.name, 'موضع القراءة');
    expect(references.single.pageNumber, 255);
    expect(references.single.ayahKey, const AyahKey(36, 28));
    expect((await store.loadReadingRibbon())?.pageNumber, 255);
    expect((await store.loadPageBookmarks()).single.title, 'علامة باقية');
    expect((await store.loadActiveKhatmah())?.completedPages, {1});

    await reopen();
    references = await store.loadRibbonReferences();
    expect(references, hasLength(1));
  });

  test('highlight opacity survives SQLite round trip', () async {
    final now = DateTime.utc(2026);
    await store.upsert(
      QuranAnnotation(
        id: 'opacity',
        editionId: qpcV4ResearchAnnotationEditionId,
        granularity: QuranAnnotationGranularity.ayah,
        startIdentity: '1:1',
        endIdentity: '1:1',
        colorId: QuranHighlightColorId.yellow,
        highlightOpacity: .58,
        createdAt: now,
        lastModifiedAt: now,
      ),
    );
    await reopen();
    expect((await store.load()).single.highlightOpacity, .58);
  });

  test('Khatmah completion is unique, undoable, and accurate', () async {
    final khatmah = await store.createKhatmah(dailyGoalPages: 5);
    await store.setKhatmahPageCompleted(khatmah.id, 1, true);
    await store.setKhatmahPageCompleted(khatmah.id, 1, true);
    var active = (await store.loadActiveKhatmah())!;
    expect(active.completedPages, {1});
    expect(active.progress, closeTo(1 / 604, 0.0000001));
    expect(active.remainingPages, 603);
    expect(active.dailyGoalPages, 5);
    await store.setKhatmahPageCompleted(khatmah.id, 1, false);
    active = (await store.loadActiveKhatmah())!;
    expect(active.completedPages, isEmpty);
  });

  test(
    'page 604 alone and out-of-order pages never complete Khatmah',
    () async {
      final target = DateTime.utc(2027, 1, 15);
      final khatmah = await store.createKhatmah(
        dailyGoalPages: 4,
        targetDate: target,
      );
      await store.setKhatmahPageCompleted(khatmah.id, 604, true);
      await store.setKhatmahPageCompleted(khatmah.id, 300, true);
      await reopen();

      final active = (await store.loadActiveKhatmah())!;
      expect(active.isComplete, isFalse);
      expect(active.completedPages, {300, 604});
      expect(active.progress, closeTo(2 / 604, 0.0000001));
      expect(active.remainingPages, 602);
      expect(active.dailyGoalPages, 4);
      expect(active.targetDate, target);
      expect(await store.loadKhatmahHistory(), isEmpty);
    },
  );

  test(
    '603 pages are incomplete until the one missing page is confirmed',
    () async {
      final khatmah = await store.createKhatmah();
      for (var page = 1; page <= 603; page++) {
        await store.setKhatmahPageCompleted(khatmah.id, page, true);
      }
      var active = (await store.loadActiveKhatmah())!;
      expect(active.completedPages.length, 603);
      expect(active.isComplete, isFalse);
      expect(await store.loadKhatmahHistory(), isEmpty);

      await store.setKhatmahPageCompleted(khatmah.id, 604, true);
      expect(await store.loadActiveKhatmah(), isNull);
      expect(
        (await store.loadKhatmahHistory()).single.completedPages.length,
        604,
      );
    },
  );

  test('navigation alone never claims Khatmah progress', () async {
    final khatmah = await store.createKhatmah();
    await store.saveReadingPosition(200, ayahKey: const AyahKey(26, 1));
    final active = (await store.loadActiveKhatmah())!;
    expect(active.id, khatmah.id);
    expect(active.completedPages, isEmpty);
  });

  test('final page completes history and permits a new Khatmah', () async {
    final first = await store.createKhatmah(name: 'الأولى');
    for (var page = 1; page <= 604; page++) {
      await store.setKhatmahPageCompleted(first.id, page, true);
    }
    expect(await store.loadActiveKhatmah(), isNull);
    final history = await store.loadKhatmahHistory();
    expect(history.single.isComplete, isTrue);
    expect(history.single.completedPages.length, 604);
    final second = await store.createKhatmah(name: 'الثانية');
    expect(second.name, 'الثانية');
  });

  test(
    'deleting the active Khatmah removes it and preserves completed history',
    () async {
      // Completed history is created first and must survive the deletion.
      final completed = await store.createKhatmah(name: 'المكتملة');
      for (var page = 1; page <= 604; page++) {
        await store.setKhatmahPageCompleted(completed.id, page, true);
      }
      expect(await store.loadKhatmahHistory(), hasLength(1));

      final active = await store.createKhatmah(name: 'الملغاة');
      await store.setKhatmahPageCompleted(active.id, 7, true);
      expect((await store.loadActiveKhatmah())!.completedPages, {7});

      await store.deleteActiveKhatmah();
      expect(await store.loadActiveKhatmah(), isNull);
      final history = await store.loadKhatmahHistory();
      expect(history, hasLength(1));
      expect(history.single.name, 'المكتملة');
      expect(history.single.completedPages.length, 604);

      // The removed Khatmah's page rows are gone, and a new Khatmah can be
      // started immediately with a clean progress state.
      final replacement = await store.createKhatmah(name: 'البديلة');
      expect((await store.loadActiveKhatmah())!.id, replacement.id);
      expect((await store.loadActiveKhatmah())!.completedPages, isEmpty);
      expect((await store.loadKhatmahHistory()).single.name, 'المكتملة');
    },
  );

  test('version-one database migrates without losing annotations', () async {
    await store.close();
    final database = await databaseFactoryFfi.openDatabase(
      '${root.path}/ayah_annotations.sqlite',
      options: OpenDatabaseOptions(
        version: 1,
        singleInstance: false,
        onCreate: (database, _) async {
          await database.execute('''
            CREATE TABLE quran_annotations (
              id TEXT PRIMARY KEY, edition_id TEXT NOT NULL,
              granularity TEXT NOT NULL, start_identity TEXT NOT NULL,
              end_identity TEXT NOT NULL, start_surah INTEGER NOT NULL,
              start_ayah INTEGER NOT NULL, end_surah INTEGER NOT NULL,
              end_ayah INTEGER NOT NULL, color_id TEXT, note TEXT,
              created_at TEXT NOT NULL, updated_at TEXT NOT NULL)
          ''');
          await database.execute(
            'CREATE TABLE annotation_metadata (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          );
          await database.insert('quran_annotations', {
            'id': 'legacy-note',
            'edition_id': 'qpc-v4-tajweed-research',
            'granularity': 'ayah',
            'start_identity': '1:1',
            'end_identity': '1:1',
            'start_surah': 1,
            'start_ayah': 1,
            'end_surah': 1,
            'end_ayah': 1,
            'color_id': null,
            'note': 'باقية',
            'created_at': DateTime.utc(2026).toIso8601String(),
            'updated_at': DateTime.utc(2026).toIso8601String(),
          });
        },
      ),
    );
    await database.close();
    store = QuranAnnotationStore(
      rootProvider: () async => root,
      databaseFactory: databaseFactoryFfi,
    );
    expect((await store.load()).single.comment, 'باقية');
    await store.saveAyah(const AyahKey(1, 1));
    expect(await store.isAyahSaved(const AyahKey(1, 1)), isTrue);
  });
}
