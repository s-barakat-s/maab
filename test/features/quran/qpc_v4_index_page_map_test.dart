import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/quran/application/navigation/qpc_v4_index_page_map.g.dart';
import 'package:tasbeh/features/quran/application/navigation/quran_navigation_service.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/mushaf/mushaf_models.dart';
import 'package:tasbeh/features/quran/domain/mushaf/qpc_v4_tajweed_pack.dart';
import 'package:tasbeh/features/quran/domain/mushaf/resource_provenance.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'package:tasbeh/features/quran/application/mushaf/qpc_v4_tajweed_pack_source.dart';

void main() {
  test('runtime index map performs no geometry reads', () async {
    final geometry = _NoGeometryReads();
    final service = QpcV4QuranNavigationService(
      quranRepository: _UnusedRepository(),
      geometrySource: geometry,
      edition: _edition,
    );

    final stopwatch = Stopwatch()..start();
    final pages = await service.loadAyahPageIndex();
    stopwatch.stop();
    // Kept visible in expanded test output as a repeatable host-side diagnostic.
    // ignore: avoid_print
    print('QPC compact index load: ${stopwatch.elapsedMicroseconds} us');

    expect(pages, same(qpcV4IndexPageByAyah));
    expect(pages.length, 313);
    expect(geometry.readCount, 0);
  });

  test('Surah selection resolves from verified map without I/O', () async {
    final geometry = _NoGeometryReads();
    final service = QpcV4QuranNavigationService(
      quranRepository: _UnusedRepository(),
      geometrySource: geometry,
      edition: _edition,
    );

    final target = await service.resolveSurahStart(2);

    expect(target?.ayahKey, const AyahKey(2, 1));
    expect(
      target?.pageKey.pageNumber,
      qpcV4IndexPageByAyah[const AyahKey(2, 1)],
    );
    expect(geometry.readCount, 0);
    expect(await service.resolveSurahStart(115), isNull);
  });

  test('all 114/30/60/240 canonical starts match QPC geometry', () {
    final core =
        jsonDecode(
              File(
                'quran_resources/qpc_research_core/quran_core_source.json',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>;
    final groups = <String, List<AyahKey>>{
      'surahs': [
        for (final item in core['surahs'] as List<dynamic>)
          AyahKey((item as Map<String, dynamic>)['number'] as int, 1),
      ],
      'juzs': _boundaries(core, 'juz_boundaries'),
      'hizbs': _boundaries(core, 'hizb_boundaries'),
      'rubs': _boundaries(core, 'rub_el_hizb_boundaries'),
    };
    expect((
      surahs: groups['surahs']!.length,
      juzs: groups['juzs']!.length,
      hizbs: groups['hizbs']!.length,
      rubs: groups['rubs']!.length,
    ), qpcV4IndexBoundaryCounts);

    final actualPages = <AyahKey, int>{};
    final files = Directory('quran_resources/qpc_v4_tajweed_pack/geometry')
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('.json.gz'))
        .toList();
    expect(files, hasLength(604));
    for (final file in files) {
      final decoded =
          jsonDecode(utf8.decode(gzip.decode(file.readAsBytesSync())))
              as Map<String, dynamic>;
      expect(decoded['render_fingerprint'], qpcV4IndexRenderFingerprint);
      final page = decoded['page'] as int;
      for (final raw in decoded['ayah_regions'] as List<dynamic>) {
        final region = raw as Map<String, dynamic>;
        actualPages[AyahKey.parse(region['ayah_key'] as String)] = page;
      }
    }
    expect(actualPages, hasLength(6236));

    for (final entry in groups.entries) {
      for (final key in entry.value) {
        expect(
          qpcV4IndexPageByAyah[key],
          actualPages[key],
          reason: '${entry.key} start $key',
        );
      }
    }
  });
}

List<AyahKey> _boundaries(Map<String, dynamic> core, String key) => [
  for (final item in core[key] as List<dynamic>)
    AyahKey(
      (item as Map<String, dynamic>)['surah_number'] as int,
      item['ayah_number'] as int,
    ),
];

final class _NoGeometryReads extends Fake
    implements QpcV4TajweedGeometrySource {
  int readCount = 0;

  @override
  Future<QpcPageGeometry> loadPageGeometry(int pageNumber) {
    readCount++;
    throw StateError('Runtime index must not read page geometry');
  }
}

final class _UnusedRepository extends Fake implements QuranRepository {}

final _edition = MushafEdition(
  id: MushafEditionId('qpc-v4-index-test'),
  displayName: 'QPC V4 index test',
  internalName: 'qpc-v4-index-test',
  riwayahId: RiwayahId.hafsAnAsim,
  editionVersion: qpcV4IndexRenderFingerprint,
  pageCount: 604,
  nominalLinesPerPage: 15,
  renderStrategy: MushafRenderStrategy.pageAsset,
  layoutResourceId: 'qpc-v4-test-layout',
  scriptResourceId: 'qpc-v4-test-script',
  provenance: QuranResourceProvenance(
    resourceId: 'qpc-v4-index-test',
    resourceType: QuranResourceType.mushafLayout,
    provider: 'MAAB test fixture',
    sourceReference: 'local verified geometry',
    version: qpcV4IndexRenderFingerprint,
    acquiredAt: DateTime.utc(2026, 11, 13),
    sourceChecksum:
        'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
    licenseReference: 'test fixture',
    commercialUseStatus: CommercialUseStatus.unknown,
    redistributionStatus: RedistributionStatus.unknown,
    attribution: 'No additional Quran content',
    productionApprovalStatus: ProductionApprovalStatus.researchOnly,
    compatibility: ResourceCompatibility(riwayahIds: {'hafs-an-asim'}),
  ),
);
