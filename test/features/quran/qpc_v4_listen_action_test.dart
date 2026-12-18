import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tasbeh/app/audio/application_media_controller.dart';
import 'package:tasbeh/app/audio/presentation/application_player.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/core/theme/rafiqi_palette.dart';
import 'package:tasbeh/features/quran/application/mushaf/qpc_v4_tajweed_pack_source.dart';
import 'package:tasbeh/features/quran/data/annotations/quran_annotation_store.dart';
import 'package:tasbeh/features/quran/audio/application/quran_audio_runtime.dart';
import 'package:tasbeh/features/quran/audio/application/quran_audio_preflight.dart';
import 'package:tasbeh/features/quran/audio/application/quran_playback_request.dart';
import 'package:tasbeh/features/quran/audio/domain/quran_audio_recording.dart';
import 'package:tasbeh/features/quran/audio/domain/quran_download_authorization.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/mushaf/qpc_v4_tajweed_pack.dart';
import 'package:tasbeh/features/quran/domain/navigation/quran_navigation.dart';
import 'package:tasbeh/features/quran/domain/personal/quran_personal_models.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'package:tasbeh/features/quran/presentation/qpc_v4_tajweed_reader.dart';
import 'package:tasbeh/features/quran/presentation/quran_reader_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('reader reciter selector uses the four verified recordings', () {
    expect(QuranAudioReciter.available, hasLength(4));
    expect(
      QuranAudioReciter.available.map((reciter) => reciter.editionId).toSet(),
      hasLength(4),
    );
  });

  test('ribbon drop resolver distinguishes Ayah, margin page, and invalid', () {
    final geometry = _geometry(42);
    final transform = QpcPageTransform.fit(
      sourceRect: const Rect.fromLTWH(0, 100, 1074, 1800),
      viewportRect: const Rect.fromLTWH(0, 0, 400, 800),
      nonUniform: true,
    );
    final ayah = resolveQuranRibbonDropTarget(
      geometry: geometry,
      transform: transform,
      viewportRect: transform.destinationRect,
      localPosition: transform.toScreen(const Offset(120, 520)),
    );
    final page = resolveQuranRibbonDropTarget(
      geometry: geometry,
      transform: transform,
      viewportRect: transform.destinationRect,
      localPosition: const Offset(8, 400),
    );
    final invalid = resolveQuranRibbonDropTarget(
      geometry: geometry,
      transform: transform,
      viewportRect: transform.destinationRect,
      localPosition: const Offset(200, -10),
    );

    expect(ayah?.kind, QuranRibbonDropKind.ayah);
    expect(ayah?.ayahKey, const AyahKey(1, 1));
    expect(page?.kind, QuranRibbonDropKind.page);
    expect(page?.pageNumber, 42);
    expect(invalid, isNull);
  });

  test('ribbon visual layout stays reachable at the safe QPC top margin', () {
    final geometry = _geometry(42);
    final transform = QpcPageTransform.fit(
      sourceRect: const Rect.fromLTWH(0, 100, 1074, 1800),
      viewportRect: const Rect.fromLTWH(0, 28, 320, 720),
      nonUniform: true,
    );

    final layout = resolveQuranRibbonVisualLayout(
      geometry: geometry,
      transform: transform,
      viewportRect: transform.destinationRect,
    );
    final hiddenLayout = resolveQuranRibbonVisualLayout(
      geometry: geometry,
      transform: transform,
      viewportRect: transform.destinationRect,
      controlsHidden: true,
    );

    expect(layout.visibleRibbonRect.top, transform.destinationRect.top);
    expect(
      layout.visibleRibbonRect.right,
      lessThan(transform.destinationRect.right),
    );
    expect(layout.visibleRibbonRect.height, inInclusiveRange(42, 50));
    expect(hiddenLayout.visibleRibbonRect.height, inInclusiveRange(48, 56));
    expect(
      hiddenLayout.visibleRibbonRect.height,
      greaterThan(layout.visibleRibbonRect.height),
    );
    expect(hiddenLayout.visibleRibbonRect.height, lessThan(60));
    expect(layout.handleRect.width, 48);
    expect(
      layout.handleRect.left,
      greaterThanOrEqualTo(transform.destinationRect.left),
    );
    expect(
      layout.handleRect.top,
      greaterThanOrEqualTo(transform.destinationRect.top),
    );
    expect(
      layout.handleRect.right,
      lessThanOrEqualTo(transform.destinationRect.right),
    );
    expect(
      layout.handleRect.bottom,
      lessThanOrEqualTo(transform.destinationRect.bottom),
    );
  });

  test('ribbon Ayah preview includes every multi-line geometry segment', () {
    final geometry = _multiLineGeometry(42);
    final transform = QpcPageTransform.fit(
      sourceRect: const Rect.fromLTWH(0, 100, 1074, 1800),
      viewportRect: const Rect.fromLTWH(0, 0, 400, 800),
      nonUniform: true,
    );
    final painter = QuranRibbonDragPreviewPainter(
      geometry: geometry,
      transform: transform,
      pageRect: transform.destinationRect,
      anchor: transform.destinationRect.topRight,
      endpoint: transform.toScreen(const Offset(250, 570)),
      target: const QuranRibbonDropTarget.ayah(42, AyahKey(1, 1)),
      color: const Color(0xFF376B52),
    );
    final pagePainter = QuranRibbonDragPreviewPainter(
      geometry: geometry,
      transform: transform,
      pageRect: transform.destinationRect,
      anchor: transform.destinationRect.topRight,
      endpoint: transform.destinationRect.centerRight,
      target: const QuranRibbonDropTarget.page(42),
      color: const Color(0xFF376B52),
    );

    expect(painter.ayahPreviewRects, hasLength(2));
    expect(pagePainter.ayahPreviewRects, isEmpty);
  });

  test('active reference is excluded from secondary page indicators', () {
    final first = _ribbonReference('first', colorId: 'maabGreen');
    final second = _ribbonReference('second', colorId: 'oceanBlue');

    expect(
      quranSecondaryRibbonReferences([
        first,
        second,
      ], activeReferenceId: first.id),
      [second],
    );
    expect(
      quranSecondaryRibbonReferences([
        first,
        second,
      ], activeReferenceId: second.id),
      [first],
    );
    expect(
      quranSecondaryRibbonReferences([first, second], activeReferenceId: null),
      [first, second],
    );
  });

  test('ribbon fill opacities remain in the soft translucent range', () {
    for (final opacity in [
      quranRibbonIdleOpacity,
      quranRibbonActiveOpacity,
      quranRibbonHiddenControlsOpacity,
      quranRibbonDraggingOpacity,
    ]) {
      expect(opacity, inInclusiveRange(.25, .40));
    }
  });

  testWidgets('other saved references use dots rather than ribbons', (
    tester,
  ) async {
    final reference = _ribbonReference('other', colorId: 'warmGold');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: QuranSavedReferenceDot(reference: reference)),
      ),
    );

    expect(
      find.byKey(ValueKey('quran-saved-reference-dot-${reference.id}')),
      findsOneWidget,
    );
    final decoration =
        tester
                .widget<DecoratedBox>(
                  find.byKey(
                    ValueKey('quran-saved-reference-dot-${reference.id}'),
                  ),
                )
                .decoration
            as BoxDecoration;
    expect(decoration.shape, BoxShape.circle);
    expect(find.byKey(const ValueKey('quran-ribbon-handle')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ribbon drag opens creation without selecting an Ayah', (
    tester,
  ) async {
    await _pumpReader(
      tester,
      action: _FakeAudioAction(),
      withInitialSelection: false,
    );

    await _dragRibbonToCanonical(tester, const Offset(120, 520));
    expect(find.text('إنشاء مرجع جديد'), findsOneWidget);
    expect(find.text('اسم المرجع'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('quran-ribbon-drag-preview')),
      findsNothing,
    );
    expect(_selectedAyah(tester), isNull);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('إلغاء'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('deleted active reference is not recreated by a ribbon drop', (
    tester,
  ) async {
    final (root, store, reference) =
        await tester.runAsync(() async {
              sqfliteFfiInit();
              SharedPreferences.setMockInitialValues({});
              final root = await Directory.systemTemp.createTemp(
                'maab-deleted-active-reference-',
              );
              final store = QuranAnnotationStore(
                rootProvider: () async => root,
                databaseFactory: databaseFactoryFfi,
              );
              final reference = await store.createRibbonReference(
                name: 'مرجع محذوف',
                colorId: 'maabGreen',
                pageNumber: 1,
                ayahKey: const AyahKey(1, 1),
              );
              expect(
                await store.deleteRibbonReference(
                  reference.id,
                  expectedRevision: reference.revision,
                ),
                isTrue,
              );
              return (root, store, reference);
            })
            as (Directory, QuranAnnotationStore, QuranRibbonReference);
    addTearDown(() async {
      await tester.runAsync(() async {
        await store.close();
        if (await root.exists()) await root.delete(recursive: true);
      });
    });

    await _pumpReader(
      tester,
      action: _FakeAudioAction(),
      withInitialSelection: false,
      annotationStore: store,
      activeReferenceId: reference.id,
    );
    await _dragRibbonToCanonical(tester, const Offset(120, 520));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 250)),
    );
    await tester.pump();

    expect(find.text('إنشاء مرجع جديد'), findsNothing);
    expect(find.text('هذا المرجع لم يعد متاحًا.'), findsOneWidget);
    await tester.runAsync(() async {
      expect(await store.loadRibbonReferences(), isEmpty);
    });
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
  });

  testWidgets('deleting another reference preserves the active reference', (
    tester,
  ) async {
    final (root, store, active, other) =
        await tester.runAsync(() async {
              sqfliteFfiInit();
              SharedPreferences.setMockInitialValues({});
              final root = await Directory.systemTemp.createTemp(
                'maab-preserved-active-reference-',
              );
              final store = QuranAnnotationStore(
                rootProvider: () async => root,
                databaseFactory: databaseFactoryFfi,
              );
              final active = await store.createRibbonReference(
                name: 'المرجع النشط',
                colorId: 'oceanBlue',
                pageNumber: 1,
                ayahKey: const AyahKey(1, 1),
              );
              final other = await store.createRibbonReference(
                name: 'المرجع الآخر',
                colorId: 'warmGold',
                pageNumber: 1,
                ayahKey: const AyahKey(1, 2),
              );
              expect(
                await store.deleteRibbonReference(
                  other.id,
                  expectedRevision: other.revision,
                ),
                isTrue,
              );
              return (root, store, active, other);
            })
            as (
              Directory,
              QuranAnnotationStore,
              QuranRibbonReference,
              QuranRibbonReference,
            );
    addTearDown(() async {
      await tester.runAsync(() async {
        await store.close();
        if (await root.exists()) await root.delete(recursive: true);
      });
    });

    await _pumpReader(
      tester,
      action: _FakeAudioAction(),
      withInitialSelection: false,
      annotationStore: store,
      activeReferenceId: active.id,
    );
    await _dragRibbonToCanonical(tester, const Offset(450, 730));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 250)),
    );
    await tester.pump();

    await tester.runAsync(() async {
      final moved = await store.loadRibbonReference(active.id);
      expect(moved, isNotNull);
      expect(moved!.name, active.name);
      expect(moved.colorId, active.colorId);
      expect(moved.revision, active.revision + 1);
      expect(await store.loadRibbonReference(other.id), isNull);
      expect(await store.loadRibbonReferences(), hasLength(1));
    });
    expect(find.text('إنشاء مرجع جديد'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
  });

  testWidgets('ribbon preview follows the finger and cancel clears it', (
    tester,
  ) async {
    await _pumpReader(
      tester,
      action: _FakeAudioAction(),
      withInitialSelection: false,
    );
    final transform = _ayahPainter(tester).transform;
    final pageOrigin = tester.getTopLeft(
      find
          .byWidgetPredicate(
            (widget) =>
                widget is CustomPaint &&
                widget.painter is AyahHighlightPainter &&
                (widget.painter! as AyahHighlightPainter).transform ==
                    transform,
          )
          .first,
    );
    final start = tester.getCenter(
      find.byKey(const ValueKey('quran-ribbon-handle')),
    );
    final firstDestination =
        pageOrigin + transform.toScreen(const Offset(120, 520));
    final secondDestination =
        pageOrigin + transform.toScreen(const Offset(450, 730));
    final gesture = await tester.startGesture(start);
    await gesture.moveTo(firstDestination);
    await tester.pump();
    final firstPainter =
        tester
                .widget<CustomPaint>(
                  find.byKey(const ValueKey('quran-ribbon-drag-preview')),
                )
                .painter!
            as QuranRibbonDragPreviewPainter;
    expect(firstPainter.target?.ayahKey, const AyahKey(1, 1));

    await gesture.moveTo(secondDestination);
    await tester.pump();
    final secondPainter =
        tester
                .widget<CustomPaint>(
                  find.byKey(const ValueKey('quran-ribbon-drag-preview')),
                )
                .painter!
            as QuranRibbonDragPreviewPainter;
    expect(secondPainter.endpoint, isNot(firstPainter.endpoint));
    expect(secondPainter.target?.ayahKey, const AyahKey(1, 2));

    await gesture.cancel();
    await tester.pump();
    expect(
      find.byKey(const ValueKey('quran-ribbon-drag-preview')),
      findsNothing,
    );
    expect(find.text('إنشاء مرجع جديد'), findsNothing);
    expect(_selectedAyah(tester), isNull);
  });

  testWidgets('invalid ribbon drop clears preview without creating data', (
    tester,
  ) async {
    await _pumpReader(
      tester,
      action: _FakeAudioAction(),
      withInitialSelection: false,
    );
    final start = tester.getCenter(
      find.byKey(const ValueKey('quran-ribbon-handle')),
    );
    final gesture = await tester.startGesture(start);
    await gesture.moveTo(const Offset(-20, -20));
    await tester.pump();
    final painter =
        tester
                .widget<CustomPaint>(
                  find.byKey(const ValueKey('quran-ribbon-drag-preview')),
                )
                .painter!
            as QuranRibbonDragPreviewPainter;
    expect(painter.target, isNull);
    await gesture.up();
    await tester.pumpAndSettle();

    expect(find.text('إنشاء مرجع جديد'), findsNothing);
    expect(_selectedAyah(tester), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('toolbar visibility keeps the narrow-screen ribbon anchored', (
    tester,
  ) async {
    await _pumpReader(
      tester,
      action: _FakeAudioAction(),
      surfaceSize: const Size(320, 720),
      topInset: 28,
      textScale: 1.3,
      withInitialSelection: false,
    );
    final finder = find.byKey(const ValueKey('quran-ribbon-handle-position'));
    final before = tester.getRect(finder);
    expect(before.left, greaterThanOrEqualTo(0));
    expect(before.right, lessThanOrEqualTo(320));

    await _tapCanonicalPoint(tester, const Offset(120, 520));
    final after = tester.getRect(finder);
    expect(after.topLeft, before.topLeft);
    expect(after.right, before.right);
    expect(after.height, before.height);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ribbon and tools follow the bottom bar visibility', (
    tester,
  ) async {
    await _pumpReader(
      tester,
      action: _FakeAudioAction(),
      surfaceSize: const Size(320, 720),
      topInset: 28,
      textScale: 1.3,
      withInitialSelection: false,
    );
    _expectToolbarVisibility(tester, normal: true, context: false);
    expect(
      find.byKey(const ValueKey('quran-ribbon-fabric-visible-controls')),
      findsOneWidget,
    );

    await _tapCanonicalPoint(tester, const Offset(120, 520));
    _expectToolbarVisibility(tester, normal: false, context: false);
    await _tapCanonicalPoint(tester, const Offset(120, 520));
    _expectToolbarVisibility(tester, normal: true, context: false);
    expect(
      find.byKey(const ValueKey('quran-ribbon-fabric-visible-controls')),
      findsOneWidget,
    );
    expect(find.text('إنشاء مرجع جديد'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('visible-controls ribbon retains placement alternatives', (
    tester,
  ) async {
    await _pumpReader(
      tester,
      action: _FakeAudioAction(),
      withInitialSelection: false,
    );

    await tester.tap(find.byKey(const ValueKey('quran-ribbon-handle')));
    await tester.pumpAndSettle();
    expect(find.text('مرجع للصفحة الحالية'), findsOneWidget);
    expect(find.text('مرجع لأول آية في الصفحة'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dark narrow reader hides ribbon and tools with audio bar', (
    tester,
  ) async {
    await _pumpReader(
      tester,
      action: _FakeAudioAction(),
      surfaceSize: const Size(320, 720),
      topInset: 28,
      brightness: Brightness.dark,
      withInitialSelection: false,
    );

    await _tapCanonicalPoint(tester, const Offset(120, 520));
    _expectToolbarVisibility(tester, normal: false, context: false);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'single selected Ayah exposes Listen and dispatches its canonical key',
    (tester) async {
      final action = _FakeAudioAction();
      await _pumpReader(tester, action: action);

      expect(find.byKey(const ValueKey('quran-primary-play')), findsOneWidget);
      expect(find.byIcon(Icons.copy_rounded), findsOneWidget);
      expect(find.byIcon(Icons.edit_note_rounded), findsOneWidget);
      expect(find.text('مشاركة'), findsNothing);
      expect(find.text('رجوع'), findsNothing);

      await _tapContextListen(tester);
      expect(find.text('الآية المحددة'), findsOneWidget);
      expect(find.text('السورة من الآية المحددة'), findsOneWidget);
      expect(find.text('الربع الحالي'), findsNothing);
      await tester.tap(find.text('الآية المحددة'));
      await tester.pumpAndSettle();

      expect(action.requested, const AyahKey(1, 1));
      expect(action.request?.type, QuranPlaybackRequestType.singleAyah);
      expect(action.callCount, 1);
    },
  );

  testWidgets('multi-Ayah selection dispatches the full range from its sheet', (
    tester,
  ) async {
    final action = _FakeAudioAction();
    await _pumpReader(tester, action: action);

    await _tapCanonical(tester, const Offset(450, 730));

    await _tapContextListen(tester);
    expect(find.text('الآيات المحددة'), findsOneWidget);
    await tester.tap(find.text('الآيات المحددة'));
    await tester.pumpAndSettle();
    expect(action.callCount, 1);
    expect(action.request?.type, QuranPlaybackRequestType.selectedRange);
    expect(action.request?.start, const AyahKey(1, 1));
    expect(action.request?.end, const AyahKey(1, 2));
  });

  testWidgets('Listen prevents duplicate loading requests and reports errors', (
    tester,
  ) async {
    final action = _FakeAudioAction()..pending = Completer<bool>();
    await _pumpReader(tester, action: action);

    await _tapContextListen(tester);
    await tester.tap(find.text('الآية المحددة'));
    await tester.pump();

    expect(action.callCount, 1);
    expect(find.byKey(const ValueKey('quran-primary-play')), findsOneWidget);

    action.completeWithError('تعذر تنزيل التلاوة الآن.');
    await tester.pumpAndSettle();

    expect(action.callCount, 1);
    expect(find.text('تعذر تنزيل التلاوة الآن.'), findsOneWidget);
    expect(find.byKey(const ValueKey('quran-primary-play')), findsOneWidget);
  });

  testWidgets('release configuration omits the prototype Listen action', (
    tester,
  ) async {
    final action = _FakeAudioAction();
    await _pumpReader(
      tester,
      action: quranPrototypeAudioEnabled(isReleaseMode: true) ? action : null,
    );

    expect(quranPrototypeAudioEnabled(isReleaseMode: true), isFalse);
    expect(find.byKey(const ValueKey('quran-primary-play')), findsNothing);
  });

  testWidgets(
    'navigation target uses temporary focus without selection toolbar',
    (tester) async {
      await _pumpReader(
        tester,
        action: null,
        withInitialSelection: false,
        navigationFocus: const AyahKey(1, 1),
        settle: false,
      );
      final focus = find.byKey(const ValueKey('quran-navigation-focus'));
      expect(focus, findsOneWidget);
      expect(
        (tester.widget<CustomPaint>(focus).painter! as AyahHighlightPainter)
            .selected,
        isNotNull,
      );
      expect(find.byKey(const ValueKey('mushaf-selection-more')), findsNothing);

      await tester.pump(const Duration(seconds: 3));
      expect(
        (tester.widget<CustomPaint>(focus).painter! as AyahHighlightPainter)
            .selected,
        isNull,
      );
    },
  );

  testWidgets('reader preserves the top cutout safe area', (tester) async {
    await _pumpReader(
      tester,
      action: null,
      withInitialSelection: false,
      topInset: 32,
    );
    final painter = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((paint) => paint.painter)
        .whereType<AyahHighlightPainter>()
        .firstWhere((value) => value.transform.destinationRect.width > 0);
    expect(painter.transform.destinationRect.top, greaterThanOrEqualTo(32));
    expect(tester.takeException(), isNull);
  });

  testWidgets('no selection offers supported scopes and hides missing Rub', (
    tester,
  ) async {
    final action = _FakeAudioAction();
    await _pumpReader(tester, action: action, withInitialSelection: false);

    final listen = find.byKey(const ValueKey('quran-primary-play'));
    expect(listen, findsOneWidget);
    await tester.tap(listen);
    await tester.pumpAndSettle();

    expect(find.textContaining('السورة كاملة'), findsOneWidget);
    expect(find.textContaining('الصفحة الحالية'), findsOneWidget);
    expect(find.text('الجزء الحالي'), findsOneWidget);
    expect(find.text('الربع الحالي'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('مخصص'),
      180,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('القرآن كاملًا من هنا'), findsOneWidget);
    expect(find.text('مخصص'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('الصفحة الحالية'),
      -180,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.textContaining('الصفحة الحالية'));
    await tester.pumpAndSettle();
    expect(action.request?.type, QuranPlaybackRequestType.currentPage);
    expect(action.request?.pageNumber, 1);
    expect(action.request?.pageAyahs, const [AyahKey(1, 1), AyahKey(1, 2)]);
  });

  testWidgets(
    'boundary lookup failure reports Arabic feedback without escape',
    (tester) async {
      await _pumpReader(
        tester,
        action: _FakeAudioAction(),
        repository: const _ThrowingBoundaryRepository(),
      );

      await _tapContextListen(tester);

      expect(
        find.text('تعذر تجهيز خيارات الاستماع. حاول مرة أخرى.'),
        findsOneWidget,
      );
      expect(find.text('الاستماع إلى'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('compact RTL contextual toolbar does not overflow or scroll', (
    tester,
  ) async {
    await _pumpReader(
      tester,
      action: _FakeAudioAction(),
      surfaceSize: const Size(320, 640),
    );

    expect(find.byKey(const ValueKey('mushaf-selection-more')), findsOneWidget);
    expect(find.text('مشاركة'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'primary reader controls stay visible at 320dp RTL with large dark text',
    (tester) async {
      await _pumpReader(
        tester,
        action: _FakeAudioAction(),
        withInitialSelection: false,
        surfaceSize: const Size(320, 640),
        textScale: 1.3,
        brightness: Brightness.dark,
      );

      expect(
        find.byKey(const ValueKey('quran-primary-reciter')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('quran-primary-play')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('quran-floating-tools-button')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('quran-primary-more')), findsNothing);
      expect(find.text('المزيد'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'active Quran audio transforms the same 320dp bar with transport controls',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var previousCalls = 0;
      var nextCalls = 0;
      var mediaInfoCalls = 0;
      var stopCalls = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildRafiqiTheme(
            palette: RafiqiPalette.rafiqi,
            brightness: Brightness.dark,
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: child!,
            ),
          ),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: QuranReaderPrimaryAudioBar(
                reciterName: 'مشاري العفاسي',
                reciterEnabled: true,
                loading: false,
                playing: true,
                playbackActive: true,
                currentTitle: 'الآية ٢٥٥',
                currentSubtitle: 'البقرة · مشاري العفاسي',
                canPrevious: true,
                canNext: true,
                onMediaInfo: () async => mediaInfoCalls++,
                onPlay: () {},
                onStop: () => stopCalls++,
                onPrevious: () => previousCalls++,
                onNext: () => nextCalls++,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(
        find.byKey(const ValueKey('quran-reader-unified-audio-bar')),
        findsOneWidget,
      );
      expect(find.text('الآية ٢٥٥'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('quran-primary-previous')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('quran-primary-next')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('quran-primary-previous')));
      await tester.tap(find.byKey(const ValueKey('quran-primary-next')));
      await tester.tap(find.byKey(const ValueKey('quran-primary-reciter')));
      await tester.tap(find.byKey(const ValueKey('quran-primary-stop')));
      expect(previousCalls, 1);
      expect(nextCalls, 1);
      expect(mediaInfoCalls, 1);
      expect(stopCalls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('idle reader media info retains reciter-picker behavior', (
    tester,
  ) async {
    var pickerCalls = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: QuranReaderPrimaryAudioBar(
              reciterName: 'مشاري العفاسي',
              reciterEnabled: true,
              loading: false,
              playing: false,
              playbackActive: false,
              currentTitle: null,
              currentSubtitle: null,
              canPrevious: false,
              canNext: false,
              onMediaInfo: () async => pickerCalls++,
              onPlay: () {},
              onStop: () {},
              onPrevious: () {},
              onNext: () {},
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('quran-primary-reciter')));
    expect(pickerCalls, 1);
    expect(find.byKey(const ValueKey('quran-primary-stop')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final playing in [true, false]) {
    testWidgets(
      '${playing ? 'playing' : 'paused'} reader media info opens shared Full Player',
      (tester) async {
        final controller = _ReaderPlayerController(playing: playing);
        addTearDown(controller.dispose);
        late BuildContext hostContext;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Builder(
              builder: (context) {
                hostContext = context;
                return Scaffold(
                  body: Align(
                    alignment: Alignment.bottomCenter,
                    child: QuranReaderPrimaryAudioBar(
                      reciterName: 'مشاري العفاسي',
                      reciterEnabled: true,
                      loading: false,
                      playing: playing,
                      playbackActive: true,
                      currentTitle: 'الآية ٢٥٥',
                      currentSubtitle: 'البقرة · مشاري العفاسي',
                      canPrevious: false,
                      canNext: false,
                      onMediaInfo: () => showApplicationFullPlayer(
                        context: hostContext,
                        controller: controller,
                      ),
                      onPlay: () {},
                      onStop: () {},
                      onPrevious: () {},
                      onNext: () {},
                    ),
                  ),
                );
              },
            ),
          ),
        );

        await tester.tap(find.byKey(const ValueKey('quran-primary-reciter')));
        await tester.pumpAndSettle();

        expect(find.byKey(applicationFullPlayerKey), findsOneWidget);
        expect(find.text('الآية ٢٥٥'), findsWidgets);
        expect(controller.playCalls, 0);
        expect(controller.position, const Duration(seconds: 17));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('repeated media-info taps launch only one action', (
    tester,
  ) async {
    final gate = Completer<void>();
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: QuranReaderPrimaryAudioBar(
            reciterName: 'الحصري',
            reciterEnabled: true,
            loading: false,
            playing: true,
            playbackActive: true,
            currentTitle: 'الآية ١',
            currentSubtitle: 'الفاتحة · الحصري',
            canPrevious: false,
            canNext: false,
            onMediaInfo: () {
              calls += 1;
              return gate.future;
            },
            onPlay: () {},
            onStop: () {},
            onPrevious: () {},
            onNext: () {},
          ),
        ),
      ),
    );

    final target = find.byKey(const ValueKey('quran-primary-reciter'));
    await tester.tap(target);
    await tester.tap(target);
    expect(calls, 1);
    gate.complete();
    await tester.pump();
  });

  testWidgets(
    'reader uses one floating tools button and audio-only green bar',
    (tester) async {
      await _pumpReader(
        tester,
        action: _FakeAudioAction(),
        withInitialSelection: false,
      );
      final context = tester.element(
        find.byKey(const ValueKey('quran-floating-tools-button')),
      );
      final primary = context.appColors.primary;
      final tools = tester.widget<Material>(
        find.byKey(const ValueKey('quran-floating-tools-button')),
      );
      final bottom = tester.widget<Material>(
        find.byKey(const ValueKey('quran-bottom-surface')),
      );
      final toolsRect = tester.getRect(
        find.byKey(const ValueKey('quran-floating-tools-button')),
      );
      final ribbonRect = tester.getRect(
        find.byKey(const ValueKey('quran-ribbon-handle')),
      );
      final ribbonPaint = tester.widget<CustomPaint>(
        find.byKey(const ValueKey('quran-ribbon-fabric-visible-controls')),
      );
      final ribbonColor = (ribbonPaint.painter as dynamic).color as Color;

      expect(find.byKey(const ValueKey('quran-top-surface')), findsNothing);
      expect(find.byKey(const ValueKey('mushaf-top-index')), findsNothing);
      expect(find.byKey(const ValueKey('mushaf-top-save-page')), findsNothing);
      expect(toolsRect.left, 12);
      expect((toolsRect.top - ribbonRect.top).abs(), lessThanOrEqualTo(8));
      expect(tools.color, bottom.color);
      expect(ribbonColor, bottom.color);
      expect(bottom.color?.withValues(alpha: 1), primary);
      expect(bottom.color!.a, lessThan(1));
    },
  );

  testWidgets('opening tools overlay never changes Quran page bounds', (
    tester,
  ) async {
    await _pumpReader(
      tester,
      action: _FakeAudioAction(),
      withInitialSelection: false,
      surfaceSize: const Size(360, 720),
      textScale: 1.3,
    );

    final pageView = find.byType(PageView);
    final pageBounds = tester.getRect(pageView);
    final painterBounds = _ayahPainter(tester).transform.destinationRect;

    await tester.tap(find.byKey(const ValueKey('quran-floating-tools-button')));
    await tester.pumpAndSettle();
    expect(tester.getRect(pageView), pageBounds);
    expect(_ayahPainter(tester).transform.destinationRect, painterBounds);

    await tester.tap(find.byKey(const ValueKey('quran-floating-tools-button')));
    await tester.pumpAndSettle();
    expect(tester.getRect(pageView), pageBounds);
    expect(_ayahPainter(tester).transform.destinationRect, painterBounds);
    expect(tester.takeException(), isNull);
  });

  testWidgets('normal toolbars hide and show together on empty-area taps', (
    tester,
  ) async {
    await _pumpReader(
      tester,
      action: _FakeAudioAction(),
      withInitialSelection: false,
    );

    _expectToolbarVisibility(tester, normal: true, context: false);
    await tester.tapAt(const Offset(20, 120));
    await tester.pumpAndSettle();
    _expectToolbarVisibility(tester, normal: false, context: false);

    await tester.tapAt(const Offset(20, 120));
    await tester.pumpAndSettle();
    _expectToolbarVisibility(tester, normal: true, context: false);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Ayah tap toggles controls without initiating selection', (
    tester,
  ) async {
    await _pumpReader(
      tester,
      action: _FakeAudioAction(),
      withInitialSelection: false,
    );

    await _tapCanonicalPoint(tester, const Offset(120, 520));
    _expectToolbarVisibility(tester, normal: false, context: false);
    expect(_selectedAyah(tester), isNull);
    expect(find.byKey(const ValueKey('quran-ribbon-handle')), findsOneWidget);

    await _tapCanonicalPoint(tester, const Offset(120, 520));
    _expectToolbarVisibility(tester, normal: true, context: false);
    expect(_selectedAyah(tester), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tap after long press extends the selected Ayah range', (
    tester,
  ) async {
    await _pumpReader(tester, action: _FakeAudioAction());

    expect(_selectedAyah(tester), const AyahKey(1, 1));
    await _tapCanonicalPoint(tester, const Offset(450, 730));
    final painter = _ayahPainter(tester);
    expect(painter.anchorAyahKey, const AyahKey(1, 1));
    expect(painter.extentAyahKey, const AyahKey(1, 2));
    _expectToolbarVisibility(tester, normal: false, context: true);
  });

  testWidgets('page swipe does not create an Ayah context selection', (
    tester,
  ) async {
    await _pumpReader(
      tester,
      action: _FakeAudioAction(),
      withInitialSelection: false,
    );
    expect(find.byKey(const ValueKey('quran-ribbon-handle')), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(320, 0));
    await tester.pumpAndSettle();
    expect(_selectedAyah(tester), isNull);
    expect(find.byKey(const ValueKey('quran-ribbon-handle')), findsOneWidget);
    _expectToolbarVisibility(tester, normal: true, context: false);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'floating tools menu keeps order, dismisses safely, and invokes callbacks',
    (tester) async {
      var searches = 0;
      var jumps = 0;
      await _pumpReader(
        tester,
        action: _FakeAudioAction(),
        withInitialSelection: false,
        onOpenSearch: () => searches++,
        onRequestQuickJump: () async {
          jumps++;
          return null;
        },
      );

      final tools = find.byKey(const ValueKey('quran-floating-tools-button'));
      expect(tools, findsOneWidget);
      expect(
        find.byKey(const ValueKey('quran-floating-tools-list')),
        findsNothing,
      );

      await tester.tap(tools);
      await tester.pumpAndSettle();
      const labels = [
        'فهرس القرآن',
        'حفظ علامة',
        'تمييز',
        'تفسير',
        'ترجمة',
        'معاني الكلمات',
        'أحكام التجويد',
        'البحث',
        'الانتقال السريع',
        'دعاء ختم القرآن',
      ];
      final list = find.byKey(const ValueKey('quran-floating-tools-list'));
      final tooltips = tester
          .widgetList<Tooltip>(
            find.descendant(of: list, matching: find.byType(Tooltip)),
          )
          .toList();
      expect(tooltips, hasLength(10));
      expect(
        tooltips.map((tooltip) => tooltip.message!.split('،').first),
        orderedEquals(labels),
      );
      expect(
        find.descendant(of: list, matching: find.byType(Icon)),
        findsNWidgets(10),
      );
      expect(find.text('أدوات المصحف'), findsNothing);
      expect(find.text('هنا أدوات القراءة والتدبر'), findsNothing);
      expect(find.text('فهرس القرآن'), findsNothing);
      expect(find.text('مشاركة'), findsNothing);
      final rail = tester.widget<Material>(
        find.ancestor(of: list, matching: find.byType(Material)).first,
      );
      expect(rail.color!.a, greaterThan(.9));
      expect(
        tester
            .getSize(find.byKey(const ValueKey('quran-floating-tools-rail')))
            .height,
        closeTo(490, 1),
      );
      final tajweedTap = tester.widget<InkWell>(
        find
            .descendant(
              of: find.byWidgetPredicate(
                (widget) =>
                    widget is Tooltip &&
                    widget.message?.startsWith('أحكام التجويد') == true,
              ),
              matching: find.byType(InkWell),
            )
            .first,
      );
      expect(tajweedTap.onTap, isNotNull);

      await tester.tap(tools);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('quran-floating-tools-list')),
        findsNothing,
      );

      await tester.tap(tools);
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(200, 400));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('quran-floating-tools-list')),
        findsNothing,
      );
      expect(_selectedAyah(tester), isNull);

      await tester.tap(tools);
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .descendant(
              of: find.byWidgetPredicate(
                (widget) => widget is Tooltip && widget.message == 'البحث',
              ),
              matching: find.byType(InkWell),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(searches, 1);
      expect(
        find.byKey(const ValueKey('quran-floating-tools-list')),
        findsNothing,
      );

      await tester.tap(tools);
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .descendant(
              of: find.byWidgetPredicate(
                (widget) =>
                    widget is Tooltip && widget.message == 'الانتقال السريع',
              ),
              matching: find.byType(InkWell),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(jumps, 1);
      expect(
        find.byKey(const ValueKey('quran-floating-tools-list')),
        findsNothing,
      );

      await tester.tap(tools);
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Tajweed guide opens with eight entries and leaves page bounds unchanged',
    (tester) async {
      await _pumpReader(
        tester,
        action: _FakeAudioAction(),
        withInitialSelection: false,
      );

      final pageView = find.byType(PageView);
      final pageBounds = tester.getRect(pageView);
      final painterBounds = _ayahPainter(tester).transform.destinationRect;
      final tools = find.byKey(const ValueKey('quran-floating-tools-button'));

      await tester.tap(tools);
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .descendant(
              of: find.byWidgetPredicate(
                (widget) =>
                    widget is Tooltip && widget.message == 'أحكام التجويد',
              ),
              matching: find.byType(InkWell),
            )
            .first,
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('quran-floating-tools-list')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('quran-tajweed-guide-dialog')),
        findsOneWidget,
      );
      expect(find.text('دليل ألوان التجويد'), findsOneWidget);
      for (var index = 0; index < 8; index++) {
        expect(
          find.byKey(ValueKey('quran-tajweed-guide-entry-$index')),
          findsOneWidget,
        );
      }
      expect(tester.getRect(pageView), pageBounds);
      expect(_ayahPainter(tester).transform.destinationRect, painterBounds);

      await tester.tap(
        find.byKey(const ValueKey('quran-tajweed-guide-close')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('quran-tajweed-guide-dialog')),
        findsNothing,
      );
      expect(tester.getRect(pageView), pageBounds);
      expect(_ayahPainter(tester).transform.destinationRect, painterBounds);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('selection bar exposes save highlight copy more and close', (
    tester,
  ) async {
    await _pumpReader(
      tester,
      action: _FakeAudioAction(),
      surfaceSize: const Size(320, 640),
      textScale: 1.3,
    );

    expect(find.byKey(const ValueKey('mushaf-selection-save')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('mushaf-selection-highlight')),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.copy_rounded), findsOneWidget);
    expect(find.byKey(const ValueKey('mushaf-selection-more')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('mushaf-selection-close')),
      findsOneWidget,
    );
    expect(find.text('مشاركة'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('mushaf-selection-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mushaf-selection-more')), findsNothing);
    expect(find.byKey(const ValueKey('quran-primary-play')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('uncached scope requires explicit consent before playback', (
    tester,
  ) async {
    final action = _FakeAudioAction(fullyCached: false);
    await _pumpReader(tester, action: action);

    await _tapContextListen(tester);
    await tester.tap(find.text('الآية المحددة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('تجهيز التلاوة'), findsOneWidget);
    expect(find.text('الحجم الإجمالي غير معروف بدقة'), findsOneWidget);
    expect(find.textContaining('الحجم الكامل بدقة'), findsOneWidget);
    expect(find.text('10 MB'), findsNothing);
    expect(find.text('25 MB'), findsNothing);
    expect(find.text('50 MB'), findsNothing);
    expect(action.callCount, 0);
    expect(action.authorization, isNull);

    await tester.ensureVisible(find.text('إلغاء'));
    await tester.tap(find.text('إلغاء'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(action.callCount, 0);
    expect(action.authorization, isNull);
  });

  testWidgets('exact trusted metadata is labeled as download size', (
    tester,
  ) async {
    final action = _FakeAudioAction(fullyCached: false, exactSizeBytes: 146830);
    await _pumpReader(tester, action: action);

    await _tapContextListen(tester);
    await tester.tap(find.text('الآية المحددة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('حجم التنزيل'), findsOneWidget);
    expect(find.text('0.15 MB'), findsOneWidget);
    expect(find.text('الحجم الإجمالي غير معروف بدقة'), findsNothing);
  });

  testWidgets('confirmation authorizes the exact range without a byte cap', (
    tester,
  ) async {
    final action = _FakeAudioAction(fullyCached: false);
    await _pumpReader(tester, action: action);

    await _tapContextListen(tester);
    await tester.tap(find.text('الآية المحددة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.ensureVisible(find.text('تنزيل وبدء الاستماع'));
    await tester.tap(find.text('تنزيل وبدء الاستماع'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(action.callCount, 1);
    expect(action.authorization?.snapshot.start, const AyahKey(1, 1));
    expect(action.authorization?.snapshot.end, const AyahKey(1, 1));
  });
}

void _expectToolbarVisibility(
  WidgetTester tester, {
  required bool normal,
  required bool context,
}) {
  expect(
    tester
        .widget<IgnorePointer>(
          find.byKey(const ValueKey('quran-normal-bottom-visibility')),
        )
        .ignoring,
    !normal,
  );
  expect(
    tester
        .widget<IgnorePointer>(
          find.byKey(const ValueKey('quran-tools-visibility')),
        )
        .ignoring,
    !normal,
  );
  expect(
    tester
        .widget<IgnorePointer>(
          find.byKey(const ValueKey('quran-ribbon-visibility')),
        )
        .ignoring,
    !normal,
  );
  expect(
    tester
        .widget<IgnorePointer>(
          find.byKey(const ValueKey('quran-context-toolbar-visibility')),
        )
        .ignoring,
    !context,
  );
  expect(
    tester
        .widget<IgnorePointer>(
          find.byKey(const ValueKey('quran-live-controls-visibility')),
        )
        .ignoring,
    !normal,
  );
}

AyahHighlightPainter _ayahPainter(WidgetTester tester) {
  final painters = tester
      .widgetList<CustomPaint>(find.byType(CustomPaint))
      .map((paint) => paint.painter)
      .whereType<AyahHighlightPainter>()
      .where((painter) => painter.transform.destinationRect.width > 0)
      .toList();
  return painters.where((painter) => painter.selected != null).firstOrNull ??
      painters.first;
}

AyahKey? _selectedAyah(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((paint) => paint.painter)
    .whereType<AyahHighlightPainter>()
    .map((painter) => painter.selected)
    .whereType<AyahKey>()
    .firstOrNull;

Future<void> _tapCanonicalPoint(WidgetTester tester, Offset point) async {
  final paint = tester
      .widgetList<CustomPaint>(find.byType(CustomPaint))
      .firstWhere(
        (widget) =>
            widget.painter is AyahHighlightPainter &&
            (widget.painter! as AyahHighlightPainter)
                    .transform
                    .destinationRect
                    .width >
                0,
      );
  final painter = paint.painter! as AyahHighlightPainter;
  await tester.tapAt(
    tester.getTopLeft(
          find.byWidgetPredicate((widget) => identical(widget, paint)),
        ) +
        painter.transform.toScreen(point),
  );
  await tester.pumpAndSettle();
}

Future<void> _dragRibbonToCanonical(WidgetTester tester, Offset point) async {
  final paint = tester
      .widgetList<CustomPaint>(find.byType(CustomPaint))
      .firstWhere(
        (widget) =>
            widget.painter is AyahHighlightPainter &&
            (widget.painter! as AyahHighlightPainter)
                    .transform
                    .destinationRect
                    .width >
                0,
      );
  final painter = paint.painter! as AyahHighlightPainter;
  final destination =
      tester.getTopLeft(
        find.byWidgetPredicate((widget) => identical(widget, paint)),
      ) +
      painter.transform.toScreen(point);
  final start = tester.getCenter(
    find.byKey(const ValueKey('quran-ribbon-handle')),
  );
  await tester.dragFrom(start, destination - start);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 700));
}

Future<void> _tapContextListen(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('mushaf-selection-more')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('استماع'));
  await tester.pumpAndSettle();
}

Future<void> _tapCanonical(WidgetTester tester, Offset point) async {
  final paint = tester
      .widgetList<CustomPaint>(find.byType(CustomPaint))
      .firstWhere(
        (widget) =>
            widget.painter is AyahHighlightPainter &&
            (widget.painter! as AyahHighlightPainter).selected != null &&
            (widget.painter! as AyahHighlightPainter)
                    .transform
                    .destinationRect
                    .width >
                0,
      );
  final painter = paint.painter! as AyahHighlightPainter;
  final paintFinder = find.byWidgetPredicate(
    (widget) => identical(widget, paint),
  );
  await tester.tapAt(
    tester.getTopLeft(paintFinder) + painter.transform.toScreen(point),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpReader(
  WidgetTester tester, {
  required QuranAyahAudioAction? action,
  Size surfaceSize = const Size(400, 800),
  bool withInitialSelection = true,
  AyahKey? navigationFocus,
  bool settle = true,
  double topInset = 0,
  double textScale = 1,
  Brightness brightness = Brightness.light,
  VoidCallback? onOpenSearch,
  Future<QuranNavigationTarget?> Function()? onRequestQuickJump,
  QuranRepository repository = const _FixtureRepository(),
  QuranAnnotationStore? annotationStore,
  String? activeReferenceId,
}) async {
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.binding.setSurfaceSize(surfaceSize);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildRafiqiTheme(
        palette: RafiqiPalette.rafiqi,
        brightness: brightness,
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          padding: EdgeInsets.only(top: topInset),
          viewPadding: EdgeInsets.only(top: topInset),
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: Scaffold(
        body: Directionality(
          textDirection: TextDirection.rtl,
          child: QpcV4TajweedReader(
            source: _FakePackSource(),
            manifest: _manifest,
            initialPageNumber: 1,
            initialAyahKey: navigationFocus,
            activeReferenceId: activeReferenceId,
            repository: repository,
            annotationStore: annotationStore,
            audioAction: action,
            onOpenSearch: onOpenSearch,
            onRequestQuickJump: onRequestQuickJump,
          ),
        ),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
  }
  if (withInitialSelection) {
    final painter = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((paint) => paint.painter)
        .whereType<AyahHighlightPainter>()
        .firstWhere((value) => value.transform.destinationRect.width > 0);
    final detector = tester
        .widgetList<GestureDetector>(find.byType(GestureDetector))
        .firstWhere(
          (widget) => widget.onTapUp != null && widget.onLongPressStart != null,
        );
    detector.onLongPressStart!(
      LongPressStartDetails(
        localPosition: painter.transform.toScreen(const Offset(120, 520)),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((paint) => paint.painter)
          .whereType<AyahHighlightPainter>()
          .where((value) => value.selected != null),
      isNotEmpty,
    );
  }
}

final class _ReaderPlayerController extends ChangeNotifier
    implements ApplicationMediaController {
  _ReaderPlayerController({required bool playing}) : _playing = playing;

  bool _playing;
  int playCalls = 0;
  final ValueNotifier<Duration> _position = ValueNotifier(
    const Duration(seconds: 17),
  );

  @override
  bool get isActive => true;
  @override
  bool get isPlaying => _playing;
  @override
  Duration get position => _position.value;
  @override
  ValueListenable<Duration> get positionListenable => _position;
  @override
  double get speed => 1;
  @override
  ApplicationMediaMetadata get metadata => const ApplicationMediaMetadata(
    id: 'quran:2:255',
    title: 'الآية ٢٥٥',
    album: 'البقرة',
    artist: 'مشاري العفاسي',
    duration: Duration(minutes: 1),
  );
  @override
  List<ApplicationMediaMetadata> get queue => [metadata];
  @override
  int get queueIndex => 0;
  @override
  ApplicationMediaCapabilities get capabilities =>
      const ApplicationMediaCapabilities(
        canPlay: true,
        canPause: true,
        canStop: true,
      );

  @override
  Future<void> play() async {
    playCalls += 1;
    _playing = true;
    notifyListeners();
  }

  @override
  Future<void> pause() async {
    _playing = false;
    notifyListeners();
  }

  @override
  Future<void> seek(Duration position) async => _position.value = position;
  @override
  Future<void> setSpeed(double speed) async {}
  @override
  Future<void> skipToNext() async {}
  @override
  Future<void> skipToPrevious() async {}
  @override
  Future<void> stop() async {}

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }
}

final class _FakeAudioAction extends ChangeNotifier
    implements QuranAyahAudioAction {
  _FakeAudioAction({this.fullyCached = true, this.exactSizeBytes});

  final bool fullyCached;
  final int? exactSizeBytes;
  int callCount = 0;
  AyahKey? requested;
  QuranPlaybackRequest? request;
  Completer<bool>? pending;
  QuranRepository? _repository;
  QuranDownloadAuthorization? authorization;

  @override
  AyahKey? loadingAyah;
  @override
  AyahKey? errorAyah;
  @override
  String? errorMessage;

  @override
  int get preparationTotalCount => 1;

  @override
  int get preparationReadyCount => loadingAyah == null ? 1 : 0;

  @override
  int get preparationReceivedBytes => 0;

  @override
  void cancelDownload() {
    loadingAyah = null;
    authorization?.cancel();
    notifyListeners();
  }

  @override
  Future<bool> playAyah(QuranRepository repository, AyahKey ayahKey) async {
    callCount++;
    requested = ayahKey;
    final activeRequest = pending;
    if (activeRequest == null) return true;
    loadingAyah = ayahKey;
    notifyListeners();
    final result = await activeRequest.future;
    loadingAyah = null;
    notifyListeners();
    return result;
  }

  @override
  Future<bool> playRequest(
    QuranRepository repository,
    QuranPlaybackRequest request,
  ) {
    this.request = request;
    return playAyah(repository, request.start);
  }

  @override
  Future<QuranAudioPreflight> prepareRequest(
    QuranRepository repository,
    QuranPlaybackRequest request,
  ) async {
    this.request = request;
    _repository = repository;
    final sequence = await const QuranPlaybackRequestResolver().resolve(
      repository,
      request,
    );
    return QuranAudioPreflight(
      requestId: 'widget-test',
      sequence: sequence,
      cachedRecordings: fullyCached
          ? {
              for (var index = 0; index < sequence.items.length; index++)
                index: CachedQuranAudioRecording(
                  recording: QuranAudioRecording(
                    ayahKey: sequence.items[index].ayahKey,
                    globalAyahNumber: sequence.items[index].globalAyahNumber,
                  ),
                  fileUri: Uri.file(
                    'cached-${sequence.items[index].globalAyahNumber}.mp3',
                  ),
                  sha256: 'test',
                  sizeBytes: 2048,
                ),
            }
          : const {},
      knownMissingBytes: exactSizeBytes == null
          ? const {}
          : {
              for (final item in sequence.items)
                QuranAudioRecording(
                  ayahKey: item.ayahKey,
                  globalAyahNumber: item.globalAyahNumber,
                ).identity: exactSizeBytes!,
            },
    );
  }

  @override
  Future<bool> playPrepared(
    QuranAudioPreflight preflight, {
    QuranDownloadAuthorization? authorization,
  }) {
    this.authorization = authorization;
    return playAyah(_repository!, preflight.sequence.items.first.ayahKey);
  }

  void completeWithError(String message) {
    errorAyah = requested;
    errorMessage = message;
    pending!.complete(false);
  }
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

final class _FakePackSource implements QpcV4TajweedPackSource {
  @override
  Future<QpcV4TajweedManifest> loadManifest() async => _manifest;

  @override
  Future<QpcPreparedPage> loadPage(int pageNumber) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 10, 10),
      Paint()..color = Colors.transparent,
    );
    final image = await recorder.endRecording().toImage(10, 10);
    return QpcPreparedPage(
      image: image,
      geometry: _geometry(pageNumber),
      primarySurah: _FixtureRepository.surah,
      juzNumber: 1,
      surahs: const {1: _FixtureRepository.surah},
    );
  }
}

QpcPageGeometry _geometry(int pageNumber) => QpcPageGeometry(
  pageNumber: pageNumber,
  imageWidth: 1074,
  imageHeight: 1800,
  canonicalWidth: 1074,
  canonicalHeight: 1944,
  cropOrigin: const Offset(0, 100),
  phoneNativeLayout: true,
  wordRegions: [
    QpcWordRegion(
      key: WordKey(1, 1, 1),
      bounds: const QpcCanonicalRect(x: 100, y: 500, width: 100, height: 60),
    ),
  ],
  ayahMarkerRegions: const [
    QpcAyahMarkerRegion(
      key: AyahKey(1, 2),
      bounds: QpcCanonicalRect(x: 400, y: 700, width: 100, height: 60),
    ),
  ],
  ayahRegions: const [
    QpcAyahRegion(
      key: AyahKey(1, 1),
      lineBounds: [QpcCanonicalRect(x: 80, y: 480, width: 500, height: 90)],
    ),
    QpcAyahRegion(
      key: AyahKey(1, 2),
      lineBounds: [QpcCanonicalRect(x: 380, y: 680, width: 140, height: 90)],
    ),
  ],
  visualOnlyRegions: const [],
);

QpcPageGeometry _multiLineGeometry(int pageNumber) => QpcPageGeometry(
  pageNumber: pageNumber,
  imageWidth: 1074,
  imageHeight: 1800,
  canonicalWidth: 1074,
  canonicalHeight: 1944,
  cropOrigin: const Offset(0, 100),
  phoneNativeLayout: true,
  wordRegions: const [],
  ayahMarkerRegions: const [],
  ayahRegions: const [
    QpcAyahRegion(
      key: AyahKey(1, 1),
      lineBounds: [
        QpcCanonicalRect(x: 80, y: 480, width: 500, height: 70),
        QpcCanonicalRect(x: 120, y: 560, width: 420, height: 70),
      ],
    ),
  ],
  visualOnlyRegions: const [],
);

QuranRibbonReference _ribbonReference(String id, {required String colorId}) {
  final timestamp = DateTime.utc(2026, 11, 17);
  return QuranRibbonReference(
    id: id,
    name: 'مرجع $id',
    colorId: colorId,
    pageNumber: 1,
    createdAt: timestamp,
    updatedAt: timestamp,
    revision: 1,
  );
}

class _FixtureRepository implements QuranRepository {
  const _FixtureRepository();

  static const surah = QuranSurah(
    number: 1,
    nameArabic: 'الفاتحة',
    ayahCount: 2,
  );
  static const ayahs = [
    QuranAyah(key: AyahKey(1, 1), globalIndex: 1, textUthmani: 'الآية الأولى'),
    QuranAyah(key: AyahKey(1, 2), globalIndex: 2, textUthmani: 'الآية الثانية'),
  ];

  @override
  Future<bool> containsAyah(AyahKey key) async =>
      ayahs.any((ayah) => ayah.key == key);
  @override
  Future<QuranAyah?> getAyah(AyahKey key) async {
    for (final ayah in ayahs) {
      if (ayah.key == key) return ayah;
    }
    return null;
  }

  @override
  Future<List<QuranAyah>> getAyahRange(AyahKey start, AyahKey end) async =>
      ayahs
          .where(
            (ayah) =>
                ayah.key.compareTo(start) >= 0 && ayah.key.compareTo(end) <= 0,
          )
          .toList();
  @override
  Future<QuranHizb?> getHizb(int number) async => null;
  @override
  Future<List<QuranHizb>> getHizbs() async => const [];
  @override
  Future<QuranJuz?> getJuz(int number) async => null;
  @override
  Future<List<QuranJuz>> getJuzs() async => const [QuranJuz(1, AyahKey(1, 1))];
  @override
  Future<QuranCoreMetadata> getMetadata() => throw UnimplementedError();
  @override
  Future<QuranRubElHizb?> getRubElHizb(int number) async => null;
  @override
  Future<List<QuranRubElHizb>> getRubElHizbs() async => const [];
  @override
  Future<List<QuranSajdah>> getSajdahMarkers() async => const [];
  @override
  Future<QuranSurah?> getSurah(int surahNumber) async =>
      surahNumber == 1 ? surah : null;
  @override
  Future<List<QuranAyah>> getSurahAyahs(int surahNumber) async =>
      surahNumber == 1 ? ayahs : const [];
  @override
  Future<List<QuranSurah>> getSurahs() async => const [surah];
  @override
  Future<int?> resolveGlobalAyahIndex(AyahKey key) async =>
      (await getAyah(key))?.globalIndex;
}

final class _ThrowingBoundaryRepository extends _FixtureRepository {
  const _ThrowingBoundaryRepository();

  @override
  Future<List<QuranJuz>> getJuzs() async =>
      throw StateError('fixture boundary failure');
}
