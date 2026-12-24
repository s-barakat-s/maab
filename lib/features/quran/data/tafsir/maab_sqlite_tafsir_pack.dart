import 'dart:io';

import 'package:sqflite/sqflite.dart';
import 'package:tasbeh/features/quran/application/tafsir/quran_tafsir_provider.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/tafsir/quran_tafsir_pack.dart';
import 'package:tasbeh/features/quran/domain/translations/quran_translation.dart';

/// Maab SQLite packs. Schema 1 keeps editor footnotes inline in `text`;
/// schema 2 splits them into a `footnotes` column (never displayed).
/// Lookups use the exact AyahKey and retain no open handle between
/// requests, so deletion and activation can rename the pack files.
final class MaabSqliteTafsirPack {
  const MaabSqliteTafsirPack(this._factory, this.file);

  static const supportedSchemaVersions = {1, 2};
  final DatabaseFactory _factory;
  final File file;

  Future<Database> _open() => _factory.openDatabase(
    file.path,
    options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
  );

  Future<void> validate(QuranTafsirPackSpec spec) async {
    final db = await _open();
    try {
      final integrity = await db.rawQuery('PRAGMA integrity_check');
      if (integrity.length != 1 || integrity.single.values.single != 'ok') {
        throw const FormatException(
          'Maab tafsir SQLite integrity check failed',
        );
      }
      final version = await db.rawQuery('PRAGMA user_version');
      final identity = await db.query('pack_info');
      if (!supportedSchemaVersions.contains(spec.schemaVersion) ||
          version.single.values.single != spec.schemaVersion ||
          identity.length != 1 ||
          identity.single['resource_id'] != spec.resourceId ||
          identity.single['source_revision'] != spec.sourceRevision) {
        throw const FormatException('Maab tafsir SQLite identity mismatch');
      }
      final coverage = await db.rawQuery('''
        SELECT surah, COUNT(*) AS count, COUNT(DISTINCT ayah) AS unique_count,
          MIN(ayah) AS first, MAX(ayah) AS last,
          SUM(CASE WHEN typeof(ayah) != 'integer' OR typeof(text) != 'text'
            OR length(trim(text)) = 0 THEN 1 ELSE 0 END) AS invalid
        FROM tafsir GROUP BY surah ORDER BY surah
      ''');
      final counts = rowwadEnglishTranslation.expectedAyahCounts;
      if (coverage.length != counts.length) {
        throw const FormatException('Maab tafsir surah coverage mismatch');
      }
      for (var i = 0; i < counts.length; i++) {
        final row = coverage[i];
        if (row['surah'] != i + 1 ||
            row['count'] != counts[i] ||
            row['unique_count'] != counts[i] ||
            row['first'] != 1 ||
            row['last'] != counts[i] ||
            row['invalid'] != 0) {
          throw FormatException(
            'Maab tafsir coverage mismatch for surah ${i + 1}',
          );
        }
      }
    } finally {
      await db.close();
    }
  }

  Future<List<QuranTafsirEntry>?> getEntries(List<AyahKey> keys) async {
    final db = await _open();
    try {
      final result = <QuranTafsirEntry>[];
      for (final key in keys) {
        final rows = await db.query(
          'tafsir',
          columns: ['text'],
          where: 'surah = ? AND ayah = ?',
          whereArgs: [key.surahNumber, key.ayahNumber],
          limit: 1,
        );
        if (rows.isEmpty) return null;
        result.add(
          QuranTafsirEntry(
            key: key,
            translation: cleanTafsirPackText(rows.single['text']! as String),
          ),
        );
      }
      return List.unmodifiable(result);
    } finally {
      await db.close();
    }
  }
}

/// Cleans editor apparatus embedded in Tafsir Center pack texts.
///
/// Source packs keep the editor's footnotes inline between `¬` and `¥`
/// (manuscript variants and hadith takhrij), markdown-style `_emphasis_`
/// in al-Mukhtasar, and grouped-passage headers quoting the next ayah.
/// The installed pack file is left untouched, so the footnotes remain
/// recoverable from the source data; only the displayed text is cleaned.
/// `tool/clean_tafsir_packs.py` applies the same rules when rebuilding
/// packs with footnotes split into their own column.
String cleanTafsirPackText(String raw) {
  var text = raw;
  // Grouped header: keep only this ayah's quote, drop the next ayah's.
  text = text.replaceFirstMapped(
    RegExp(r'^\{([^}]*\(\d+\))\s[^}]*\(\d+\)\}'),
    (match) => '{${match.group(1)}}',
  );
  // Editor footnotes, innermost first in case of nesting.
  final footnote = RegExp(r'¬[^¬¥]*¥');
  while (footnote.hasMatch(text)) {
    text = text.replaceAll(footnote, '');
  }
  // Any unmatched markers are apparatus residue, never commentary.
  text = text.replaceAll('¬', '').replaceAll('¥', '');
  // Markdown emphasis underscores and underscore-only separator lines.
  text = text.replaceAllMapped(
    RegExp(r'_([^_\n]+)_'),
    (match) => match.group(1)!,
  );
  text = text.replaceAll(
    RegExp(r'^[ \t]*_{3,}[ \t]*$', multiLine: true),
    '',
  );
  text = text.replaceAll(RegExp(r'[ \t]{2,}'), ' ');
  text = text.replaceAll(RegExp(r'\n{3,}'), '\n\n');
  return text.trim();
}
