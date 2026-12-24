import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:tasbeh/features/quran/application/mushaf/qpc_v4_tajweed_pack_source.dart';
import 'package:tasbeh/features/quran/application/quran_build_mode.dart';
import 'package:tasbeh/features/quran/application/quran_performance_trace.dart';
import 'package:tasbeh/features/quran/application/tafsir/quran_tafsir_provider.dart';
import 'package:tasbeh/features/quran/application/text/quran_copy_text_provider.dart';
import 'package:tasbeh/features/quran/application/translation/quran_translation_controller.dart';
import 'package:tasbeh/features/quran/application/navigation/quran_navigation_service.dart';
import 'package:tasbeh/features/quran/application/navigation/qpc_v4_index_page_map.g.dart';
import 'package:tasbeh/features/quran/application/quran_runtime_owner.dart';
import 'package:tasbeh/features/quran/application/quran_runtime_preparation.dart';
import 'package:tasbeh/features/quran/data/quran_core_store.dart';
import 'package:tasbeh/features/quran/data/translations/quran_translation_store.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/mushaf/qpc_v4_tajweed_pack.dart';
import 'package:tasbeh/features/quran/domain/mushaf/mushaf_models.dart';
import 'package:tasbeh/features/quran/domain/mushaf/resource_provenance.dart';
import 'package:tasbeh/features/quran/domain/navigation/quran_navigation.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'package:tasbeh/features/quran/domain/search/quran_search.dart';
import 'package:tasbeh/features/quran/domain/translations/quran_translation.dart';

const _researchCoreAssetRoot = 'quran_research/qpc_research_core';
const _researchCoreManifestAsset =
    '$_researchCoreAssetRoot/quran_core_manifest.json';
const _researchCoreDatabaseAsset = '$_researchCoreAssetRoot/quran_core.db';

/// RESEARCH ONLY — never opens the unapproved QPC pack in release mode.
final class DevResearchQpcV4Runtime {
  const DevResearchQpcV4Runtime._({
    required this.source,
    required this.manifest,
    required this.repository,
    required this.copyTextProvider,
    required this.tafsirProvider,
    required this.translationController,
    required this.navigation,
    required this.searchRepository,
    required QuranCoreStore coreStore,
  }) : _coreStore = coreStore;

  final QpcV4TajweedPackSource source;
  final QpcV4TajweedManifest manifest;
  final QuranRepository repository;
  final QuranCopyTextProvider copyTextProvider;
  final QuranTafsirProvider tafsirProvider;
  final QuranTranslationController translationController;
  final QuranNavigation navigation;
  final QuranSearchRepository searchRepository;
  final QuranCoreStore _coreStore;

