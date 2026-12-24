import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tasbeh/features/adhkar/data/repositories/adhkar_local_repository.dart';
import 'package:tasbeh/features/adhkar/data/repositories/adhkar_progress_repository.dart';
import 'package:tasbeh/features/adhkar/data/repositories/custom_adhkar_collections_repository.dart';
import 'package:tasbeh/features/adhkar/domain/entities/custom_adhkar_collection.dart';
import 'package:tasbeh/features/adhkar/presentation/screens/adhkar_collection_customization_screen.dart';
import 'package:tasbeh/features/adhkar/presentation/screens/wird_reader_screen.dart';
import 'package:tasbeh/features/adhkar_horizon/adhkar_horizon.dart';
import 'package:tasbeh/features/adhkar_horizon/data/adhkar_horizon_adapter.dart';
import 'package:tasbeh/features/adhkar_horizon/data/dua_repository.dart';
import 'package:tasbeh/features/daily_wird/data/repositories/daily_wird_repository.dart';
import 'package:tasbeh/features/adhkar/domain/entities/wird_reader_mode.dart';
import 'package:tasbeh/features/adhkar_horizon/domain/horizon_reader_source.dart';
import 'package:tasbeh/features/adhkar_horizon/presentation/horizon_reader_route.dart';
import 'package:tasbeh/features/settings/data/repositories/app_preferences_repository.dart';
import 'package:tasbeh/features/tasbeeh/presentation/painters/misbaha_assets.dart';

/// Bridges the approved UI to the existing reader, audio and progress services.
class AdhkarCategoriesScreen extends StatefulWidget {
  const AdhkarCategoriesScreen({
    required this.vibrationEnabled,
    required this.soundEnabled,
    this.active = true,
    this.onNavBar,
    this.navBarHeight = 96,
    this.duaRepository = const AssetDuaRepository(),
    super.key,
  });

  final bool vibrationEnabled, soundEnabled, active;
  final ValueChanged<bool>? onNavBar;
  final double navBarHeight;
  final DuaRepository duaRepository;

  @override
  State<AdhkarCategoriesScreen> createState() => _AdhkarCategoriesScreenState();
}

