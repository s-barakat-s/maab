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

  bool _overlaps(QuranWordMeaningMatch other) =>
      startWord <= other.endWord && other.startWord <= endWord;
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
    return matchEntries(
      entries,
      splitAyahWords(ayah.textUthmani).where(isAyahWord).toList(),
    );
  }

  /// Whether a piece of the ayah text is a word. The quarter mark and the sajdah
  /// mark stand between the words but are never counted as one, neither here nor
  /// in the page geometry.
  static bool isAyahWord(String word) => _normalize(word).isNotEmpty;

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
    final candidates = <QuranWordMeaningMatch>[];
    final unmatched = <QuranWordMeaningEntry>[];
    for (final entry in entries) {
      final starts = _occurrences(entry, ayahWords, _normalize);
      // Without a source word index, repeated occurrences are ambiguous.
      if (starts.isEmpty) unmatched.add(entry);
      if (starts.length == 1) candidates.add(_match(entry, starts.single));
    }
    // The source writes modern spelling (تَلَهَّى، آيَةً، سَيِّئَات) where the
    // mushaf writes its own (تَلَهَّىٰ، ءَايَةٗ، سَيِّـَٔات). What the two share is
    // compared then, still only for a single occurrence, and never over a word
    // that already has its meaning.
    for (final entry in unmatched) {
      for (final spelling in const [_sharedSpelling, _consonants]) {
        final starts = _occurrences(entry, ayahWords, spelling);
        if (starts.isEmpty) continue;
        if (starts.length == 1) {
          final match = _match(entry, starts.single);
          if (!candidates.any(match._overlaps)) candidates.add(match);
        }
        break;
      }
    }
    final conflicting = <int>{};
    for (var first = 0; first < candidates.length; first++) {
      for (var second = first + 1; second < candidates.length; second++) {
        final a = candidates[first];
        final b = candidates[second];
        if (a._overlaps(b)) {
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

  /// Every start of the entry's phrase in the ayah, compared in one spelling.
  static List<int> _occurrences(
    QuranWordMeaningEntry entry,
    List<String> ayahWords,
    String Function(String) spelling,
  ) {
    final phrase = splitAyahWords(
      entry.sourceText.replaceAll('...', ' '),
    ).where(isAyahWord).map(spelling).toList(growable: false);
    // A word that spells to nothing could stand for any other.
    if (phrase.isEmpty || phrase.contains('')) return const [];
    final ayah = ayahWords.map(spelling).toList(growable: false);
    return [
      for (var start = 0; start + phrase.length <= ayah.length; start++)
        if (listEquals(ayah.sublist(start, start + phrase.length), phrase))
          start,
    ];
  }

  static QuranWordMeaningMatch _match(QuranWordMeaningEntry entry, int start) =>
      QuranWordMeaningMatch(
        entry: entry,
        startWord: start + 1,
        endWord:
            start +
            splitAyahWords(
              entry.sourceText.replaceAll('...', ' '),
            ).where(isAyahWord).length,
      );

  static final _alefs = RegExp('[\u0621\u0627]');
  static final _longVowels = RegExp('[\u0648\u064A]');

  /// Without the alefs and hamzas, which the two spellings place differently.
  static String _sharedSpelling(String word) =>
      _normalize(_smallLetters(word)).replaceAll(_alefs, '');

  /// The consonants alone.
  static String _consonants(String word) =>
      _sharedSpelling(word).replaceAll(_longVowels, '');

  /// The small waw and yeh of the mushaf are letters of the word.
  static String _smallLetters(String word) => word
      .replaceAll('\u06E5', '\u0648')
      .replaceAll('\u06E6', '\u064A')
      .replaceAll('\u06E7', '\u064A');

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
