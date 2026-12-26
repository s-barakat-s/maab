// Tries the qibla page without a compass:
//   flutter run -t tool/qibla_preview.dart
// Drag sideways to turn. The buttons switch the scene and the theme.
import 'package:flutter/material.dart';
import 'package:tasbeh/features/qibla/domain/qibla_reading.dart';
import 'package:tasbeh/features/qibla/presentation/qibla_screen.dart';

void main() => runApp(const _Preview());

class _DragSource implements QiblaSource {
  double _heading = 24;
  QiblaStatus _status = QiblaStatus.ready;

  @override
  late final ValueNotifier<QiblaReading> reading = ValueNotifier(_read());

  QiblaReading _read() => QiblaReading(
    status: _status,
    heading: _heading,
    bearing: 136,
    place: 'القاهرة',
    distanceKm: 1287,
  );

  void turn(double degrees) {
    _heading += degrees;
    reading.value = _read();
  }

  void nextScene() {
    _status = QiblaStatus.values[(_status.index + 1) % 4];
    reading.value = _read();
  }

  @override
  void requestLocation() => _show(QiblaStatus.ready);

  @override
  void chooseCity() => _show(QiblaStatus.ready);

  void _show(QiblaStatus status) {
    _status = status;
    reading.value = _read();
  }
}

class _Preview extends StatefulWidget {
  const _Preview();

  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  final _source = _DragSource();
  bool _dark = true;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(brightness: _dark ? Brightness.dark : Brightness.light),
    themeAnimationDuration: Duration.zero,
    builder: (context, child) =>
        Directionality(textDirection: TextDirection.rtl, child: child!),
    home: Stack(
      children: [
        GestureDetector(
          onHorizontalDragUpdate: (d) => _source.turn(-d.delta.dx * .4),
          child: QiblaScreen(source: _source),
        ),
        PositionedDirectional(
          bottom: 28,
          end: 20,
          child: Row(
            children: [
              IconButton(
                onPressed: () => setState(() => _dark = !_dark),
                icon: const Icon(Icons.contrast),
              ),
              IconButton(
                onPressed: _source.nextScene,
                icon: const Icon(Icons.layers_outlined),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
