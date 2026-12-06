import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/quran/application/navigation/qpc_v4_index_page_map.g.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/mushaf/mushaf_models.dart';
import 'package:tasbeh/features/quran/domain/mushaf/resource_provenance.dart';
import 'package:tasbeh/features/quran/domain/personal/quran_personal_models.dart';
import 'package:tasbeh/features/quran/presentation/dev_research_quran_entry.dart';

void main() {
  test(
    'saved reader position preserves its canonical page and Ayah directly',
    () {
      final position = QuranReadingPosition(
        pageNumber: 42,
        ayahKey: const AyahKey(2, 253),
        surahName: 'البقرة',
        updatedAt: DateTime.utc(2026, 12, 6),
      );

      final target = quranTargetForSavedPosition(position, _edition);

      expect(target?.pageKey, MushafPageKey(_edition.id, 42));
      expect(target?.ayahKey, const AyahKey(2, 253));
    },
  );

  test(
    'legacy or invalid saved positions still require verified resolution',
    () {
      expect(
        quranTargetForSavedPosition(
          QuranReadingPosition(
            pageNumber: 42,
            updatedAt: DateTime.utc(2026, 12, 6),
          ),
          _edition,
        ),
        isNull,
      );
      expect(
        quranTargetForSavedPosition(
          QuranReadingPosition(
            pageNumber: 605,
            ayahKey: const AyahKey(2, 253),
            updatedAt: DateTime.utc(2026, 12, 6),
          ),
          _edition,
        ),
        isNull,
      );
    },
  );
}

final _edition = MushafEdition(
  id: MushafEditionId('qpc-startup-target-test'),
  displayName: 'QPC startup target test',
  internalName: 'qpc-startup-target-test',
  riwayahId: RiwayahId.hafsAnAsim,
  editionVersion: qpcV4IndexRenderFingerprint,
  pageCount: 604,
  nominalLinesPerPage: 15,
  renderStrategy: MushafRenderStrategy.pageAsset,
  layoutResourceId: 'test-layout',
  scriptResourceId: 'test-script',
  provenance: QuranResourceProvenance(
    resourceId: 'qpc-startup-target-test',
    resourceType: QuranResourceType.mushafLayout,
    provider: 'MAAB tests',
    sourceReference: 'synthetic',
    version: '1',
    acquiredAt: DateTime.utc(2026, 12, 6),
    sourceChecksum:
        'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
    licenseReference: 'test only',
    commercialUseStatus: CommercialUseStatus.unknown,
    redistributionStatus: RedistributionStatus.unknown,
    attribution: 'No additional Quran content',
    productionApprovalStatus: ProductionApprovalStatus.researchOnly,
    compatibility: ResourceCompatibility(riwayahIds: {'hafs-an-asim'}),
  ),
);