  static Future<DevResearchQpcV4Runtime> open({
    AssetBundle? assetBundle,
    Directory? projectRoot,
  }) async {
    if (kReleaseMode && !isPrivateQuranQaBuild) {
      throw StateError(
        'Research-only QPC runtime is disabled in release builds',
      );
    }
    final bundle = assetBundle ?? rootBundle;
    final source = DevQpcV4TajweedPackSource(
      assetBundle: bundle,
      projectRoot: projectRoot,
    );
    final manifest = await source.loadManifest();
    QuranPerformanceTrace.index('qpc-manifest-ready');
    QuranPerformanceTrace.reader('qpc-manifest-ready');
    QuranPerformanceTrace.preparation('qpc-manifest-ready');
    final coreManifest = await _loadResearchCoreManifest(bundle);
    if (manifest.renderFingerprint != qpcV4IndexRenderFingerprint ||
        coreManifest.sourceChecksum != qpcV4IndexCoreSourceSha256) {
      throw const FormatException(
        'Precomputed Quran index does not match the bundled canonical assets',
      );
    }
    final supportDirectory = await getApplicationSupportDirectory();
    final coreStore = QuranCoreStore(
      installer: QuranCoreAssetInstaller(
        assetBundle: bundle,
        directory: Directory(
          p.join(supportDirectory.path, 'quran_research', 'qpc_research_core'),
        ),
      ),
    );
    QuranTranslationController? translationController;
    try {
      final repository = await coreStore.initialize(coreManifest.artifact);
      QuranPerformanceTrace.index('quran-core-database-ready');
      QuranPerformanceTrace.reader('quran-core-database-ready');
      QuranPerformanceTrace.preparation('quran-core-database-ready');
      final metadata = await repository.getMetadata();
      _verifyResearchCoreMetadata(metadata, coreManifest);
      QuranPerformanceTrace.index('static-metadata-ready');
      QuranPerformanceTrace.preparation('static-metadata-ready');
      translationController = QuranTranslationController(
        spec: rowwadEnglishDownloadTranslation,
        store: QuranTranslationStore(),
        downloader: const HttpQuranTranslationDownloadClient(),
      );
      // Translation discovery is optional reader functionality. It must not
      // hold either the index or requested page behind filesystem/SQLite work.
      unawaited(
        translationController.initialize().whenComplete(
          () => QuranPerformanceTrace.reader('translation-state-ready'),
        ),
      );
      final edition = _researchEdition(manifest);
      return DevResearchQpcV4Runtime._(
        source: source,
        manifest: manifest,
        repository: repository,
        copyTextProvider: TanzilSimpleCopyTextProvider(assetBundle: bundle),
        tafsirProvider: QuranEncMuyassarTafsirProvider(assetBundle: bundle),
        translationController: translationController,
        navigation: QpcV4QuranNavigationService(
          quranRepository: repository,
          geometrySource: source,
          edition: edition,
        ),
        searchRepository: coreStore.searchRepository,
        coreStore: coreStore,
      );
    } catch (_) {
      await translationController?.close();
      await coreStore.close();
      rethrow;
    }
  }

  Future<void> close() async {
    await translationController.close();
    await _coreStore.close();
    if (source case final DevQpcV4TajweedPackSource ownedSource) {
      ownedSource.dispose();
    }
  }
}

/// Application owner for the private-QA Quran runtime.
///
/// The shell's persistent Quran tab and any Quran route pushed from Home must
/// share this owner. A screen is a consumer, never the database owner.
abstract final class DevResearchQpcV4RuntimeScope {
  static final QuranRuntimeOwner<DevResearchQpcV4Runtime> _owner =
      QuranRuntimeOwner<DevResearchQpcV4Runtime>(
        create: DevResearchQpcV4Runtime.open,
        dispose: (runtime) => runtime.close(),
      );

  static final QuranRuntimePreparation<DevResearchQpcV4Runtime> _preparation =
      QuranRuntimePreparation<DevResearchQpcV4Runtime>(
        owner: _owner,
        trigger: 'home-first-frame',
      );

  static Future<DevResearchQpcV4Runtime> open() => _owner.open();

  /// How a Quran entry found the shared runtime at its navigation moment.
  /// Entries capture this before awaiting [open] so the QuranPerf phase
  /// reflects the user's tap, not the moment the await resolved.
  static QuranRuntimeAvailability get availability => availabilityOf(_owner);

  /// Schedules the single bounded background preparation of the shared
  /// runtime.
  ///
  /// Must be called after the hosting shell presented its first frame
  /// (Home's first frame). It returns immediately and is never awaited by
  /// any UI. The preparation reuses the owner's single-flight
  /// initialization, so any Quran entry tapped in the meantime joins the
  /// same in-flight future. Public release builds keep the research runtime
  /// disabled, so they schedule nothing.
  static void beginOpportunisticPreparation() {
    if (kReleaseMode && !isPrivateQuranQaBuild) return;
    _preparation.begin();
  }

  /// Reserved for actual application shutdown and lifecycle tests.
  static Future<void> shutdown() => _owner.shutdown();
}

