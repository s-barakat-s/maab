import 'package:tasbeh/features/quran/data/content_packs/quran_content_pack_lifecycle.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/features/quran/application/tafsir/quran_tafsir_provider.dart';
import 'package:tasbeh/features/quran/data/tafsir/quran_tafsir_pack_store.dart';
import 'package:tasbeh/features/quran/data/translations/quran_translation_store.dart';
import 'package:tasbeh/features/quran/domain/tafsir/quran_tafsir_pack.dart';
import 'package:tasbeh/features/quran/domain/translations/quran_translation.dart';

enum TafsirPackStatus {
  checking,
  notInstalled,
  downloading,
  verifying,
  preparing,
  installing,
  installed,
  failed,
}

abstract interface class QuranTafsirPacks implements Listenable {
  List<QuranTafsirPackSpec> get catalog;
  String get selectedId;
  String get selectedName;
  TafsirPackStatus statusOf(QuranTafsirPackSpec spec);
  double? progressOf(QuranTafsirPackSpec spec);
  bool isInstalled(QuranTafsirPackSpec spec);
  bool get hasLegacyIbnKathir;
  Future<void> initialize();
  QuranTafsirProvider providerFor(QuranTafsirProvider muyassar);
  Future<void> select(String resourceId);
  Future<bool> install(QuranTafsirPackSpec spec);
  Future<void> remove(QuranTafsirPackSpec spec);
}

