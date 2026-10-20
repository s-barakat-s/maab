import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/quran/domain/annotations/quran_annotation.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/mushaf/qpc_v4_tajweed_pack.dart';
import 'package:tasbeh/features/quran/presentation/qpc_v4_tajweed_reader.dart';

void main() {
  const transform = QpcPageTransform(
    sourceRect: Rect.fromLTWH(0, 0, 100, 200),
    destinationRect: Rect.fromLTWH(10, 20, 200, 400),
    scaleX: 2,
    scaleY: 2,
  );

  test('saved Ayah highlight maps every line without neighboring Ayahs', () {
    final annotation = _annotation(
      const AyahKey(1, 2),
      const AyahKey(1, 3),
      QuranHighlightColorId.yellow,
    );
    final firstPage = _geometry(
      1,
      const [
        QpcAyahRegion(
          key: AyahKey(1, 1),
          lineBounds: [
            QpcCanonicalRect(x: 1, y: 1, width: 8, height: 4),
          ],
        ),
        QpcAyahRegion(
          key: AyahKey(1, 2),
          lineBounds: [
            QpcCanonicalRect(x: 10, y: 20, width: 30, height: 8),
            QpcCanonicalRect(x: 4, y: 30, width: 40, height: 8),
          ],
        ),
      ],
    );
    final secondPage = _geometry(
      2,
      const [
        QpcAyahRegion(
          key: AyahKey(1, 3),
          lineBounds: [
            QpcCanonicalRect(x: 12, y: 8, width: 32, height: 8),
          ],
        ),
        QpcAyahRegion(
          key: AyahKey(1, 4),
          lineBounds: [
            QpcCanonicalRect(x: 2, y: 50, width: 20, height: 8),
          ],
        ),
      ],
    );

    final firstRects = qpcSavedAyahHighlightRects(
      annotation: annotation,
      geometry: firstPage,
      transform: transform,
    );
    final secondRects = qpcSavedAyahHighlightRects(
      annotation: annotation,
      geometry: secondPage,
      transform: transform,
    );

    expect(firstRects, hasLength(2));
    expect(firstRects.first, const Rect.fromLTWH(30, 60, 60, 16));
    expect(secondRects, [const Rect.fromLTWH(34, 36, 64, 16)]);
  });

  test('note-only annotation has no painted rectangles', () {
    final annotation = QuranAnnotation(
      id: 'note',
      editionId: qpcV4ResearchAnnotationEditionId,
      granularity: QuranAnnotationGranularity.ayah,
      startIdentity: '1:2',
      endIdentity: '1:2',
      colorId: null,
      comment: 'ملاحظة',
      createdAt: DateTime.utc(2026),
      lastModifiedAt: DateTime.utc(2026),
    );
    expect(
      qpcSavedAyahHighlightRects(
        annotation: annotation,
        geometry: _geometry(1, const []),
        transform: transform,
      ),
      isEmpty,
    );
  });
}

QuranAnnotation _annotation(
  AyahKey start,
  AyahKey end,
  QuranHighlightColorId color,
) => QuranAnnotation(
  id: 'range',
  editionId: qpcV4ResearchAnnotationEditionId,
  granularity: QuranAnnotationGranularity.ayah,
  startIdentity: start.serialize(),
  endIdentity: end.serialize(),
  colorId: color,
  createdAt: DateTime.utc(2026),
  lastModifiedAt: DateTime.utc(2026),
);

QpcPageGeometry _geometry(int page, List<QpcAyahRegion> ayahs) =>
    QpcPageGeometry(
      pageNumber: page,
      imageWidth: 100,
      imageHeight: 200,
      canonicalWidth: 100,
      canonicalHeight: 200,
      cropOrigin: Offset.zero,
      phoneNativeLayout: false,
      wordRegions: const [],
      ayahRegions: ayahs,
      visualOnlyRegions: const [],
    );