MushafEdition _researchEdition(QpcV4TajweedManifest manifest) => MushafEdition(
  id: qpcV4TajweedEditionId,
  displayName: 'مصحف المدينة — QPC V4',
  internalName: 'qpc-v4-tajweed-research',
  riwayahId: RiwayahId.hafsAnAsim,
  editionVersion: manifest.renderFingerprint,
  pageCount: manifest.pageCount,
  nominalLinesPerPage: 15,
  renderStrategy: MushafRenderStrategy.pageAsset,
  layoutResourceId: manifest.packId,
  scriptResourceId: 'qpc-v4-words',
  provenance: QuranResourceProvenance(
    resourceId: manifest.packId,
    resourceType: QuranResourceType.pageAssets,
    provider: 'QPC V4 Mushaf Bundle',
    sourceReference: 'https://github.com/hussainsajib/qpc-v4-mushaf-bundle',
    version: manifest.renderFingerprint,
    acquiredAt: DateTime.utc(2026, 10, 1),
    sourceChecksum:
        '862e6afcdbb0d61329351513f18bf73fbebf9c871f9291a26155c65ddc2008bd',
    licenseReference: 'Bundled QPC research source LICENSE-NOTICE.md',
    commercialUseStatus: CommercialUseStatus.unknown,
    redistributionStatus: RedistributionStatus.unknown,
    attribution: 'Research-only QPC V4 Mushaf bundle',
    productionApprovalStatus: ProductionApprovalStatus.researchOnly,
    compatibility: ResourceCompatibility(
      riwayahIds: const {'hafs-an-asim'},
      mushafEditionIds: {qpcV4TajweedEditionId.value},
    ),
  ),
);

final class _ResearchCoreManifest {
  const _ResearchCoreManifest({
    required this.artifact,
    required this.sourceChecksum,
    required this.sourceVersion,
    required this.schemaVersion,
  });

  final QuranCoreArtifact artifact;
  final String sourceChecksum;
  final String sourceVersion;
  final int schemaVersion;
}

Future<_ResearchCoreManifest> _loadResearchCoreManifest(
  AssetBundle bundle,
) async {
  final decoded = jsonDecode(
    await bundle.loadString(_researchCoreManifestAsset),
  );
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException(
      'Research Quran Core manifest must be an object',
    );
  }
  final artifactName = _requiredString(decoded, 'artifact');
  final databaseChecksum = _requiredString(decoded, 'database_sha256');
  final sourceChecksum = _requiredString(decoded, 'source_sha256');
  final sourceVersion = _requiredString(decoded, 'source_version');
  final datasetKind = _requiredString(decoded, 'dataset_kind');
  final schemaVersion = decoded['schema_version'];
  if (artifactName != 'quran_core.db' || datasetKind != 'research') {
    throw const FormatException('Unexpected research Quran Core identity');
  }
  if (schemaVersion is! int || schemaVersion != 2) {
    throw const FormatException('Unsupported research Quran Core schema');
  }
  final checksumPattern = RegExp(r'^[a-f0-9]{64}$');
  if (!checksumPattern.hasMatch(databaseChecksum) ||
      !checksumPattern.hasMatch(sourceChecksum)) {
    throw const FormatException('Invalid research Quran Core checksum');
  }
  return _ResearchCoreManifest(
    artifact: QuranCoreArtifact(
      assetPath: _researchCoreDatabaseAsset,
      sha256Checksum: databaseChecksum,
      contentVersion: '$sourceVersion-schema-$schemaVersion',
    ),
    sourceChecksum: sourceChecksum,
    sourceVersion: sourceVersion,
    schemaVersion: schemaVersion,
  );
}

String _requiredString(Map<String, dynamic> values, String key) {
  final value = values[key];
  if (value is! String || value.isEmpty) {
    throw FormatException('Research Quran Core manifest field $key is invalid');
  }
  return value;
}

void _verifyResearchCoreMetadata(
  QuranCoreMetadata metadata,
  _ResearchCoreManifest manifest,
) {
  if (metadata.datasetKind != QuranDatasetKind.research ||
      metadata.schemaVersion != manifest.schemaVersion ||
      metadata.sourceVersion != manifest.sourceVersion ||
      metadata.sourceChecksum != manifest.sourceChecksum ||
      metadata.expectedSurahCount != 114 ||
      metadata.expectedAyahCount != 6236) {
    throw const FormatException(
      'Research Quran Core metadata does not match its manifest identity',
    );
  }
}
