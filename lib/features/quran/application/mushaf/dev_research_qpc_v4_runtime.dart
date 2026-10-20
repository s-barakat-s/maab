import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:tasbeh/features/quran/application/mushaf/qpc_v4_tajweed_pack_source.dart';
import 'package:tasbeh/features/quran/application/tafsir/quran_tafsir_provider.dart';
import 'package:tasbeh/features/quran/application/text/quran_copy_text_provider.dart';
import 'package:tasbeh/features/quran/application/translation/quran_translation_controller.dart';
import 'package:tasbeh/features/quran/data/quran_core_store.dart';
import 'package:tasbeh/features/quran/data/translations/quran_translation_store.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/mushaf/qpc_v4_tajweed_pack.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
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
    required QuranCoreStore coreStore,
  }) : _coreStore = coreStore;

  final QpcV4TajweedPackSource source;
  final QpcV4TajweedManifest manifest;
  final QuranRepository repository;
  final QuranCopyTextProvider copyTextProvider;
  final QuranTafsirProvider tafsirProvider;
  final QuranTranslationController translationController;
  final QuranCoreStore _coreStore;

  static Future<DevResearchQpcV4Runtime> open({
    AssetBundle? assetBundle,
    Directory? projectRoot,
  }) async {
    if (kReleaseMode) {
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
    final coreManifest = await _loadResearchCoreManifest(bundle);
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
      final metadata = await repository.getMetadata();
      _verifyResearchCoreMetadata(metadata, coreManifest);
      translationController = QuranTranslationController(
        spec: rowwadEnglishTranslation,
        store: QuranTranslationStore(),
        downloader: const HttpQuranTranslationDownloadClient(),
      );
      await translationController.initialize();
      return DevResearchQpcV4Runtime._(
        source: source,
        manifest: manifest,
        repository: repository,
        copyTextProvider: TanzilSimpleCopyTextProvider(assetBundle: bundle),
        tafsirProvider: QuranEncMuyassarTafsirProvider(assetBundle: bundle),
        translationController: translationController,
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
  }
}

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