/// Catalog + selection state for extra tafsir packs. Muyassar is always
/// retained as the bundled default and can never be deleted.
final class QuranTafsirPacksController extends ChangeNotifier
    implements QuranTafsirPacks {
  QuranTafsirPacksController({
    QuranTafsirPackStore? store,
    QuranTranslationDownloadClient? downloader,
    List<QuranTafsirPackSpec>? catalog,
    QuranTafsirPackSpec legacyIbnKathirSpec = legacyIbnKathirPack,
  }) : _store = store ?? QuranTafsirPackStore(),
       _downloader = downloader ?? const HttpQuranTranslationDownloadClient(),
       catalog = List.unmodifiable(catalog ?? quranTafsirPackCatalog),
       _legacySpec = legacyIbnKathirSpec;

  static const _selectedKey = 'quran.tafsir.selected_id';

  final QuranTafsirPackStore _store;
  final QuranTranslationDownloadClient _downloader;
  final QuranTafsirPackSpec _legacySpec;
  InstalledTafsirPack? _legacyInstalled;

  final Map<String, TafsirPackStatus> _statuses = {};
  final Map<String, InstalledTafsirPack> _installed = {};
  final Map<String, double?> _progress = {};
  final Map<String, QuranTranslationException> _failures = {};
  String _selectedId = muyassarTafsirId;
  Future<void>? _initialization;
  bool _disposed = false;

  @override
  final List<QuranTafsirPackSpec> catalog;
  @override
  String get selectedId => _selectedId;

  @override
  TafsirPackStatus statusOf(QuranTafsirPackSpec spec) =>
      _statuses[spec.resourceId] ?? TafsirPackStatus.checking;
  @override
  double? progressOf(QuranTafsirPackSpec spec) => _progress[spec.resourceId];
  QuranTranslationException? failureOf(QuranTafsirPackSpec spec) =>
      _failures[spec.resourceId];
  @override
  bool isInstalled(QuranTafsirPackSpec spec) =>
      _installed.containsKey(spec.resourceId);
  @override
  bool get hasLegacyIbnKathir =>
      _legacyInstalled != null && !_installed.containsKey(ibnKathirTafsirId);

  @override
  Future<void> initialize() => _initialization ??= _initialize();

  Future<void> _initialize() async {
    final preferences = await SharedPreferences.getInstance();
    _selectedId = preferences.getString(_selectedKey) ?? muyassarTafsirId;
    for (final spec in catalog) {
      if (!spec.canOpenInstalled) {
        _statuses[spec.resourceId] = TafsirPackStatus.notInstalled;
        continue;
      }
      try {
        final installed = await _store.openInstalled(spec);
        if (installed != null) {
          _installed[spec.resourceId] = installed;
          _statuses[spec.resourceId] = TafsirPackStatus.installed;
        } else {
          _statuses[spec.resourceId] = TafsirPackStatus.notInstalled;
        }
      } on QuranTranslationException catch (error) {
        _statuses[spec.resourceId] = TafsirPackStatus.failed;
        _failures[spec.resourceId] = error;
      }
    }
    if (catalog.any((spec) => spec.resourceId == ibnKathirTafsirId)) {
      if (!_installed.containsKey(ibnKathirTafsirId)) {
        try {
          _legacyInstalled = await _store.openInstalled(_legacySpec);
        } on QuranTranslationException {
          // A corrupt legacy artifact must never prevent startup.
        }
      }
      if (_selectedId == _legacySpec.resourceId) {
        _selectedId = ibnKathirTafsirId;
        if (_installed.containsKey(ibnKathirTafsirId)) {
          await preferences.setString(_selectedKey, ibnKathirTafsirId);
        }
      }
    }
    if (_selectedId != muyassarTafsirId && _readablePack(_selectedId) == null) {
      _selectedId = muyassarTafsirId;
    }
    _notify();
  }

  /// Provider for the current selection; Muyassar fallback always works.
  @override
  QuranTafsirProvider providerFor(QuranTafsirProvider muyassar) {
    final installed = _readablePack(_selectedId);
    return installed == null ? muyassar : QuranTafsirPackProvider(installed);
  }

  InstalledTafsirPack? _readablePack(String resourceId) =>
      _installed[resourceId] ??
      (resourceId == ibnKathirTafsirId ? _legacyInstalled : null);

  @override
  String get selectedName {
    if (_selectedId == muyassarTafsirId) return 'التفسير الميسر';
    for (final spec in catalog) {
      if (spec.resourceId == _selectedId) return spec.name;
    }
    return 'التفسير الميسر';
  }

  @override
  Future<void> select(String resourceId) async {
    await initialize();
    if (resourceId != muyassarTafsirId && _readablePack(resourceId) == null) {
      return;
    }
    _selectedId = resourceId;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      _selectedKey,
      resourceId == ibnKathirTafsirId && hasLegacyIbnKathir
          ? _legacySpec.resourceId
          : resourceId,
    );
    _notify();
  }

  @override
  Future<bool> install(QuranTafsirPackSpec spec) async {
    await initialize();
    if (!spec.downloadable ||
        {
          TafsirPackStatus.downloading,
          TafsirPackStatus.verifying,
          TafsirPackStatus.preparing,
          TafsirPackStatus.installing,
        }.contains(statusOf(spec))) {
      return false;
    }
    if (isInstalled(spec)) return true;
    _statuses[spec.resourceId] = TafsirPackStatus.downloading;
    _progress[spec.resourceId] = 0;
    _failures.remove(spec.resourceId);
    _notify();
    try {
      var installed = await _store.install(
        spec,
        _downloader,
        onPhase: (phase) {
          _statuses[spec.resourceId] = switch (phase) {
            QuranContentPackPhase.downloading => TafsirPackStatus.downloading,
            QuranContentPackPhase.verifying => TafsirPackStatus.verifying,
            QuranContentPackPhase.preparing => TafsirPackStatus.preparing,
            QuranContentPackPhase.installing => TafsirPackStatus.installing,
          };
          _notify();
        },
        onProgress: (value) {
          _progress[spec.resourceId] = value;
          _notify();
        },
      );
      if (spec.resourceId == ibnKathirTafsirId && hasLegacyIbnKathir) {
        final reopened = await _store.openInstalled(spec);
        if (reopened == null) {
          throw const QuranTranslationException(
            QuranTranslationFailureKind.integrity,
            'The upgraded tafsir pack did not reopen after activation.',
          );
        }
        installed = reopened;
        final preferences = await SharedPreferences.getInstance();
        if (preferences.getString(_selectedKey) == _legacySpec.resourceId) {
          await preferences.setString(_selectedKey, ibnKathirTafsirId);
        }
        _legacyInstalled = null;
      }
      _installed[spec.resourceId] = installed;
      _statuses[spec.resourceId] = TafsirPackStatus.installed;
      _progress[spec.resourceId] = 1;
      _notify();
      return true;
    } on QuranTranslationException catch (error) {
      _statuses[spec.resourceId] = TafsirPackStatus.failed;
      _failures[spec.resourceId] = error;
      _notify();
      return false;
    }
  }

  @override
  Future<void> remove(QuranTafsirPackSpec spec) async {
    await initialize();
    if (spec.resourceId == ibnKathirTafsirId && isInstalled(spec)) {
      // Explicit deletion of the upgraded pack also removes its retained copy.
      // Otherwise the removed tafsir would reappear after the next restart.
      await _store.remove(_legacySpec);
    }
    await _store.remove(spec);
    _installed.remove(spec.resourceId);
    _statuses[spec.resourceId] = TafsirPackStatus.notInstalled;
    _progress.remove(spec.resourceId);
    if (_selectedId == spec.resourceId) {
      await select(muyassarTafsirId);
    }
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
