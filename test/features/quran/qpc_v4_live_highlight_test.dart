import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/core/theme/rafiqi_palette.dart';
import 'package:tasbeh/features/quran/application/mushaf/qpc_v4_tajweed_pack_source.dart';
import 'package:tasbeh/features/quran/audio/application/quran_live_highlight.dart';
import 'package:tasbeh/features/quran/audio/application/quran_repeat_state.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/mushaf/qpc_v4_tajweed_pack.dart';
import 'package:tasbeh/features/quran/presentation/qpc_v4_tajweed_reader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(const {});

  test('maps only the canonical Ayah and every authored line rectangle', () {
    final transform = QpcPageTransform.fit(
      sourceRect: _displaySourceRect,
      viewportRect: const Rect.fromLTWH(0, 0, 400, 800),
      nonUniform: true,
    );
    final painter = QuranLiveHighlightPainter(
      ayahRegions: _geometry(1).ayahRegions,
      highlight: const QuranLiveHighlight(
        ayahKey: AyahKey(1, 1),
        memorizationPhase: QuranMemorizationPhase.listening,
        paused: false,
      ),
      transform: transform,
    );

    expect(painter.highlightRects, hasLength(2));
    expect(
      painter.highlightRects.first,
      transform.rectToScreen(const Rect.fromLTWH(75, 475, 510, 100)),
    );
    expect(
      painter.highlightRects,
      isNot(
        contains(
          transform.rectToScreen(const Rect.fromLTWH(375, 475, 150, 100)),
        ),
      ),
    );

    final landscape = QuranLiveHighlightPainter(
      ayahRegions: _geometry(1).ayahRegions,
      highlight: painter.highlight,
      transform: QpcPageTransform.fit(
        sourceRect: _displaySourceRect,
        viewportRect: const Rect.fromLTWH(0, 0, 800, 400),
        nonUniform: true,
      ),
    );
    expect(landscape.highlightRects, hasLength(2));
    expect(landscape.highlightRects, isNot(painter.highlightRects));
  });

  test('same-Ayah repeat snapshots do not notify or flash', () {
    final playback = ValueNotifier<QuranLiveHighlight?>(null);
    var notifications = 0;
    playback.addListener(() => notifications++);
    const value = QuranLiveHighlight(
      ayahKey: AyahKey(1, 1),
      memorizationPhase: QuranMemorizationPhase.listening,
      paused: false,
    );

    playback.value = value;
    playback.value = const QuranLiveHighlight(
      ayahKey: AyahKey(1, 1),
      memorizationPhase: QuranMemorizationPhase.listening,
      paused: false,
    );

    expect(notifications, 1);
    playback.dispose();
  });

  testWidgets(
    'playback progression, phases, pause, stop, and selection coexist',
    (tester) async {
      final playback = _CountingHighlightListenable();
      await _pumpReader(tester, playback);

      playback.value = const QuranLiveHighlight(
        ayahKey: AyahKey(1, 1),
        memorizationPhase: QuranMemorizationPhase.listening,
        paused: false,
      );
      await tester.pump();
      expect(_visibleLivePainter(tester).highlightRects, hasLength(2));
      expect(_visibleSelectionPainter(tester).selected, const AyahKey(1, 2));

      playback.value = const QuranLiveHighlight(
        ayahKey: AyahKey(1, 3),
        memorizationPhase: QuranMemorizationPhase.userResponse,
        paused: false,
      );
      await tester.pump();
      expect(_visibleLivePainter(tester).highlightRects, hasLength(1));
      expect(
        find.byKey(const ValueKey('quran-user-response-status')),
        findsOneWidget,
      );
      expect(find.text('دورك الآن — ردّد الآية'), findsOneWidget);

      playback.value = const QuranLiveHighlight(
        ayahKey: AyahKey(1, 3),
        memorizationPhase: QuranMemorizationPhase.userResponse,
        paused: true,
      );
      await tester.pump();
      expect(find.text('دورك الآن — متوقف مؤقتًا'), findsOneWidget);

      playback.value = null;
      await tester.pump();
      expect(_visibleLivePainter(tester).highlightRects, isEmpty);
      expect(
        find.byKey(const ValueKey('quran-user-response-status')),
        findsNothing,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      expect(playback.listenerCount, 0);
    },
  );

  testWidgets('a playing Ayah on another page turns to its canonical page', (
    tester,
  ) async {
    final playback = _CountingHighlightListenable();
    await _pumpReader(tester, playback);
    playback.value = const QuranLiveHighlight(
      ayahKey: AyahKey(2, 1),
      memorizationPhase: QuranMemorizationPhase.listening,
      paused: false,
    );
    await tester.pumpAndSettle();

    expect(find.byType(PageView), findsOneWidget);
    expect(
      tester.widget<PageView>(find.byType(PageView)).controller!.page,
      602,
    );
    expect(_visibleLivePainter(tester).highlightRects, isNotEmpty);
  });

  testWidgets('manual browsing suspends follow and resume returns to audio', (
    tester,
  ) async {
    final playback = _CountingHighlightListenable();
    await _pumpReader(tester, playback);
    playback.value = const QuranLiveHighlight(
      ayahKey: AyahKey(1, 1),
      memorizationPhase: QuranMemorizationPhase.listening,
      paused: false,
    );
    await tester.pumpAndSettle();

    await tester.fling(find.byType(PageView), const Offset(350, 0), 1200);
    await tester.pumpAndSettle();
    expect(
      tester.widget<PageView>(find.byType(PageView)).controller!.page,
      602,
    );
    expect(find.byKey(const ValueKey('quran-resume-follow')), findsOneWidget);

    playback.value = const QuranLiveHighlight(
      ayahKey: AyahKey(1, 2),
      memorizationPhase: QuranMemorizationPhase.listening,
      paused: false,
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<PageView>(find.byType(PageView)).controller!.page,
      602,
    );

    await tester.tap(find.byKey(const ValueKey('quran-resume-follow')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<PageView>(find.byType(PageView)).controller!.page,
      603,
    );
  });

  testWidgets('disabled follow never forces a page change', (tester) async {
    final playback = _CountingHighlightListenable();
    await _pumpReader(tester, playback);
    playback.value = const QuranLiveHighlight(
      ayahKey: AyahKey(1, 1),
      memorizationPhase: QuranMemorizationPhase.listening,
      paused: false,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('quran-auto-follow-toggle')));
    await tester.pump();

    playback.value = const QuranLiveHighlight(
      ayahKey: AyahKey(2, 1),
      memorizationPhase: QuranMemorizationPhase.listening,
      paused: false,
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<PageView>(find.byType(PageView)).controller!.page,
      603,
    );

    await tester.tap(find.byKey(const ValueKey('quran-auto-follow-toggle')));
    await tester.pumpAndSettle();
  });

  testWidgets('single tap hides and restores live auxiliary overlays', (
    tester,
  ) async {
    final playback = _CountingHighlightListenable();
    await _pumpReader(tester, playback);
    playback.value = const QuranLiveHighlight(
      ayahKey: AyahKey(1, 1),
      memorizationPhase: QuranMemorizationPhase.listening,
      paused: false,
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('quran-live-translation-toggle')),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('quran-live-translation-card')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<IgnorePointer>(
            find.byKey(const ValueKey('quran-live-controls-visibility')),
          )
          .ignoring,
      isFalse,
    );

    await tester.tapAt(const Offset(200, 400));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<IgnorePointer>(
            find.byKey(const ValueKey('quran-live-controls-visibility')),
          )
          .ignoring,
      isTrue,
    );
    expect(
      find.byKey(const ValueKey('quran-live-translation-card')),
      findsNothing,
    );

    await tester.tapAt(const Offset(200, 400));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<IgnorePointer>(
            find.byKey(const ValueKey('quran-live-controls-visibility')),
          )
          .ignoring,
      isFalse,
    );
    expect(
      find.byKey(const ValueKey('quran-live-translation-toggle')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('quran-live-translation-card')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}

const _manifest = QpcV4TajweedManifest(
  packId: 'maab.qpc_v4_tajweed.research.v1',
  researchOnly: true,
  productionApproved: false,
  pageCount: 604,
  canonicalWidth: 1074,
  canonicalHeight: 1944,
  layout: 'phone-native',
  renderFingerprint:
      'qpc-v4-tajweed-phone-native-1074x1944-generated-specials-v8-indexed-png256',
  schemaVersion: 2,
);

const _displaySourceRect = Rect.fromLTRB(0, 72, 1074, 1944);

Future<void> _pumpReader(
  WidgetTester tester,
  ValueListenable<QuranLiveHighlight?> playback,
) async {
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.binding.setSurfaceSize(const Size(400, 800));
  await tester.pumpWidget(
    MaterialApp(
      theme: buildRafiqiTheme(
        palette: RafiqiPalette.rafiqi,
        brightness: Brightness.light,
      ),
      home: QpcV4TajweedReader(
        source: _FakePackSource(),
        manifest: _manifest,
        initialPageNumber: 1,
        initialAyahKey: const AyahKey(1, 2),
        playbackHighlightListenable: playback,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

QuranLiveHighlightPainter _visibleLivePainter(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((paint) => paint.painter)
    .whereType<QuranLiveHighlightPainter>()
    .firstWhere((painter) => painter.transform.destinationRect.width > 0);

AyahHighlightPainter _visibleSelectionPainter(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((paint) => paint.painter)
    .whereType<AyahHighlightPainter>()
    .firstWhere(
      (painter) =>
          painter.transform.destinationRect.width > 0 &&
          painter.selected != null,
    );

QpcPageGeometry _geometry(int pageNumber) {
  final pageOne = pageNumber == 1;
  final pageTwo = pageNumber == 2;
  final first = pageOne
      ? WordKey(1, 1, 1)
      : pageTwo
      ? WordKey(2, 1, 1)
      : WordKey(3, 1, 1);
  final last = pageOne
      ? WordKey(1, 7, 1)
      : pageTwo
      ? WordKey(2, 286, 1)
      : WordKey(114, 6, 1);
  return QpcPageGeometry(
    pageNumber: pageNumber,
    imageWidth: 1074,
    imageHeight: 1800,
    canonicalWidth: 1074,
    canonicalHeight: 1944,
    cropOrigin: const Offset(0, 100),
    phoneNativeLayout: true,
    wordRegions: [
      QpcWordRegion(
        key: first,
        bounds: const QpcCanonicalRect(x: 80, y: 480, width: 200, height: 90),
      ),
      QpcWordRegion(
        key: last,
        bounds: const QpcCanonicalRect(x: 300, y: 480, width: 200, height: 90),
      ),
    ],
    ayahMarkerRegions: const [],
    ayahRegions: pageOne
        ? const [
            QpcAyahRegion(
              key: AyahKey(1, 1),
              lineBounds: [
                QpcCanonicalRect(x: 80, y: 480, width: 500, height: 90),
                QpcCanonicalRect(x: 80, y: 580, width: 500, height: 90),
              ],
            ),
            QpcAyahRegion(
              key: AyahKey(1, 2),
              lineBounds: [
                QpcCanonicalRect(x: 380, y: 480, width: 140, height: 90),
              ],
            ),
            QpcAyahRegion(
              key: AyahKey(1, 3),
              lineBounds: [
                QpcCanonicalRect(x: 80, y: 780, width: 500, height: 90),
              ],
            ),
          ]
        : pageTwo
        ? const [
            QpcAyahRegion(
              key: AyahKey(2, 1),
              lineBounds: [
                QpcCanonicalRect(x: 80, y: 480, width: 500, height: 90),
              ],
            ),
          ]
        : const [],
    visualOnlyRegions: const [],
  );
}

final class _FakePackSource implements QpcV4TajweedGeometrySource {
  @override
  Future<QpcV4TajweedManifest> loadManifest() async => _manifest;

  @override
  Future<QpcPageGeometry> loadPageGeometry(int pageNumber) async =>
      _geometry(pageNumber);

  @override
  Future<QpcPreparedPage> loadPage(int pageNumber) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 10, 10),
      Paint()..color = Colors.transparent,
    );
    final image = await recorder.endRecording().toImage(10, 10);
    final surah = pageNumber == 1
        ? const QuranSurah(number: 1, nameArabic: 'الفاتحة', ayahCount: 7)
        : const QuranSurah(number: 2, nameArabic: 'البقرة', ayahCount: 286);
    return QpcPreparedPage(
      image: image,
      geometry: _geometry(pageNumber),
      primarySurah: surah,
      juzNumber: 1,
      surahs: {surah.number: surah},
    );
  }
}

final class _CountingHighlightListenable extends ChangeNotifier
    implements ValueListenable<QuranLiveHighlight?> {
  QuranLiveHighlight? _value;
  int listenerCount = 0;

  @override
  QuranLiveHighlight? get value => _value;

  set value(QuranLiveHighlight? next) {
    if (next == _value) return;
    _value = next;
    notifyListeners();
  }

  @override
  void addListener(VoidCallback listener) {
    listenerCount++;
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    listenerCount--;
    super.removeListener(listener);
  }
}
