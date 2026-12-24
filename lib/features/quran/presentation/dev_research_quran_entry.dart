import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/application/mushaf/dev_research_qpc_v4_runtime.dart';
import 'package:tasbeh/features/quran/application/quran_performance_trace.dart';
import 'package:tasbeh/features/quran/application/quran_runtime_preparation.dart';
import 'package:tasbeh/features/quran/audio/application/quran_audio_runtime.dart';
import 'package:tasbeh/features/quran/data/annotations/quran_annotation_store.dart';
import 'package:tasbeh/features/quran/presentation/quran_index_screen.dart';
import 'package:tasbeh/features/quran/presentation/quran_reader_screen.dart';
import 'package:tasbeh/features/quran/presentation/quran_routes.dart';
import 'package:tasbeh/features/quran/presentation/quran_search_screen.dart';
import 'package:tasbeh/features/quran/domain/navigation/quran_navigation.dart';
import 'package:tasbeh/features/quran/domain/mushaf/mushaf_models.dart';
import 'package:tasbeh/features/quran/domain/personal/quran_personal_models.dart';
import 'package:tasbeh/shared/widgets/app_glass_surface.dart';

final class DevResearchQuranEntry extends StatefulWidget {
  const DevResearchQuranEntry({this.initialPosition, super.key});

  final QuranReadingPosition? initialPosition;

  @override
  State<DevResearchQuranEntry> createState() => _DevResearchQuranEntryState();
}

class _DevResearchQuranEntryState extends State<DevResearchQuranEntry> {
  late Future<DevResearchQpcV4Runtime> _runtime;
  QuranNavigationTarget? _initialTarget;
  final QuranAnnotationStore _annotationStore = QuranAnnotationStore();

  Future<void> _openSearch(DevResearchQpcV4Runtime runtime) async {
    await Navigator.of(context).push<void>(
      quranFadeRoute(
        (_) => QuranSearchScreen(
          searchRepository: runtime.searchRepository,
          navigation: runtime.navigation,
          quranRepository: runtime.repository,
          qpcPackSource: runtime.source,
          qpcPackManifest: runtime.manifest,
          copyTextProvider: runtime.copyTextProvider,
          tafsirProvider: runtime.tafsirProvider,
          translationController: runtime.translationController,
          annotationStore: _annotationStore,
          onRequestQuickJump: () =>
              showQuranQuickJumpSheet(context, runtime.navigation),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialPosition == null) {
      QuranPerformanceTrace.index('route-initialized');
    } else {
      QuranPerformanceTrace.reader('route-initialized');
    }
    _runtime = _open();
  }

  Future<DevResearchQpcV4Runtime> _open() async {
    // Captured before awaiting so the reported source reflects the user's
    // navigation moment: already prepared, joining an in-flight preparation,
    // or starting a cold initialization.
    final availability = DevResearchQpcV4RuntimeScope.availability;
    if (widget.initialPosition == null) {
      QuranPerformanceTrace.index('quran-core-requested');
    } else {
      QuranPerformanceTrace.reader('quran-core-requested');
    }
    late final DevResearchQpcV4Runtime runtime;
    try {
      runtime = await DevResearchQpcV4RuntimeScope.open();
    } on Object {
      if (widget.initialPosition == null) {
        QuranPerformanceTrace.finishIndex('quran-runtime-failed');
      } else {
        QuranPerformanceTrace.finishReader('quran-runtime-failed');
      }
      rethrow;
    }
    final coreSource = availability.traceLabel;
    if (widget.initialPosition == null) {
      QuranPerformanceTrace.index('quran-core-ready source=$coreSource');
    } else {
      QuranPerformanceTrace.reader('quran-core-ready source=$coreSource');
    }
    if (!mounted) return runtime;
    final position = widget.initialPosition;
    if (position != null) {
      final persistedTarget = quranTargetForSavedPosition(
        position,
        runtime.navigation.edition,
      );
      if (persistedTarget != null) {
        // This position was persisted from authenticated page geometry. The
        // reader will load that same geometry on its essential page path, so
        // repeating a repository lookup/binary geometry scan here only delays
        // route publication.
        _initialTarget = persistedTarget;
      } else {
        _initialTarget = await runtime.navigation.resolvePage(
          MushafPageKey(runtime.navigation.edition.id, position.pageNumber),
        );
      }
      QuranPerformanceTrace.reader(
        'saved-position-target-ready',
        pageNumber: _initialTarget?.pageKey.pageNumber,
      );
    }
    return runtime;
  }

  void _retry() {
    final nextRuntime = _open();
    setState(() {
      _runtime = nextRuntime;
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<DevResearchQpcV4Runtime>(
    future: _runtime,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError || !snapshot.hasData) {
        return _ResearchRuntimeError(error: snapshot.error, onRetry: _retry);
      }
      final runtime = snapshot.requireData;
      final target = _initialTarget;
      if (widget.initialPosition != null && target != null) {
        return QuranReaderScreen(
          repository: runtime.repository,
          target: target,
          qpcPackSource: runtime.source,
          qpcPackManifest: runtime.manifest,
          copyTextProvider: runtime.copyTextProvider,
          tafsirProvider: runtime.tafsirProvider,
          translationController: runtime.translationController,
          audioAction: QuranAudioRuntime.instance,
          annotationStore: _annotationStore,
          initialMode: QuranReadingMode.paper,
          onOpenIndex: () => setState(() => _initialTarget = null),
          onOpenSearch: () => unawaited(_openSearch(runtime)),
          onRequestQuickJump: () =>
              showQuranQuickJumpSheet(context, runtime.navigation),
        );
      }
      return QuranIndexScreen(
        navigation: runtime.navigation,
        searchRepository: runtime.searchRepository,
        quranRepository: runtime.repository,
        copyTextProvider: runtime.copyTextProvider,
        tafsirProvider: runtime.tafsirProvider,
        translationController: runtime.translationController,
        qpcPackSource: runtime.source,
        qpcPackManifest: runtime.manifest,
        audioRuntime: QuranAudioRuntime.instance,
        annotationStore: _annotationStore,
      );
    },
  );
}

@visibleForTesting
QuranNavigationTarget? quranTargetForSavedPosition(
  QuranReadingPosition position,
  MushafEdition edition,
) {
  final ayahKey = position.ayahKey;
  if (ayahKey == null ||
      position.pageNumber < 1 ||
      position.pageNumber > edition.pageCount) {
    return null;
  }
  return QuranNavigationTarget(
    ayahKey: ayahKey,
    pageKey: MushafPageKey(edition.id, position.pageNumber),
  );
}

final class _ResearchRuntimeError extends StatelessWidget {
  const _ResearchRuntimeError({required this.error, required this.onRetry});

  final Object? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.transparent,
    appBar: AppBar(
      backgroundColor: Colors.transparent,
      title: const Text('القرآن الكريم'),
    ),
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: AppGlassSurface(
          borderRadius: BorderRadius.circular(24),
          level: AppGlassSurfaceLevel.reader,
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  size: 48,
                  color: context.appColors.primary,
                ),
                const SizedBox(height: 16),
                const Text(
                  'تعذر فتح موارد المصحف البحثية',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppFonts.thmanyahSans,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                SelectableText(
                  '$error',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppFonts.secondary,
                    color: context.appColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
