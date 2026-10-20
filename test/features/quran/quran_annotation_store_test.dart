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

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    root = await Directory.systemTemp.createTemp('maab-annotations-');
    store = _store(root);
  });

  tearDown(() async {
    await store.close();
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('persists note-only, highlight-only, and combined Ayah states', () async {
    await store.applyChanges(
      upserts: [
        _annotation(const AyahKey(1, 5), note: 'تأمل خاص'),
        _annotation(
          const AyahKey(2, 255),
          color: QuranHighlightColorId.blue,
        ),
        _annotation(
          const AyahKey(114, 6),
          color: QuranHighlightColorId.green,
          note: 'دعاء',
        ),
      ],
    );

    final values = await store.load();
    expect(values, hasLength(3));
    expect(values[0].hasNote, isTrue);
    expect(values[0].hasHighlight, isFalse);
    expect(values[1].colorId, QuranHighlightColorId.blue);
    expect(values[1].hasNote, isFalse);
    expect(values[2].comment, 'دعاء');
    expect(values[2].colorId, QuranHighlightColorId.green);
  });

  test('removes note and highlight independently and changes color', () async {
    final original = _annotation(
      const AyahKey(2, 255),
      color: QuranHighlightColorId.yellow,
      note: 'لا تحذفني',
    );
    await store.upsert(original);

    await store.upsert(
      original.copyWith(
        colorId: QuranHighlightColorId.pink,
        lastModifiedAt: DateTime.utc(2026, 2),
      ),
    );
    var saved = await store.loadExactAyah(const AyahKey(2, 255));
    expect(saved!.colorId, QuranHighlightColorId.pink);
    expect(saved.comment, 'لا تحذفني');

    await store.upsert(
      saved.copyWith(clearColor: true, lastModifiedAt: DateTime.utc(2026, 3)),
    );
    saved = await store.loadExactAyah(const AyahKey(2, 255));
    expect(saved!.hasHighlight, isFalse);
    expect(saved.comment, 'لا تحذفني');

    final highlightOnly = saved.copyWith(
      colorId: QuranHighlightColorId.yellow,
      clearComment: true,
      lastModifiedAt: DateTime.utc(2026, 4),
    );
    await store.upsert(highlightOnly);
    saved = await store.loadExactAyah(const AyahKey(2, 255));
    expect(saved!.colorId, QuranHighlightColorId.yellow);
    expect(saved.hasNote, isFalse);
  });

  test('restores exact identities after reopening and range lookup is scoped', () async {
    await store.applyChanges(
      upserts: [
        _annotation(const AyahKey(1, 5), note: 'one'),
        _annotation(const AyahKey(2, 255), note: 'two'),
        _annotation(const AyahKey(114, 6), note: 'three'),
      ],
    );
    await store.close();
    store = _store(root);

    final restored = await store.loadExactAyah(const AyahKey(2, 255));
    expect(restored!.ayahStart, const AyahKey(2, 255));
    expect(restored.ayahEnd, const AyahKey(2, 255));
    expect(restored.comment, 'two');

    final pageRange = await store.loadForAyahRange(
      const AyahKey(2, 250),
      const AyahKey(2, 260),
    );
    expect(pageRange.map((value) => value.ayahStart), [const AyahKey(2, 255)]);
  });
}

QuranAnnotationStore _store(Directory root) => QuranAnnotationStore(
  rootProvider: () async => root,
  databaseFactory: databaseFactoryFfi,
);

QuranAnnotation _annotation(
  AyahKey key, {
  QuranHighlightColorId? color,
  String? note,
}) => QuranAnnotation(
  id: 'ayah-${key.serialize()}',
  editionId: qpcV4ResearchAnnotationEditionId,
  granularity: QuranAnnotationGranularity.ayah,
  startIdentity: key.serialize(),
  endIdentity: key.serialize(),
  colorId: color,
  comment: note,
  createdAt: DateTime.utc(2026),
  lastModifiedAt: DateTime.utc(2026),
);
