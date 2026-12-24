import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tasbeh/features/quran/application/meanings/offline_seraj_meanings.dart';

void main() {
  group('Offline Seraj word matching', () {
    test('matches one uniquely located Uthmani word', () {
      const entry = QuranWordMeaningEntry(
        sourceText: 'سِنَةٌ',
        meaning: 'نُعَاسٌ.',
      );

      final matches = OfflineSerajMeaningsRepository.matchEntries(
        const [entry],
        OfflineSerajMeaningsRepository.splitAyahWords(
          'لَا تَأْخُذُهُ سِنَةٌ وَلَا نَوْمٌ',
        ),
      );

      expect(matches, hasLength(1));
      expect(matches.single.startWord, 3);
      expect(matches.single.endWord, 3);
      expect(matches.single.entry.meaning, 'نُعَاسٌ.');
    });

    test('keeps a phrase attached to its exact contiguous span', () {
      const entry = QuranWordMeaningEntry(
        sourceText: 'الْحَيُّ الْقَيُّومُ',
        meaning: 'الكامل الحياة القائم بنفسه.',
      );

      final matches = OfflineSerajMeaningsRepository.matchEntries(
        const [entry],
        OfflineSerajMeaningsRepository.splitAyahWords(
          'اللَّهُ لَا إِلَهَ إِلَّا هُوَ الْحَيُّ الْقَيُّومُ',
        ),
      );

      expect(matches, hasLength(1));
      expect(matches.single.startWord, 6);
      expect(matches.single.endWord, 7);
      expect(matches.single.coversWord(6), isTrue);
      expect(matches.single.coversWord(7), isTrue);
      expect(matches.single.coversWord(5), isFalse);
      expect(matches.single.entry.sourceText, 'الْحَيُّ الْقَيُّومُ');
      expect(matches.single.entry.meaning, 'الكامل الحياة القائم بنفسه.');
    });

    test('the quarter and sajdah marks are not words', () {
      expect(OfflineSerajMeaningsRepository.isAyahWord('\u06DE'), isFalse);
      expect(OfflineSerajMeaningsRepository.isAyahWord('\u06E9'), isFalse);
      expect(OfflineSerajMeaningsRepository.isAyahWord('وَٱضْرِبْ'), isTrue);
    });

    test('finds a modern spelling in the mushaf spelling', () {
      final matches = OfflineSerajMeaningsRepository.matchEntries(
        const [
          QuranWordMeaningEntry(sourceText: 'آيَةً', meaning: 'عَلَامَةً.'),
        ],
        const ['ٱجْعَل', 'لِّىٓ', 'ءَايَةً'],
      );

      expect(matches.single.startWord, 3);
    });

    test('a looser spelling never takes a repeated or taken word', () {
      final repeated = OfflineSerajMeaningsRepository.matchEntries(
        const [
          QuranWordMeaningEntry(sourceText: 'آيَةً', meaning: 'عَلَامَةً.'),
        ],
        const ['ءَايَةً', 'لَّهُمْ', 'ءَايَةً'],
      );
      expect(repeated, isEmpty);

      final taken = OfflineSerajMeaningsRepository.matchEntries(
        const [
          QuranWordMeaningEntry(sourceText: 'قَالَ', meaning: 'الأول'),
          QuranWordMeaningEntry(sourceText: 'قَوْل', meaning: 'الثاني'),
        ],
        const ['قَالَ', 'رَبِّ'],
      );
      expect(taken.single.entry.meaning, 'الأول');
    });

    test('rejects repeated occurrences instead of guessing', () {
      const entry = QuranWordMeaningEntry(
        sourceText: 'اللَّهُ',
        meaning: 'لفظ الجلالة.',
      );

      final matches = OfflineSerajMeaningsRepository.matchEntries(
        const [entry],
        OfflineSerajMeaningsRepository.splitAyahWords('اللَّهُ اللَّهُ'),
      );

      expect(matches, isEmpty);
    });

    test('rejects every entry participating in an overlapping span', () {
      const phrase = QuranWordMeaningEntry(
        sourceText: 'الْحَيُّ الْقَيُّومُ',
        meaning: 'معنى العبارة.',
      );
      const nestedWord = QuranWordMeaningEntry(
        sourceText: 'الْقَيُّومُ',
        meaning: 'معنى الكلمة.',
      );

      final matches = OfflineSerajMeaningsRepository.matchEntries(
        const [phrase, nestedWord],
        OfflineSerajMeaningsRepository.splitAyahWords(
          'اللَّهُ لَا إِلَهَ إِلَّا هُوَ الْحَيُّ الْقَيُّومُ',
        ),
      );

      expect(matches, isEmpty);
    });

    test('normalizes dagger alef without changing either original text', () {
      const sourceText = 'الْعَالَمِينَ';
      const ayahText = 'ٱلۡحَمۡدُ لِلَّهِ رَبِّ ٱلۡعَٰلَمِينَ';
      const meaning = 'كُلِّ مَنْ سِوَى اللهِ تَعَالَى.';
      const entry = QuranWordMeaningEntry(
        sourceText: sourceText,
        meaning: meaning,
      );

      final matches = OfflineSerajMeaningsRepository.matchEntries(
        const [entry],
        OfflineSerajMeaningsRepository.splitAyahWords(ayahText),
      );

      expect(matches, hasLength(1));
      expect(matches.single.startWord, 4);
      expect(matches.single.endWord, 4);
      expect(entry.sourceText, sourceText);
      expect(entry.meaning, meaning);
      expect(ayahText, 'ٱلۡحَمۡدُ لِلَّهِ رَبِّ ٱلۡعَٰلَمِينَ');
    });

    test('leaves words without a verified source meaning ineligible', () {
      const entry = QuranWordMeaningEntry(
        sourceText: 'سِنَةٌ',
        meaning: 'نُعَاسٌ.',
      );

      final matches = OfflineSerajMeaningsRepository.matchEntries(
        const [entry],
        OfflineSerajMeaningsRepository.splitAyahWords(
          'لَا تَأْخُذُهُ سِنَةٌ وَلَا نَوْمٌ',
        ),
      );

      expect(matches, hasLength(1));
      expect(matches.single.coversWord(1), isFalse);
      expect(matches.single.coversWord(2), isFalse);
      expect(matches.single.coversWord(3), isTrue);
      expect(matches.single.coversWord(4), isFalse);
      expect(matches.single.coversWord(5), isFalse);
    });

    test('does not match an entry against text from a different ayah', () {
      const entryFromPreviousAyah = QuranWordMeaningEntry(
        sourceText: 'الرَّحِيمِ',
        meaning: 'الَّذِي يَرْحَمُ المُؤمِنِينَ.',
      );

      final matches = OfflineSerajMeaningsRepository.matchEntries(
        const [entryFromPreviousAyah],
        OfflineSerajMeaningsRepository.splitAyahWords(
          'مَٰلِكِ يَوْمِ ٱلدِّينِ',
        ),
      );

      expect(matches, isEmpty);
    });
  });

  test('bundled QuranEnc database matches the approved manifest counts', () async {
    final resourceRoot = Directory(
      'quran_resources/quranenc_arabic_seraj',
    );
    final manifest = jsonDecode(
      await File(
        '${resourceRoot.path}/quranenc_arabic_seraj_manifest.json',
      ).readAsString(),
    ) as Map<String, dynamic>;
    final databaseFile = File(
      '${resourceRoot.path}/source/arabic_seraj.sqlite',
    );
    final bytes = await databaseFile.readAsBytes();

    expect(bytes, hasLength(720896));
    expect(sha256.convert(bytes).toString(), manifest['source_sha256']);

    sqfliteFfiInit();
    final database = await databaseFactoryFfi.openDatabase(
      databaseFile.absolute.path,
      options: OpenDatabaseOptions(readOnly: true),
    );
    addTearDown(database.close);
    final rows = await database.query('translations', columns: ['translation']);
    final populated = rows
        .map((row) => (row['translation'] as String? ?? '').trim())
        .where((text) => text.isNotEmpty)
        .toList(growable: false);
    final entryCount = populated.fold<int>(
      0,
      (count, text) =>
          count +
          text
              .split('\n')
              .where((line) => line.trim().contains(':'))
              .length,
    );

    expect(rows, hasLength(manifest['ayah_count'] as int));
    expect(populated, hasLength(manifest['nonempty_ayah_count'] as int));
    expect(entryCount, manifest['entry_line_count']);
  });
}
