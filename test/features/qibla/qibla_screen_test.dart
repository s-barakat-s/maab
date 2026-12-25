import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/qibla/data/pending_qibla_source.dart';
import 'package:tasbeh/features/qibla/domain/qibla_reading.dart';
import 'package:tasbeh/features/qibla/presentation/qibla_route.dart';
import 'package:tasbeh/features/qibla/presentation/qibla_screen.dart';

class _Source implements QiblaSource {
  @override
  final ValueNotifier<QiblaReading> reading = ValueNotifier(_read());

  int locations = 0, cities = 0;

  static QiblaReading _read([
    double left = 40,
    QiblaStatus status = QiblaStatus.ready,
  ]) => QiblaReading(
    status: status,
    heading: 136 - left,
    bearing: 136,
    place: 'القاهرة',
    distanceKm: 1287,
  );

  void left(double degrees) => reading.value = _read(degrees);
  void show(QiblaStatus status) => reading.value = _read(40, status);

  @override
  void requestLocation() => locations++;

  @override
  void chooseCity() => cities++;
}

Widget _app(
  Widget home, {
  bool dark = true,
  double text = 1,
  bool still = false,
}) => MaterialApp(
  theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(text), disableAnimations: still),
    child: Directionality(textDirection: TextDirection.rtl, child: child!),
  ),
  home: home,
);

Future<void> _wait(WidgetTester tester, double seconds) async {
  for (var i = 0; i < seconds * 60; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

/// Whether [text] is painted, counting every opacity above it.
double _opacityOf(WidgetTester tester, String text) => tester
    .widgetList<Opacity>(
      find.ancestor(of: find.text(text), matching: find.byType(Opacity)),
    )
    .fold(1, (all, widget) => all * widget.opacity);

/// The real letters, so that the sizes below mean something.
Future<void> _loadFonts() async {
  const files = {
    'Outfit': 'Outfit/Outfit-VariableFont_wght.ttf',
    'ThmanyahSans': 'thmanyah/sans/thmanyahsans-Medium.otf',
    'ThmanyahSerifDisplay':
        'thmanyah/serif_display/thmanyahserifdisplay-Bold.otf',
  };
  for (final MapEntry(key: family, value: path) in files.entries) {
    final bytes = File('assets/FONTS/$path').readAsBytesSync();
    await (FontLoader(
      family,
    )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('guides, arrives with one haptic, and leaves', (tester) async {
    final haptics = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') haptics.add(call);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final source = _Source();
    await tester.pumpWidget(_app(QiblaScreen(source: source)));
    await _wait(tester, 2);
    expect(_opacityOf(tester, 'اتجه لليمين'), 1);
    expect(_opacityOf(tester, 'أمامك'), 0);

    source.left(0);
    await _wait(tester, 2);
    expect(_opacityOf(tester, 'أمامك'), 1);
    expect(haptics, hasLength(1));

    source.left(-50);
    await _wait(tester, 2);
    expect(_opacityOf(tester, 'أمامك'), 0);
    expect(_opacityOf(tester, 'اتجه لليسار'), 1);
    expect(haptics, hasLength(1));
  });

  testWidgets('the location scene calls the source', (tester) async {
    final source = _Source()..show(QiblaStatus.needsLocation);
    await tester.pumpWidget(_app(QiblaScreen(source: source)));
    await _wait(tester, 2);
    await tester.tap(find.text('السماح بالموقع'));
    await tester.tap(find.text('اختيار المدينة يدويًا'));
    expect((source.locations, source.cities), (1, 1));
  });

  testWidgets('without a connected source no direction is shown', (
    tester,
  ) async {
    var actions = 0;
    await tester.pumpWidget(
      _app(QiblaScreen(source: PendingQiblaSource(onAction: () => actions++))),
    );
    await _wait(tester, 2);
    expect(find.text('أين أنت الآن؟'), findsOneWidget);
    expect(find.text('أمامك'), findsNothing);
    await tester.tap(find.text('السماح بالموقع'));
    expect(actions, 1);
  });

  testWidgets('opens out of a button and goes back', (tester) async {
    final source = _Source();
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(
              context,
            ).push(qiblaRoute(source: source, origin: const Offset(90, 80))),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await _wait(tester, 2);
    expect(find.byType(QiblaScreen), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('رجوع'));
    await _wait(tester, 1);
    expect(find.byType(QiblaScreen), findsNothing);
  });

  testWidgets('rests in the light theme and with reduced motion', (
    tester,
  ) async {
    for (final (dark, still) in [(false, false), (true, true)]) {
      final source = _Source();
      await tester.pumpWidget(
        _app(
          QiblaScreen(key: UniqueKey(), source: source),
          dark: dark,
          still: still,
        ),
      );
      await _wait(tester, 3);
      final sky = find.byType(CustomPaint).first;
      final before = tester.renderObject(sky);
      await tester.pump(const Duration(milliseconds: 16));
      expect(before.debugNeedsPaint, isFalse);
    }
  });

  const screens = {
    'small phone': Size(320, 568),
    'phone': Size(390, 844),
    'long phone': Size(412, 960),
    'phone on its side': Size(844, 390),
    'small phone on its side': Size(568, 320),
    'tablet': Size(800, 1280),
    'tablet on its side': Size(1280, 800),
  };
  for (final MapEntry(key: name, value: size) in screens.entries) {
    for (final text in [1.0, 2.0]) {
      testWidgets('$name, text x$text: nothing overflows or overlaps', (
        tester,
      ) async {
        tester.view
          ..physicalSize = size
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final source = _Source();
        await tester.pumpWidget(_app(QiblaScreen(source: source), text: text));
        await _wait(tester, 2);
        final screen = Offset.zero & size;
        void inside(Iterable<String> words) {
          Rect? above;
          for (final word in words) {
            final rect = tester.getRect(find.text(word));
            expect(screen.contains(rect.topLeft), isTrue, reason: word);
            expect(
              screen.contains(rect.bottomRight),
              isTrue,
              reason: '$word $rect',
            );
            if (above != null) {
              expect(
                rect.top,
                greaterThanOrEqualTo(above.bottom - 1),
                reason: word,
              );
            }
            above = rect;
          }
        }

        const place = ['القاهرة', 'المسافة إلى مكة 1,287 كم'];
        inside(['القبلة', 'اتجه لليمين', 'حتى يصل النور للمنتصف', ...place]);
        source.show(QiblaStatus.needsCalibration);
        await _wait(tester, 2);
        inside([
          'البوصلة تحتاج إلى ضبط',
          'حرّك هاتفك في الهواء على هذا الشكل',
          ...place,
        ]);
        source.show(QiblaStatus.noCompass);
        await _wait(tester, 2);
        inside(['جنوب شرق', 'هاتفك بلا بوصلة، فالزاوية من الشمال', ...place]);
        source.show(QiblaStatus.needsLocation);
        await _wait(tester, 2);
        inside(['نحتاج موقعك لنحدد اتجاه القبلة', 'السماح بالموقع']);
        inside(['اختيار المدينة يدويًا']);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
