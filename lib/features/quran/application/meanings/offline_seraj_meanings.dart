import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';

@immutable
final class QuranWordMeaningEntry {
  const QuranWordMeaningEntry({
    required this.sourceText,
    required this.meaning,
  });

  final String sourceText;
  final String meaning;
}

@immutable
final class QuranWordMeaningMatch {
  const QuranWordMeaningMatch({
    required this.entry,
    required this.startWord,
    required this.endWord,
  });

  final QuranWordMeaningEntry entry;
  final int startWord;
  final int endWord;

  bool coversWord(int wordNumber) =>
      wordNumber >= startWord && wordNumber <= endWord;
}

/// Offline, checksum-verified access to QuranEnc `arabic_seraj` V1.0.0.
///
/// The source contains ayah-level lines rather than word indexes. A line is
/// accepted only when its normalized word or phrase has exactly one contiguous
/// occurrence in the ayah. Repeated occurrences are intentionally rejected so
/// the UI never guesses which word the source intended.
final class OfflineSerajMeaningsRepository {
  OfflineSerajMeaningsRepository._();

  static final instance = OfflineSerajMeaningsRepository._();

  static const sourceAttribution =
      'السراج في بيان غريب القرآن · QuranEnc.com · V1.0.0';
  static const _assetRoot = 'quran_research/quranenc_arabic_seraj';
  static const _databaseAsset = '$_assetRoot/arabic_seraj.sqlite';
  static const _manifestAsset =
      '$_assetRoot/quranenc_arabic_seraj_manifest.json';
  static const _maximumCachedAyahs = 80;

  Future<Database>? _opening;
  final LinkedHashMap<String, List<QuranWordMeaningEntry>> _ayahCache =
      LinkedHashMap();

  Future<List<QuranWordMeaningMatch>> resolveAyah(QuranAyah ayah) async {
    final entries = await _entriesForAyah(
      ayah.key.surahNumber,
      ayah.key.ayahNumber,
    );
    return matchEntries(entries, splitAyahWords(ayah.textUthmani));
  }

  static List<String> splitAyahWords(String text) => text
      .trim()
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .toList(growable: false);

  @visibleForTesting
  static List<QuranWordMeaningMatch> matchEntries(
    List<QuranWordMeaningEntry> entries,
    List<String> ayahWords,
  ) {
    final normalizedAyah = ayahWords.map(_normalize).toList(growable: false);
    final candidates = <QuranWordMeaningMatch>[];
    for (final entry in entries) {
      final phrase = splitAyahWords(entry.sourceText)
          .map(_normalize)
          .where((word) => word.isNotEmpty)
          .toList(growable: false);
      if (phrase.isEmpty || phrase.length > normalizedAyah.length) continue;

      final starts = <int>[];
      for (
        var start = 0;
        start + phrase.length <= normalizedAyah.length;
        start++
      ) {
        var equal = true;
        for (var index = 0; index < phrase.length; index++) {
          if (normalizedAyah[start + index] != phrase[index]) {
            equal = false;
            break;
          }
        }
        if (equal) starts.add(start);
      }

      // Without a source word index, repeated occurrences are ambiguous.
      if (starts.length != 1) continue;
      final startWord = starts.single + 1;
      candidates.add(
        QuranWordMeaningMatch(
          entry: entry,
          startWord: startWord,
          endWord: startWord + phrase.length - 1,
        ),
      );
    }
    final conflicting = <int>{};
    for (var first = 0; first < candidates.length; first++) {
      for (var second = first + 1; second < candidates.length; second++) {
        final a = candidates[first];
        final b = candidates[second];
        if (a.startWord <= b.endWord && b.startWord <= a.endWord) {
          conflicting
            ..add(first)
            ..add(second);
        }
      }
    }
    return List.unmodifiable([
      for (var index = 0; index < candidates.length; index++)
        if (!conflicting.contains(index)) candidates[index],
    ]);
  }

  static String _normalize(String input) {
    // Uthmani hamza seats: tatweel + hamza above/below stands for ؤ / ئ.
    input = input
        .replaceAll('\u0640\u0654', '\u0648')
        .replaceAll('\u0640\u0655', '\u064A');
    final buffer = StringBuffer();
    for (final rune in input.runes) {
      // Strip tashkeel, tatweel and Quranic pause marks.
      if ((rune >= 0x064B && rune <= 0x065F) ||
          rune == 0x0640 ||
          (rune >= 0x06D6 && rune <= 0x06ED)) {
        continue;
      }
      buffer.writeCharCode(switch (rune) {
        0x0622 || 0x0623 || 0x0625 || 0x0670 || 0x0671 => 0x0627,
        0x0629 => 0x0647,
        0x0649 || 0x0626 => 0x064A,
        0x0624 || 0x0674 => 0x0648,
        _ => rune,
      });
    }
    return buffer.toString().trim();
  }

  Future<List<QuranWordMeaningEntry>> _entriesForAyah(
    int surah,
    int ayah,
  ) async {
    final key = '$surah:$ayah';
    final cached = _ayahCache.remove(key);
    if (cached != null) {
      _ayahCache[key] = cached;
      return cached;
    }
    final database = await _open();
    final rows = await database.query(
      'translations',
      columns: ['translation'],
      where: 'sura = ? AND aya = ?',
      whereArgs: [surah, ayah],
      limit: 1,
    );
    final source = rows.isEmpty
        ? ''
        : (rows.first['translation'] as String? ?? '');
    final entries = List<QuranWordMeaningEntry>.unmodifiable(
      _parseEntries(source),
    );
    _ayahCache[key] = entries;
    while (_ayahCache.length > _maximumCachedAyahs) {
      _ayahCache.remove(_ayahCache.keys.first);
    }
    return entries;
  }

  static Iterable<QuranWordMeaningEntry> _parseEntries(String source) sync* {
    for (final line in source.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      final colon = trimmed.indexOf(':');
      if (colon <= 0) continue;
      final sourceText = trimmed.substring(0, colon).trim();
      final meaning = trimmed.substring(colon + 1).trim();
      if (sourceText.isEmpty || meaning.isEmpty) continue;
      yield QuranWordMeaningEntry(
        sourceText: sourceText,
        meaning: meaning,
      );
    }
  }

  Future<Database> _open() => _opening ??= () async {
    final manifest =
        jsonDecode(await rootBundle.loadString(_manifestAsset))
            as Map<String, dynamic>;
    final expectedSha = manifest['source_sha256'] as String?;
    final data = await rootBundle.load(_databaseAsset);
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    if (expectedSha == null || sha256.convert(bytes).toString() != expectedSha) {
      throw const FormatException('Seraj database checksum mismatch');
    }
    final databasePath = p.join(
      await getDatabasesPath(),
      'arabic_seraj_v1.db',
    );
    final file = File(databasePath);
    if (!await file.exists() || await file.length() != bytes.length) {
      await file.writeAsBytes(bytes, flush: true);
    }
    return openDatabase(databasePath, readOnly: true, singleInstance: true);
  }();
}
