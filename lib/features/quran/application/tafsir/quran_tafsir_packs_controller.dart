import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/features/quran/application/tafsir/quran_tafsir_provider.dart';
import 'package:tasbeh/features/quran/data/tafsir/quran_tafsir_pack_store.dart';
import 'package:tasbeh/features/quran/data/translations/quran_translation_store.dart';
import 'package:tasbeh/features/quran/domain/tafsir/quran_tafsir_pack.dart';
import 'package:tasbeh/features/quran/domain/translations/quran_translation.dart';

enum TafsirPackStatus { checking, notInstalled, downloading, installed, failed }

/// Catalog + selection state for extra tafsir packs. Muyassar is always
/// retained as the bundled default and can never be deleted.
final class QuranTafsirPacksController extends ChangeNotifier {
  QuranTafsirPacksController({
    QuranTafsirPackStore? store,
    QuranTranslationDownloadClient? downloader,
  }) : _store = store ?? QuranTafsirPackStore(),
       _downloader = downloader ?? const HttpQuranTranslationDownloadClient();

  static const _selectedKey = 'quran.tafsir.selected_id';

  final QuranTafsirPackStore _store;
  final QuranTranslationDownloadClient _downloader;

  final Map<String, TafsirPackStatus> _statuses = {};
  final Map<String, InstalledTafsirPack> _installed = {};
  final Map<String, double?> _progress = {};
  final Map<String, QuranTranslationException> _failures = {};
  String _selectedId = muyassarTafsirId;
  Future<void>? _initialization;
  bool _disposed = false;

  List<QuranTafsirPackSpec> get catalog => quranTafsirPackCatalog;
  String get selectedId => _selectedId;

  TafsirPackStatus statusOf(QuranTafsirPackSpec spec) =>
      _statuses[spec.resourceId] ?? TafsirPackStatus.checking;
  double? progressOf(QuranTafsirPackSpec spec) => _progress[spec.resourceId];
  QuranTranslationException? failureOf(QuranTafsirPackSpec spec) =>
      _failures[spec.resourceId];
  bool isInstalled(QuranTafsirPackSpec spec) =>
      _installed.containsKey(spec.resourceId);

  Future<void> initialize() => _initialization ??= _initialize();

  Future<void> _initialize() async {
    final preferences = await SharedPreferences.getInstance();
    _selectedId = preferences.getString(_selectedKey) ?? muyassarTafsirId;
    for (final spec in catalog) {
      if (!spec.downloadable) {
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
    if (_selectedId != muyassarTafsirId &&
        !_installed.containsKey(_selectedId)) {
      _selectedId = muyassarTafsirId;
    }
    _notify();
  }

  /// Provider for the current selection; Muyassar fallback always works.
  QuranTafsirProvider providerFor(QuranTafsirProvider muyassar) {
    final installed = _installed[_selectedId];
    return installed == null ? muyassar : QuranTafsirPackProvider(installed);
  }

  String get selectedName {
    if (_selectedId == muyassarTafsirId) return 'التفسير الميسر';
    for (final spec in catalog) {
      if (spec.resourceId == _selectedId) return spec.name;
    }
    return 'التفسير الميسر';
  }

  Future<void> select(String resourceId) async {
    await initialize();
    if (resourceId != muyassarTafsirId && !_installed.containsKey(resourceId)) {
      return;
    }
    _selectedId = resourceId;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_selectedKey, resourceId);
    _notify();
  }

  Future<bool> install(QuranTafsirPackSpec spec) async {
    await initialize();
    if (!spec.downloadable || statusOf(spec) == TafsirPackStatus.downloading) {
      return false;
    }
    if (isInstalled(spec)) return true;
    _statuses[spec.resourceId] = TafsirPackStatus.downloading;
    _progress[spec.resourceId] = 0;
    _failures.remove(spec.resourceId);
    _notify();
    try {
      final installed = await _store.install(
        spec,
        _downloader,
        onProgress: (value) {
          _progress[spec.resourceId] = value;
          _notify();
        },
      );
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

  Future<void> remove(QuranTafsirPackSpec spec) async {
    await initialize();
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
