import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tasbeh/features/quran/application/mushaf/qpc_v4_reflow_source.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';

const _proofAssetRoot = 'quran_research/qpc_v4_reflow';

final class QpcV4ReflowProofFonts {
  QpcV4ReflowProofFonts._();

  static Future<void>? _loadFuture;

  static Future<void> load() {
    if (kReleaseMode) {
      throw StateError('The QPC V4 reflow proof is unavailable in Release.');
    }
    return _loadFuture ??= Future.wait<void>([
      _loadPageFont(1),
      _loadPageFont(42),
    ]);
  }

  static Future<void> _loadPageFont(int pageNumber) async {
    final loader = FontLoader(qpcV4PageFontFamily(pageNumber));
    loader.addFont(rootBundle.load('$_proofAssetRoot/fonts/p$pageNumber.ttf'));
    await loader.load();
  }
}

final List<QpcV4GlyphAyah> qpcV4ReflowProofAyahs = [
  _proofAyah(1, 4, 1, const [
    [64590],
    [64591],
    [64592],
    [64593],
  ]),
  _proofAyah(1, 6, 1, const [
    [64599],
    [64600],
    [64601],
    [64602],
  ]),
  _proofAyah(1, 7, 1, const [
    [64603],
    [64604],
    [64605],
    [64606],
    [64607],
    [64608],
    [64609],
    [64610],
    [64611],
    [64612],
  ]),
  _proofAyah(2, 255, 42, const [
    [64659],
    [64660],
    [64661],
    [64662],
    [64663],
    [64664],
    [64665, 64666],
    [64667],
    [64668],
    [64669],
    [64670],
    [64671, 64672],
    [64673],
    [64674],
    [64675],
    [64676],
    [64677],
    [64678],
    [64679, 64680],
    [64681],
    [64682],
    [64683],
    [64684],
    [64685],
    [64686],
    [64687, 64688],
    [64689],
    [64690],
    [64691],
    [64692],
    [64693],
    [64694, 64695],
    [64696],
    [64697],
    [64698],
    [64699],
    [64700],
    [64701],
    [64702],
    [64703, 64704],
    [64705],
    [64706],
    [64707],
    [64708, 64709],
    [64710],
    [64711],
    [64712, 64713],
    [64714],
    [64715],
    [64716],
    [64717],
  ]),
];

QpcV4GlyphAyah _proofAyah(
  int surah,
  int ayah,
  int page,
  List<List<int>> glyphs,
) {
  final key = AyahKey(surah, ayah);
  return QpcV4GlyphAyah(
    key: key,
    words: List.generate(
      glyphs.length,
      (index) => QpcV4GlyphWord(
        key: WordKey.fromAyah(key, index + 1),
        pageNumber: page,
        codePoints: glyphs[index],
        isAyahMarker: index == glyphs.length - 1,
      ),
      growable: false,
    ),
  );
}