class _AdhkarCategoriesScreenState extends State<AdhkarCategoriesScreen>
    with WidgetsBindingObserver {
  final _progress = AdhkarProgressRepository.instance;
  final _customRepository = CustomAdhkarCollectionsRepository.instance;
  final _favouritesRepository = const DuaFavouritesRepository();
  final _watched = <String>{};
  List<CustomAdhkarCollection> _collections = [];
  Map<String, WirdProgress> _summaries = {};
  List<DhikrChoice> _library = [];
  DuaCatalog _catalog = const DuaCatalog();
  List<String> _favourites = [];
  Future<void> _favouriteWrites = Future.value();
  bool _loading = true;
  Object? _error;
  int _generation = 0;
  Timer? _dayRefresh;
  HorizonReaderSource? _readerSource;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refresh());
    _scheduleDayRefresh();
  }

  void _scheduleDayRefresh() {
    _dayRefresh?.cancel();
    if (!widget.active) return;
    final now = DateTime.now();
    _dayRefresh = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      () {
        unawaited(_refresh());
        _scheduleDayRefresh();
      },
    );
  }

  @override
  void didUpdateWidget(AdhkarCategoriesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active != oldWidget.active) {
      if (widget.active) unawaited(_refresh());
      _scheduleDayRefresh();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.active) {
      unawaited(_refresh());
      _scheduleDayRefresh();
    }
  }

  void _onProgress() {
    // The reader refreshes the tab once when it returns; avoid rebuilding the
    // whole library for every repetition while its route covers this page.
    if (widget.active && ModalRoute.of(context)?.isCurrent != false) {
      unawaited(_refresh());
    }
  }

  Future<void> _refresh() async {
    final generation = ++_generation;
    try {
      final categories = await AdhkarLocalRepository.loadCategories();
      final collections = await _customRepository.load();
      final canonical = await AdhkarLocalRepository.loadCanonicalCategories();
      final catalog = await widget.duaRepository.load();
      final favourites = await _favouritesRepository.load();
      final summaries = <String, WirdProgress>{};
      for (final category in categories) {
        summaries[category.id] = category.items.isEmpty
            ? const WirdProgress()
            : horizonProgress(await _progress.loadSummary(category));
      }
      if (!mounted || generation != _generation) return;
      for (final category in categories) {
        if (_watched.add(category.id)) {
          _progress.changesFor(category.id).addListener(_onProgress);
        }
      }
      setState(() {
        _collections = collections;
        _summaries = summaries;
        _library = [
          ...horizonLibrary(canonical),
          for (final dua in catalog.duas)
            DhikrChoice(
              id: dua.id,
              text: dua.text,
              count: dua.count,
              label: dua.title,
            ),
        ];
        _catalog = catalog;
        _favourites = favourites;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() {
          _error = error;
          _loading = false;
        });
      }
    }
  }

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر تنفيذ العملية، حاول مرة أخرى')),
      );
      await _refresh();
    }
  }

  Future<void> _openReader(String id, {bool audio = false}) => _guard(() async {
    final source = audio ? null : _readerSource;
    _readerSource = null;
    final category = await AdhkarLocalRepository.loadResolvedCategory(id);
    if (!mounted) return;
    if (category == null || category.items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لا توجد أذكار في هذا الورد حاليًا')),
      );
      return;
    }
    Widget reader(BuildContext _) => WirdReaderScreen(
      category: category,
      vibrationEnabled: widget.vibrationEnabled,
      soundEnabled: widget.soundEnabled,
      openAudioOnEntry: audio,
    );
    final progress = source == null ? null : await _progress.load(category);
    if (!mounted) return;
    final useHorizon =
        source != null &&
        progress != null &&
        !progress.isCompleted &&
        AppPreferencesRepository.instance.value.readerMode ==
            WirdReaderMode.focus;
    final current =
        category.items
            .where((item) => item.id == progress?.currentStepId)
            .firstOrNull ??
        category.items.first;
    if (useHorizon) unawaited(MisbahaAssets.load());
    final route = useHorizon
        ? horizonReaderRoute(
            source: source,
            repetitions: current.repeatCount,
            builder: reader,
          )
        : PageRouteBuilder<void>(
            transitionDuration: const Duration(milliseconds: 550),
            reverseTransitionDuration: const Duration(milliseconds: 420),
            pageBuilder: (context, _, _) => reader(context),
            transitionsBuilder: (_, animation, _, child) => FadeTransition(
              opacity: CurvedAnimation(
                parent: animation,
                curve: const Interval(.25, 1, curve: Curves.easeInOut),
              ),
              child: child,
            ),
          );
    await Navigator.of(context).push<void>(route);
    await _refresh();
  });

  Future<void> _customize(BasicWird wird) => _guard(() async {
    final category = await AdhkarLocalRepository.loadCanonicalCategory(
      categoryIdFor(wird),
    );
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AdhkarCollectionCustomizationScreen(category: category),
      ),
    );
    await _refresh();
  });

  Future<void> _saveCustom(CustomWird wird) => _guard(() async {
    final previous = _collections.where((c) => c.id == wird.id).firstOrNull;
    final collection = collectionFromHorizon(wird, previous: previous);
    await _customRepository.save(collection);
    if (previous != null && previous.name != collection.name) {
      await DailyWirdRepository.instance.initialize();
      await DailyWirdRepository.instance.renameLinkedCollectionTask(
        collection.id,
        collection.name,
      );
    }
    if (previous != null && !sameCustomContent(previous, collection)) {
      await _progress.clear(collection.id);
    }
    await _refresh();
  });

  Future<void> _deleteCustom(CustomWird wird) => _guard(() async {
    if (wird.id == null) return;
    await DailyWirdRepository.instance.initialize();
    await DailyWirdRepository.instance.removeLinkedCollectionTask(wird.id!);
    await _customRepository.delete(wird.id!);
    await _progress.clear(wird.id!);
    await _refresh();
  });

  Future<void> _favourite(Dua dua, bool on) {
    final next = [..._favourites]..remove(dua.id);
    if (on) next.add(dua.id);
    setState(() => _favourites = next);
    final saved = _favouriteWrites.then(
      (_) => _favouritesRepository.save(next),
    );
    _favouriteWrites = saved.catchError((Object _) {});
    return _guard(() => saved);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _dayRefresh?.cancel();
    for (final id in _watched) {
      _progress.changesFor(id).removeListener(_onProgress);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('تعذر تحميل بيانات الأذكار'),
            TextButton(
              onPressed: _refresh,
              child: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      );
    }
    return AdhkarHorizonPage(
      dark: Theme.of(context).brightness == Brightness.dark,
      navBarHeight: widget.navBarHeight,
      onNavBar: widget.onNavBar,
      onReaderSource: (source) => _readerSource = source,
      progress: {
        for (final wird in BasicWird.values)
          wird: _summaries[categoryIdFor(wird)] ?? const WirdProgress(),
      },
      customs: [
        for (final c in _collections)
          horizonCustom(c, _summaries[c.id] ?? const WirdProgress()),
      ],
      library: _library,
      suggestions: horizonSuggestions(_library),
      onStart: (wird) => _openReader(categoryIdFor(wird)),
      onListen: (wird) =>
          unawaited(_openReader(categoryIdFor(wird), audio: true)),
      onCustomise: (wird) => unawaited(_customize(wird)),
      onStartCustom: (wird) => _openReader(wird.id!),
      onSaveCustom: (wird) => unawaited(_saveCustom(wird)),
      onDeleteCustom: (wird) => unawaited(_deleteCustom(wird)),
      sections: _catalog.sections,
      duas: _catalog.duas,
      favourites: _favourites,
      onFavourite: (dua, on) => unawaited(_favourite(dua, on)),
    );
  }
}
