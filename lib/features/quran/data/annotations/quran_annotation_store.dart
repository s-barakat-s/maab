import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:tasbeh/features/quran/domain/annotations/quran_annotation.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';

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
        version: 1,
        singleInstance: true,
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
    final existing = Sqflite.firstIntValue(
      await database.rawQuery(
        'SELECT COUNT(*) FROM quran_annotations WHERE edition_id = ?',
        [qpcV4ResearchAnnotationEditionId],
      ),
    ) ?? 0;
    final idExists = Sqflite.firstIntValue(
      await database.rawQuery(
        'SELECT COUNT(*) FROM quran_annotations WHERE id = ?',
        [annotation.id],
      ),
    ) ?? 0;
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
      for (final annotation in annotations.where((value) => value.isMeaningful)) {
        await transaction.insert('quran_annotations', _toRow(annotation));
      }
    });
  }

  Future<void> close() async {
    final future = _databaseFuture;
    _databaseFuture = null;
    if (future != null) await (await future).close();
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
    'note': annotation.comment,
    'created_at': annotation.createdAt.toUtc().toIso8601String(),
    'updated_at': annotation.lastModifiedAt.toUtc().toIso8601String(),
  };
}

List<QuranAnnotation> _decodeRows(List<Map<String, Object?>> rows) =>
    List.unmodifiable([for (final row in rows) _decodeRow(row)]);

QuranAnnotation _decodeRow(Map<String, Object?> row) => QuranAnnotation.fromJson({
  'id': row['id'],
  'edition_id': row['edition_id'],
  'granularity': row['granularity'],
  'start_identity': row['start_identity'],
  'end_identity': row['end_identity'],
  'color_id': row['color_id'],
  'comment': row['note'],
  'created_at': row['created_at'],
  'last_modified_at': row['updated_at'],
});
