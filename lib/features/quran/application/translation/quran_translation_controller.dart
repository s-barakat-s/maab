import 'package:tasbeh/features/quran/data/content_packs/quran_content_pack_lifecycle.dart';
import 'package:flutter/foundation.dart';
import 'package:tasbeh/features/quran/data/translations/quran_translation_store.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/translations/quran_translation.dart';

enum QuranTranslationPackageStatus {
  checking,
  notInstalled,
  downloading,
  verifying,
  preparing,
  installing,
  installed,
  failed,
}

final class QuranTranslationController extends ChangeNotifier {
  QuranTranslationController({
    required this.spec,
    required this.store,
    required this.downloader,
  });

  final QuranTranslationPackageSpec spec;
  final QuranTranslationStore store;
  final QuranTranslationDownloadClient downloader;

  QuranTranslationPackageStatus _status =
      QuranTranslationPackageStatus.checking;
  QuranTranslationRepository? _repository;
  QuranTranslationInstallMetadata? _metadata;
  QuranTranslationException? _failure;
  double? _progress;
  Future<void>? _initialization;
  bool _disposed = false;

  QuranTranslationPackageStatus get status => _status;
  QuranTranslationInstallMetadata? get metadata => _metadata;
  QuranTranslationException? get failure => _failure;
  double? get progress => _progress;
  bool get isInstalled =>
      _status == QuranTranslationPackageStatus.installed && _repository != null;

  Future<void> initialize() => _initialization ??= _initialize();

  Future<void> _initialize() async {
    _publish(status: QuranTranslationPackageStatus.checking);
    try {
      final installed = await store.openInstalled(spec);
      await _replaceInstalled(installed);
      _publish(
        status: installed == null
            ? QuranTranslationPackageStatus.notInstalled
            : QuranTranslationPackageStatus.installed,
      );
    } on QuranTranslationException catch (error) {
      _publish(status: QuranTranslationPackageStatus.failed, failure: error);
    }
  }

  Future<bool> install() async {
    await initialize();
    if ({
      QuranTranslationPackageStatus.downloading,
      QuranTranslationPackageStatus.verifying,
      QuranTranslationPackageStatus.preparing,
      QuranTranslationPackageStatus.installing,
    }.contains(_status)) {
      return false;
    }
    if (isInstalled) return true;
    _publish(status: QuranTranslationPackageStatus.downloading, progress: 0);
    try {
      await store.install(
        spec,
        downloader,
        onPhase: (phase) {
          _publish(
            status: switch (phase) {
              QuranContentPackPhase.downloading =>
                QuranTranslationPackageStatus.downloading,
              QuranContentPackPhase.verifying =>
                QuranTranslationPackageStatus.verifying,
              QuranContentPackPhase.preparing =>
                QuranTranslationPackageStatus.preparing,
              QuranContentPackPhase.installing =>
                QuranTranslationPackageStatus.installing,
            },
          );
        },
        onProgress: (value) {
          if (_disposed) return;
          _progress = value;
          notifyListeners();
        },
      );
      final installed = await store.openInstalled(spec);
      if (installed == null) {
        throw const QuranTranslationException(
          QuranTranslationFailureKind.integrity,
          'The verified translation was not activated.',
        );
      }
      await _replaceInstalled(installed);
      _publish(status: QuranTranslationPackageStatus.installed, progress: 1);
      return true;
    } on QuranTranslationException catch (error) {
      _publish(status: QuranTranslationPackageStatus.failed, failure: error);
      return false;
    }
  }

  Future<QuranTranslationEntry?> getEntry(AyahKey key) async {
    await initialize();
    return _repository?.getEntry(key);
  }

  Future<void> remove() async {
    await initialize();
    await _repository?.close();
    _repository = null;
    _metadata = null;
    await store.remove(spec);
    _publish(status: QuranTranslationPackageStatus.notInstalled);
  }

  Future<void> retryCheck() async {
    await _repository?.close();
    _repository = null;
    _metadata = null;
    _initialization = null;
    await initialize();
  }

  Future<void> _replaceInstalled(InstalledQuranTranslation? installed) async {
    final previous = _repository;
    _repository = installed?.repository;
    _metadata = installed?.metadata;
    if (previous != null && !identical(previous, _repository)) {
      await previous.close();
    }
  }

  void _publish({
    required QuranTranslationPackageStatus status,
    QuranTranslationException? failure,
    double? progress,
  }) {
    _status = status;
    _failure = failure;
    _progress = progress;
    if (!_disposed) notifyListeners();
  }

  Future<void> close() async {
    _disposed = true;
    await _repository?.close();
    _repository = null;
    super.dispose();
  }
}
