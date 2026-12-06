import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:tasbeh/features/quran/domain/annotations/quran_annotation.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/personal/quran_personal_models.dart';

typedef QuranAnnotationRootProvider = Future<Directory> Function();

final class QuranAnnotationStore {
  QuranAnnotationStore({
    QuranAnnotationRootProvider? rootProvider,
    DatabaseFactory? databaseFactory,
  }) : _rootProvider = rootProvider ?? _defaultRoot,
       _databaseFactory = databaseFactory ?? databaseFactorySqflitePlugin;

  static const maximumAnnotationsPerEdition = 500;
  static const _legacyStorageKey = 'quran.annotations.qpc_v4_research.v1';
  static const _databaseName = 'ayah_annotations.sqlite';
  static const _legacyMigrationKey = 'legacy_shared_preferences_v1';

  final QuranAnnotationRootProvider _rootProvider;
  final DatabaseFactory _databaseFactory;
  Future<Database>? _databaseFuture;
  int _ribbonIdSequence = 0;

  static Future<Directory> _defaultRoot() async => Directory(
    p.join((await getApplicationSupportDirectory()).path, 'quran_annotations'),
  );

  Future<Database> _database() => _databaseFuture ??= _open();

  Future<Database> _open() async {
    final root = await _rootProvider();
    await root.create(recursive: true);
    final database = await _databaseFactory.openDatabase(
      p.join(root.path, _databaseName),
      options: OpenDatabaseOptions(
        version: 6,
        singleInstance: false,
        onConfigure: (database) async {
          await database.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (database, _) async {
          await database.execute('''
            CREATE TABLE quran_annotations (
              id TEXT PRIMARY KEY,
              edition_id TEXT NOT NULL,
              granularity TEXT NOT NULL,
              start_identity TEXT NOT NULL,
              end_identity TEXT NOT NULL,
              start_surah INTEGER NOT NULL,
              start_ayah INTEGER NOT NULL,
              end_surah INTEGER NOT NULL,
              end_ayah INTEGER NOT NULL,
              color_id TEXT,
              highlight_opacity REAL NOT NULL DEFAULT 0.32,
              note TEXT,
              created_at TEXT NOT NULL,
              updated_at TEXT NOT NULL,
              CHECK (color_id IS NOT NULL OR (note IS NOT NULL AND length(trim(note)) > 0))
            )
          ''');
          await database.execute('''
            CREATE INDEX quran_annotations_range_idx
            ON quran_annotations (
              edition_id, start_surah, start_ayah, end_surah, end_ayah
            )
          ''');
          await database.execute('''
            CREATE TABLE annotation_metadata (
              key TEXT PRIMARY KEY,
              value TEXT NOT NULL
            )
          ''');
          await _createPersonalTables(database);
        },
        onUpgrade: (database, oldVersion, newVersion) async {
          if (oldVersion < 2) await _createPersonalTables(database);
          if (oldVersion < 3) {
            await database.execute(
              'ALTER TABLE quran_annotations ADD COLUMN '
              'highlight_opacity REAL NOT NULL DEFAULT 0.32',
            );
          }
          if (oldVersion < 4) {
            if (oldVersion >= 2) {
              await _upgradePersonalTablesV4(database);
            } else {
              await _createPersonalTables(database);
            }
          }
          if (oldVersion < 5 && oldVersion >= 2) {
            await database.execute(
              'ALTER TABLE quran_reading_position ADD COLUMN surah_name TEXT',
            );
          }
          if (oldVersion < 6) {
            await _createRibbonReferencesTable(database);
            await _migrateLegacyReadingRibbon(database);
          }
        },
      ),
    );
    await _importLegacyAnnotations(database);
    return database;
  }

  Future<List<QuranAnnotation>> load() async {
    final database = await _database();
    return _decodeRows(
      await database.query(
        'quran_annotations',
        where: 'edition_id = ?',
        whereArgs: [qpcV4ResearchAnnotationEditionId],
        orderBy: 'created_at ASC',
      ),
    );
  }

  Future<List<QuranAnnotation>> loadForAyahRange(
    AyahKey first,
    AyahKey last,
  ) async {
    final start = first.compareTo(last) <= 0 ? first : last;
    final end = first.compareTo(last) <= 0 ? last : first;
    final database = await _database();
    return _decodeRows(
      await database.query(
        'quran_annotations',
        where: '''
          edition_id = ?
          AND (start_surah < ? OR (start_surah = ? AND start_ayah <= ?))
          AND (end_surah > ? OR (end_surah = ? AND end_ayah >= ?))
        ''',
        whereArgs: [
          qpcV4ResearchAnnotationEditionId,
          end.surahNumber,
          end.surahNumber,
          end.ayahNumber,
          start.surahNumber,
          start.surahNumber,
          start.ayahNumber,
        ],
        orderBy: 'created_at ASC',
      ),
    );
  }

  Future<QuranAnnotation?> loadExactAyah(AyahKey key) async {
    final database = await _database();
    final rows = await database.query(
      'quran_annotations',
      where: '''
        edition_id = ? AND granularity = 'ayah'
        AND start_surah = ? AND start_ayah = ?
        AND end_surah = ? AND end_ayah = ?
      ''',
      whereArgs: [
        qpcV4ResearchAnnotationEditionId,
        key.surahNumber,
        key.ayahNumber,
        key.surahNumber,
        key.ayahNumber,
      ],
      orderBy: 'updated_at DESC',
      limit: 1,
    );
    return rows.isEmpty ? null : _decodeRow(rows.single);
  }

  Future<void> upsert(QuranAnnotation annotation) async {
    if (!annotation.isMeaningful) {
      await delete(annotation.id);
      return;
    }
    final database = await _database();
    final existing =
        Sqflite.firstIntValue(
          await database.rawQuery(
            'SELECT COUNT(*) FROM quran_annotations WHERE edition_id = ?',
            [qpcV4ResearchAnnotationEditionId],
          ),
        ) ??
        0;
    final idExists =
        Sqflite.firstIntValue(
          await database.rawQuery(
            'SELECT COUNT(*) FROM quran_annotations WHERE id = ?',
            [annotation.id],
          ),
        ) ??
        0;
    if (idExists == 0 && existing >= maximumAnnotationsPerEdition) {
      throw StateError('Quran annotation limit exceeded');
    }
    await database.insert(
      'quran_annotations',
      _toRow(annotation),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> delete(String id) async {
    final database = await _database();
    await database.delete(
      'quran_annotations',
      where: 'id = ? AND edition_id = ?',
      whereArgs: [id, qpcV4ResearchAnnotationEditionId],
    );
  }

  Future<void> applyChanges({
    Iterable<QuranAnnotation> upserts = const [],
    Iterable<String> deleteIds = const [],
  }) async {
    final database = await _database();
    final replacements = [
      for (final annotation in upserts)
        if (annotation.isMeaningful) annotation,
    ];
    final removals = deleteIds.toSet();
    await database.transaction((transaction) async {
      final rows = await transaction.query(
        'quran_annotations',
        columns: ['id'],
        where: 'edition_id = ?',
        whereArgs: [qpcV4ResearchAnnotationEditionId],
      );
      final finalIds = {for (final row in rows) row['id']! as String}
        ..removeAll(removals)
        ..addAll(replacements.map((value) => value.id));
      if (finalIds.length > maximumAnnotationsPerEdition) {
        throw StateError('Quran annotation limit exceeded');
      }
      for (final id in removals) {
        await transaction.delete(
          'quran_annotations',
          where: 'id = ? AND edition_id = ?',
          whereArgs: [id, qpcV4ResearchAnnotationEditionId],
        );
      }
      for (final annotation in replacements) {
        await transaction.insert(
          'quran_annotations',
          _toRow(annotation),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  /// Retained for legacy word-highlight editing and focused migration tests.
  Future<void> save(List<QuranAnnotation> annotations) async {
    if (annotations.length > maximumAnnotationsPerEdition) {
      throw StateError('Quran annotation limit exceeded');
    }
    final database = await _database();
    await database.transaction((transaction) async {
      await transaction.delete(
        'quran_annotations',
        where: 'edition_id = ?',
        whereArgs: [qpcV4ResearchAnnotationEditionId],
      );
      for (final annotation in annotations.where(
        (value) => value.isMeaningful,
      )) {
        await transaction.insert('quran_annotations', _toRow(annotation));
      }
    });
  }

  Future<void> close() async {
    final future = _databaseFuture;
    _databaseFuture = null;
    if (future != null) await (await future).close();
  }

  Future<List<AyahKey>> loadSavedAyahs() async {
    return List.unmodifiable([
      for (final bookmark in await loadAyahBookmarks()) bookmark.ayahKey,
    ]);
  }

  Future<List<QuranAyahBookmark>> loadAyahBookmarks() async {
    final database = await _database();
    final rows = await database.query(
      'quran_ayah_bookmarks',
      orderBy: 'created_at DESC',
    );
    return List.unmodifiable([
      for (final row in rows)
        QuranAyahBookmark(
          ayahKey: AyahKey(
            row['surah_number']! as int,
            row['ayah_number']! as int,
          ),
          createdAt: DateTime.parse(row['created_at']! as String).toUtc(),
          title: row['title'] as String?,
        ),
    ]);
  }

  Future<bool> isAyahSaved(AyahKey key) async {
    final database = await _database();
    final rows = await database.query(
      'quran_ayah_bookmarks',
      columns: ['surah_number'],
      where: 'surah_number = ? AND ayah_number = ?',
      whereArgs: [key.surahNumber, key.ayahNumber],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<void> saveAyah(AyahKey key, {String? title}) async {
    final database = await _database();
    await database.insert('quran_ayah_bookmarks', {
      'surah_number': key.surahNumber,
      'ayah_number': key.ayahNumber,
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'title': _cleanTitle(title),
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<void> removeSavedAyah(AyahKey key) async {
    final database = await _database();
    await database.delete(
      'quran_ayah_bookmarks',
      where: 'surah_number = ? AND ayah_number = ?',
      whereArgs: [key.surahNumber, key.ayahNumber],
    );
  }

  Future<List<QuranPageBookmark>> loadPageBookmarks() async {
    final database = await _database();
    final rows = await database.query(
      'quran_page_bookmarks',
      orderBy: 'created_at DESC',
    );
    return List.unmodifiable([
      for (final row in rows)
        QuranPageBookmark(
          pageNumber: row['page_number']! as int,
          ayahKey: row['surah_number'] == null
              ? null
              : AyahKey(
                  row['surah_number']! as int,
                  row['ayah_number']! as int,
                ),
          createdAt: DateTime.parse(row['created_at']! as String).toUtc(),
          title: row['title'] as String?,
        ),
    ]);
  }

  Future<bool> isPageSaved(int pageNumber) async {
    final database = await _database();
    final rows = await database.query(
      'quran_page_bookmarks',
      columns: ['page_number'],
      where: 'page_number = ?',
      whereArgs: [pageNumber],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<void> savePage(
    int pageNumber, {
    AyahKey? ayahKey,
    String? title,
  }) async {
    if (pageNumber < 1 || pageNumber > 604) {
      throw ArgumentError.value(pageNumber, 'pageNumber');
    }
    final database = await _database();
    await database.insert('quran_page_bookmarks', {
      'page_number': pageNumber,
      'surah_number': ayahKey?.surahNumber,
      'ayah_number': ayahKey?.ayahNumber,
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'title': _cleanTitle(title),
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<void> removeSavedPage(int pageNumber) async {
    final database = await _database();
    await database.delete(
      'quran_page_bookmarks',
      where: 'page_number = ?',
      whereArgs: [pageNumber],
    );
  }

  Future<void> saveRangeBookmark(
    AyahKey start,
    AyahKey end, {
    String? title,
  }) async {
    final first = start.compareTo(end) <= 0 ? start : end;
    final last = start.compareTo(end) <= 0 ? end : start;
    final id = '${first.serialize()}-${last.serialize()}';
    final database = await _database();
    await database.insert('quran_range_bookmarks', {
      'id': id,
      'start_surah': first.surahNumber,
      'start_ayah': first.ayahNumber,
      'end_surah': last.surahNumber,
      'end_ayah': last.ayahNumber,
      'title': _cleanTitle(title),
      'created_at': DateTime.now().toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<List<QuranRangeBookmark>> loadRangeBookmarks() async {
    final database = await _database();
    final rows = await database.query(
      'quran_range_bookmarks',
      orderBy: 'created_at DESC',
    );
    return List.unmodifiable([
      for (final row in rows)
        QuranRangeBookmark(
          id: row['id']! as String,
          start: AyahKey(row['start_surah']! as int, row['start_ayah']! as int),
          end: AyahKey(row['end_surah']! as int, row['end_ayah']! as int),
          title: row['title'] as String?,
          createdAt: DateTime.parse(row['created_at']! as String).toUtc(),
        ),
    ]);
  }

  Future<void> removeRangeBookmark(String id) async {
    final database = await _database();
    await database.delete(
      'quran_range_bookmarks',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> renameAyahBookmark(AyahKey key, String? title) async {
    final database = await _database();
    await database.update(
      'quran_ayah_bookmarks',
      {'title': _cleanTitle(title)},
      where: 'surah_number = ? AND ayah_number = ?',
      whereArgs: [key.surahNumber, key.ayahNumber],
    );
  }

  Future<void> renamePageBookmark(int page, String? title) async {
    final database = await _database();
    await database.update(
      'quran_page_bookmarks',
      {'title': _cleanTitle(title)},
      where: 'page_number = ?',
      whereArgs: [page],
    );
  }

  Future<void> renameRangeBookmark(String id, String? title) async {
    final database = await _database();
    await database.update(
      'quran_range_bookmarks',
      {'title': _cleanTitle(title)},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> setReadingRibbon(int pageNumber, {AyahKey? ayahKey}) async {
    if (pageNumber < 1 || pageNumber > 604) {
      throw ArgumentError.value(pageNumber, 'pageNumber');
    }
    final database = await _database();
    await database.insert('quran_reading_ribbon', {
      'singleton': 1,
      'page_number': pageNumber,
      'surah_number': ayahKey?.surahNumber,
      'ayah_number': ayahKey?.ayahNumber,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<QuranReadingRibbon?> loadReadingRibbon() async {
    final database = await _database();
    final rows = await database.query('quran_reading_ribbon', limit: 1);
    if (rows.isEmpty) return null;
    final row = rows.single;
    return QuranReadingRibbon(
      pageNumber: row['page_number']! as int,
      ayahKey: row['surah_number'] == null
          ? null
          : AyahKey(row['surah_number']! as int, row['ayah_number']! as int),
      updatedAt: DateTime.parse(row['updated_at']! as String).toUtc(),
    );
  }

  Future<List<QuranRibbonReference>> loadRibbonReferences() async {
    final database = await _database();
    final rows = await database.query(
      'quran_ribbon_references',
      orderBy: 'updated_at DESC, created_at DESC',
    );
    return rows.map(_decodeRibbonReference).toList(growable: false);
  }

  Future<QuranRibbonReference?> loadRibbonReference(String id) async {
    final database = await _database();
    return _loadRibbonReference(database, id);
  }

  Future<QuranRibbonReference> createRibbonReference({
    required String name,
    required String colorId,
    required int pageNumber,
    AyahKey? ayahKey,
  }) async {
    _validateRibbonLocation(pageNumber, ayahKey);
    final cleanName = name.trim();
    final cleanColor = colorId.trim();
    if (cleanName.isEmpty) throw ArgumentError.value(name, 'name');
    if (cleanColor.isEmpty) throw ArgumentError.value(colorId, 'colorId');
    final database = await _database();
    final now = DateTime.now().toUtc();
    final id =
        'ribbon-${now.microsecondsSinceEpoch.toRadixString(36)}-'
        '${(_ribbonIdSequence++).toRadixString(36)}';
    await database.insert('quran_ribbon_references', {
      'id': id,
      'name': cleanName,
      'color_id': cleanColor,
      'page_number': pageNumber,
      'surah_number': ayahKey?.surahNumber,
      'ayah_number': ayahKey?.ayahNumber,
      'created_at': now.toIso8601String(),
      'updated_at': now.toIso8601String(),
      'revision': 1,
    });
    return (await _loadRibbonReference(database, id))!;
  }

  Future<QuranRibbonReference?> updateRibbonReferenceLocation({
    required String id,
    required int expectedRevision,
    required int pageNumber,
    AyahKey? ayahKey,
  }) async {
    _validateRibbonLocation(pageNumber, ayahKey);
    final database = await _database();
    final changed = await database.update(
      'quran_ribbon_references',
      {
        'page_number': pageNumber,
        'surah_number': ayahKey?.surahNumber,
        'ayah_number': ayahKey?.ayahNumber,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
        'revision': expectedRevision + 1,
      },
      where: 'id = ? AND revision = ?',
      whereArgs: [id, expectedRevision],
    );
    return changed == 1 ? _loadRibbonReference(database, id) : null;
  }

  Future<QuranRibbonReference?> updateRibbonReferenceDetails({
    required String id,
    required int expectedRevision,
    required String name,
    required String colorId,
  }) async {
    final cleanName = name.trim();
    final cleanColor = colorId.trim();
    if (cleanName.isEmpty) throw ArgumentError.value(name, 'name');
    if (cleanColor.isEmpty) throw ArgumentError.value(colorId, 'colorId');
    final database = await _database();
    final changed = await database.update(
      'quran_ribbon_references',
      {
        'name': cleanName,
        'color_id': cleanColor,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
        'revision': expectedRevision + 1,
      },
      where: 'id = ? AND revision = ?',
      whereArgs: [id, expectedRevision],
    );
    return changed == 1 ? _loadRibbonReference(database, id) : null;
  }

  Future<bool> deleteRibbonReference(String id, {int? expectedRevision}) async {
    final database = await _database();
    final changed = await database.delete(
      'quran_ribbon_references',
      where: expectedRevision == null ? 'id = ?' : 'id = ? AND revision = ?',
      whereArgs: expectedRevision == null ? [id] : [id, expectedRevision],
    );
    return changed == 1;
  }

  Future<void> saveReadingPosition(
    int pageNumber, {
    AyahKey? ayahKey,
    String? surahName,
  }) async {
    if (pageNumber < 1 || pageNumber > 604) return;
    final database = await _database();
    await database.insert('quran_reading_position', {
      'singleton': 1,
      'page_number': pageNumber,
      'surah_number': ayahKey?.surahNumber,
      'ayah_number': ayahKey?.ayahNumber,
      'surah_name': _cleanTitle(surahName),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<QuranReadingPosition?> loadReadingPosition() async {
    final database = await _database();
    final rows = await database.query(
      'quran_reading_position',
      where: 'singleton = 1',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final row = rows.single;
    return QuranReadingPosition(
      pageNumber: row['page_number']! as int,
      ayahKey: row['surah_number'] == null
          ? null
          : AyahKey(row['surah_number']! as int, row['ayah_number']! as int),
      surahName: row['surah_name'] as String?,
      updatedAt: DateTime.parse(row['updated_at']! as String).toUtc(),
    );
  }

  Future<QuranKhatmah> createKhatmah({
    String? name,
    DateTime? targetDate,
    int? dailyGoalPages,
  }) async {
    final database = await _database();
    final now = DateTime.now().toUtc();
    final id = 'khatmah-${now.microsecondsSinceEpoch.toRadixString(36)}';
    await database.transaction((transaction) async {
      await transaction.update('quran_khatmahs', {
        'status': 'paused',
      }, where: "status = 'active'");
      await transaction.insert('quran_khatmahs', {
        'id': id,
        'name': name?.trim().isNotEmpty == true ? name!.trim() : 'ختمة القرآن',
        'started_at': now.toIso8601String(),
        'target_date': targetDate?.toUtc().toIso8601String(),
        'daily_goal_pages': dailyGoalPages,
        'status': 'active',
      });
    });
    return (await loadActiveKhatmah())!;
  }

  Future<QuranKhatmah?> loadActiveKhatmah() async {
    final database = await _database();
    final rows = await database.query(
      'quran_khatmahs',
      where: "status = 'active'",
      orderBy: 'started_at DESC',
      limit: 1,
    );
    return rows.isEmpty ? null : _decodeKhatmah(database, rows.single);
  }

  Future<List<QuranKhatmah>> loadKhatmahHistory() async {
    final database = await _database();
    final rows = await database.query(
      'quran_khatmahs',
      where: "status = 'completed'",
      orderBy: 'completed_at DESC',
    );
    return Future.wait([for (final row in rows) _decodeKhatmah(database, row)]);
  }

  /// Permanently deletes the active khatmah together with its recorded
  /// pages. Completed-khatmah history is never touched: the delete is
  /// restricted to the single row whose status is still `active`.
  Future<void> deleteActiveKhatmah() async {
    final database = await _database();
    await database.transaction((transaction) async {
      final rows = await transaction.query(
        'quran_khatmahs',
        columns: ['id'],
        where: "status = 'active'",
        orderBy: 'started_at DESC',
        limit: 1,
      );
      if (rows.isEmpty) return;
      final id = rows.single['id']! as String;
      await transaction.delete(
        'quran_khatmah_pages',
        where: 'khatmah_id = ?',
        whereArgs: [id],
      );
      await transaction.delete(
        'quran_khatmahs',
        where: "id = ? AND status = 'active'",
        whereArgs: [id],
      );
    });
  }

  Future<void> setKhatmahPageCompleted(
    String khatmahId,
    int pageNumber,
    bool completed,
  ) async {
    if (pageNumber < 1 || pageNumber > 604) {
      throw ArgumentError.value(pageNumber, 'pageNumber');
    }
    final database = await _database();
    await database.transaction((transaction) async {
      if (completed) {
        await transaction.insert('quran_khatmah_pages', {
          'khatmah_id': khatmahId,
          'page_number': pageNumber,
          'completed_at': DateTime.now().toUtc().toIso8601String(),
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      } else {
        await transaction.delete(
          'quran_khatmah_pages',
          where: 'khatmah_id = ? AND page_number = ?',
          whereArgs: [khatmahId, pageNumber],
        );
      }
      final count =
          Sqflite.firstIntValue(
            await transaction.rawQuery(
              'SELECT COUNT(*) FROM quran_khatmah_pages WHERE khatmah_id = ?',
              [khatmahId],
            ),
          ) ??
          0;
      await transaction.update(
        'quran_khatmahs',
        {
          'status': count == 604 ? 'completed' : 'active',
          'completed_at': count == 604
              ? DateTime.now().toUtc().toIso8601String()
              : null,
        },
        where: 'id = ?',
        whereArgs: [khatmahId],
      );
    });
  }

  Future<QuranKhatmah> _decodeKhatmah(
    Database database,
    Map<String, Object?> row,
  ) async {
    final pageRows = await database.query(
      'quran_khatmah_pages',
      columns: ['page_number'],
      where: 'khatmah_id = ?',
      whereArgs: [row['id']],
      orderBy: 'page_number ASC',
    );
    return QuranKhatmah(
      id: row['id']! as String,
      name: row['name']! as String,
      startedAt: DateTime.parse(row['started_at']! as String).toUtc(),
      targetDate: row['target_date'] == null
          ? null
          : DateTime.parse(row['target_date']! as String).toUtc(),
      dailyGoalPages: row['daily_goal_pages'] as int?,
      completedPages: {
        for (final page in pageRows) page['page_number']! as int,
      },
      completedAt: row['completed_at'] == null
          ? null
          : DateTime.parse(row['completed_at']! as String).toUtc(),
    );
  }

  Future<void> _importLegacyAnnotations(Database database) async {
    final migrated = await database.query(
      'annotation_metadata',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [_legacyMigrationKey],
      limit: 1,
    );
    if (migrated.isNotEmpty) return;

    final storage = await SharedPreferences.getInstance();
    final encoded = storage.getString(_legacyStorageKey);
    final annotations = <QuranAnnotation>[];
    if (encoded != null) {
      try {
        final decoded = jsonDecode(encoded);
        if (decoded is List<Object?>) {
          for (final entry in decoded) {
            try {
              if (entry is! Map<Object?, Object?>) continue;
              annotations.add(
                QuranAnnotation.fromJson(
                  entry.map((key, value) => MapEntry(key.toString(), value)),
                ),
              );
            } on Object {
              // Preserve every other valid legacy record.
            }
          }
        }
      } on Object {
        // A malformed legacy payload must not block the new local store.
      }
    }
    await database.transaction((transaction) async {
      for (final annotation in annotations) {
        await transaction.insert(
          'quran_annotations',
          _toRow(annotation),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      await transaction.insert('annotation_metadata', {
        'key': _legacyMigrationKey,
        'value': DateTime.now().toUtc().toIso8601String(),
      });
    });
  }
}

Future<void> _createPersonalTables(DatabaseExecutor database) async {
  await database.execute('''
    CREATE TABLE IF NOT EXISTS quran_ayah_bookmarks (
      surah_number INTEGER NOT NULL,
      ayah_number INTEGER NOT NULL,
      title TEXT,
      created_at TEXT NOT NULL,
      PRIMARY KEY (surah_number, ayah_number)
    )
  ''');
  await database.execute('''
    CREATE TABLE IF NOT EXISTS quran_page_bookmarks (
      page_number INTEGER PRIMARY KEY CHECK(page_number BETWEEN 1 AND 604),
      surah_number INTEGER,
      ayah_number INTEGER,
      title TEXT,
      created_at TEXT NOT NULL
    )
  ''');
  await database.execute('''
    CREATE TABLE IF NOT EXISTS quran_reading_position (
      singleton INTEGER PRIMARY KEY CHECK(singleton = 1),
      page_number INTEGER NOT NULL CHECK(page_number BETWEEN 1 AND 604),
      surah_number INTEGER,
      ayah_number INTEGER,
      surah_name TEXT,
      updated_at TEXT NOT NULL
    )
  ''');
  await database.execute('''
    CREATE TABLE IF NOT EXISTS quran_khatmahs (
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
    CREATE TABLE IF NOT EXISTS quran_khatmah_pages (
      khatmah_id TEXT NOT NULL REFERENCES quran_khatmahs(id) ON DELETE CASCADE,
      page_number INTEGER NOT NULL CHECK(page_number BETWEEN 1 AND 604),
      completed_at TEXT NOT NULL,
      PRIMARY KEY (khatmah_id, page_number)
    )
  ''');
  await database.execute('''
    CREATE TABLE IF NOT EXISTS quran_range_bookmarks (
      id TEXT PRIMARY KEY,
      start_surah INTEGER NOT NULL,
      start_ayah INTEGER NOT NULL,
      end_surah INTEGER NOT NULL,
      end_ayah INTEGER NOT NULL,
      title TEXT,
      created_at TEXT NOT NULL,
      UNIQUE(start_surah, start_ayah, end_surah, end_ayah)
    )
  ''');
  await database.execute('''
    CREATE TABLE IF NOT EXISTS quran_reading_ribbon (
      singleton INTEGER PRIMARY KEY CHECK(singleton = 1),
      page_number INTEGER NOT NULL CHECK(page_number BETWEEN 1 AND 604),
      surah_number INTEGER,
      ayah_number INTEGER,
      updated_at TEXT NOT NULL
    )
  ''');
  await _createRibbonReferencesTable(database);
}

Future<void> _createRibbonReferencesTable(DatabaseExecutor database) async {
  await database.execute('''
    CREATE TABLE IF NOT EXISTS quran_ribbon_references (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL CHECK(length(trim(name)) > 0),
      color_id TEXT NOT NULL CHECK(length(trim(color_id)) > 0),
      page_number INTEGER NOT NULL CHECK(page_number BETWEEN 1 AND 604),
      surah_number INTEGER,
      ayah_number INTEGER,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      revision INTEGER NOT NULL DEFAULT 1 CHECK(revision > 0),
      CHECK((surah_number IS NULL AND ayah_number IS NULL) OR
            (surah_number IS NOT NULL AND ayah_number IS NOT NULL))
    )
  ''');
  await database.execute('''
    CREATE INDEX IF NOT EXISTS quran_ribbon_references_page_idx
    ON quran_ribbon_references(page_number, updated_at)
  ''');
}

Future<void> _migrateLegacyReadingRibbon(DatabaseExecutor database) async {
  await database.rawInsert('''
    INSERT OR IGNORE INTO quran_ribbon_references (
      id, name, color_id, page_number, surah_number, ayah_number,
      created_at, updated_at, revision
    )
    SELECT 'legacy-reading-ribbon', 'موضع القراءة', 'maabGreen',
           page_number, surah_number, ayah_number, updated_at, updated_at, 1
    FROM quran_reading_ribbon WHERE singleton = 1
  ''');
}

QuranRibbonReference _decodeRibbonReference(Map<String, Object?> row) =>
    QuranRibbonReference(
      id: row['id']! as String,
      name: row['name']! as String,
      colorId: row['color_id']! as String,
      pageNumber: row['page_number']! as int,
      ayahKey: row['surah_number'] == null
          ? null
          : AyahKey(row['surah_number']! as int, row['ayah_number']! as int),
      createdAt: DateTime.parse(row['created_at']! as String).toUtc(),
      updatedAt: DateTime.parse(row['updated_at']! as String).toUtc(),
      revision: row['revision']! as int,
    );

Future<QuranRibbonReference?> _loadRibbonReference(
  DatabaseExecutor database,
  String id,
) async {
  final rows = await database.query(
    'quran_ribbon_references',
    where: 'id = ?',
    whereArgs: [id],
    limit: 1,
  );
  return rows.isEmpty ? null : _decodeRibbonReference(rows.single);
}

void _validateRibbonLocation(int pageNumber, AyahKey? ayahKey) {
  if (pageNumber < 1 || pageNumber > 604) {
    throw ArgumentError.value(pageNumber, 'pageNumber');
  }
  if (ayahKey != null &&
      (ayahKey.surahNumber < 1 ||
          ayahKey.surahNumber > 114 ||
          ayahKey.ayahNumber < 1)) {
    throw ArgumentError.value(ayahKey, 'ayahKey');
  }
}

Future<void> _upgradePersonalTablesV4(Database database) async {
  await database.execute(
    'ALTER TABLE quran_ayah_bookmarks ADD COLUMN title TEXT',
  );
  await database.execute(
    'ALTER TABLE quran_page_bookmarks ADD COLUMN title TEXT',
  );
  await _createPersonalTables(database);
}

String? _cleanTitle(String? value) {
  final title = value?.trim();
  return title == null || title.isEmpty ? null : title;
}

Map<String, Object?> _toRow(QuranAnnotation annotation) {
  final start = annotation.granularity == QuranAnnotationGranularity.ayah
      ? annotation.ayahStart!
      : annotation.wordStart!.ayahKey;
  final end = annotation.granularity == QuranAnnotationGranularity.ayah
      ? annotation.ayahEnd!
      : annotation.wordEnd!.ayahKey;
  final first = start.compareTo(end) <= 0 ? start : end;
  final last = start.compareTo(end) <= 0 ? end : start;
  return {
    'id': annotation.id,
    'edition_id': annotation.editionId,
    'granularity': annotation.granularity.name,
    'start_identity': annotation.startIdentity,
    'end_identity': annotation.endIdentity,
    'start_surah': first.surahNumber,
    'start_ayah': first.ayahNumber,
    'end_surah': last.surahNumber,
    'end_ayah': last.ayahNumber,
    'color_id': annotation.colorId?.name,
    'highlight_opacity': annotation.highlightOpacity,
    'note': annotation.comment,
    'created_at': annotation.createdAt.toUtc().toIso8601String(),
    'updated_at': annotation.lastModifiedAt.toUtc().toIso8601String(),
  };
}

List<QuranAnnotation> _decodeRows(List<Map<String, Object?>> rows) =>
    List.unmodifiable([for (final row in rows) _decodeRow(row)]);

QuranAnnotation _decodeRow(Map<String, Object?> row) =>
    QuranAnnotation.fromJson({
      'id': row['id'],
      'edition_id': row['edition_id'],
      'granularity': row['granularity'],
      'start_identity': row['start_identity'],
      'end_identity': row['end_identity'],
      'color_id': row['color_id'],
      'highlight_opacity': row['highlight_opacity'] ?? .32,
      'comment': row['note'],
      'created_at': row['created_at'],
      'last_modified_at': row['updated_at'],
    });
