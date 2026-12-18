import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';

class RadioTuningScale extends StatefulWidget {
  const RadioTuningScale({
    required this.tokens,
    required this.stations,
    required this.selectedStationId,
    required this.onPreview,
    required this.onCommit,
    this.height = 48,
    super.key,
  });

  final RadioVisualTokens tokens;
  final List<RadioStation> stations;
  final String? selectedStationId;
  final ValueChanged<RadioStation> onPreview;
  final ValueChanged<RadioStation> onCommit;
  final double height;

  @override
  State<RadioTuningScale> createState() => _RadioTuningScaleState();
}

class _RadioTuningScaleState extends State<RadioTuningScale> {
  int? _dragIndex;
  String? _dragStartStationId;

  int get _selectedIndex {
    if (_dragIndex case final index?) return index;
    final index = widget.stations.indexWhere(
      (station) => station.stationId == widget.selectedStationId,
    );
    return index < 0 ? 0 : index;
  }

  void _preview(Offset localPosition, double width, TextDirection direction) {
    if (widget.stations.isEmpty || width <= 0) return;
    var fraction = (localPosition.dx / width).clamp(0.0, 1.0);
    if (direction == TextDirection.rtl) fraction = 1 - fraction;
    final index = (fraction * (widget.stations.length - 1)).round();
    if (_dragIndex == index) return;
    setState(() => _dragIndex = index);
    widget.onPreview(widget.stations[index]);
  }

  void _commit() {
    final index = _dragIndex;
    if (index == null || index < 0 || index >= widget.stations.length) return;
    setState(() {
      _dragIndex = null;
      _dragStartStationId = null;
    });
    widget.onCommit(widget.stations[index]);
  }

  void _startDrag(Offset localPosition, double width, TextDirection direction) {
    _dragStartStationId = widget.selectedStationId;
    _preview(localPosition, width, direction);
  }

  void _cancelDrag() {
    final originalId = _dragStartStationId;
    setState(() {
      _dragIndex = null;
      _dragStartStationId = null;
    });
    if (originalId == null) return;
    for (final station in widget.stations) {
      if (station.stationId == originalId) {
        widget.onPreview(station);
        return;
      }
    }
  }

  void _selectAccessible(int delta) {
    if (widget.stations.isEmpty) return;
    final target = (_selectedIndex + delta)
        .clamp(0, widget.stations.length - 1)
        .toInt();
    if (target == _selectedIndex) return;
    widget.onPreview(widget.stations[target]);
    widget.onCommit(widget.stations[target]);
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.stations.length;
    final index = count == 0 ? 0 : _selectedIndex.clamp(0, count - 1).toInt();
    final ordinal = count == 0 ? 'لا توجد محطات' : '${index + 1} من $count';
    final direction = Directionality.of(context);
    return Semantics(
      slider: true,
      label: 'مؤشر اختيار الإذاعة',
      value: ordinal,
      increasedValue: index < count - 1 ? '${index + 2} من $count' : null,
      decreasedValue: index > 0 ? '$index من $count' : null,
      onIncrease: index < count - 1 ? () => _selectAccessible(1) : null,
      onDecrease: index > 0 ? () => _selectAccessible(-1) : null,
      child: LayoutBuilder(
        builder: (context, constraints) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (details) => _startDrag(
            details.localPosition,
            constraints.maxWidth,
            direction,
          ),
          onHorizontalDragUpdate: (details) =>
              _preview(details.localPosition, constraints.maxWidth, direction),
          onHorizontalDragEnd: (_) => _commit(),
          onHorizontalDragCancel: _cancelDrag,
          child: SizedBox(
            height: widget.height,
            child: CustomPaint(
              painter: _TuningScalePainter(
                index: index,
                count: math.max(1, count),
                rtl: direction == TextDirection.rtl,
                tick: widget.tokens.lcdMuted,
                marker: widget.tokens.brassHighlight,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TuningScalePainter extends CustomPainter {
  const _TuningScalePainter({
    required this.index,
    required this.count,
    required this.rtl,
    required this.tick,
    required this.marker,
  });

  final int index;
  final int count;
  final bool rtl;
  final Color tick;
  final Color marker;

  @override
  void paint(Canvas canvas, Size size) {
    final baseline = size.height - 8;
    // Engraved ruler: dark groove shadow under fine ivory marks,
    // balanced major/minor ticks, no fake frequency printing.
    canvas.drawLine(
      Offset(0, baseline + 1),
      Offset(size.width, baseline + 1),
      Paint()
        ..color = Colors.black.withValues(alpha: .55)
        ..strokeWidth = 1.4,
    );
    canvas.drawLine(
      Offset(0, baseline),
      Offset(size.width, baseline),
      Paint()
        ..color = tick.withValues(alpha: .55)
        ..strokeWidth = 1,
    );
    const visibleTicks = 41;
    for (var tickIndex = 0; tickIndex < visibleTicks; tickIndex++) {
      final x = size.width * tickIndex / (visibleTicks - 1);
      final major = tickIndex % 5 == 0;
      final length = major ? 14.0 : 7.0;
      canvas.drawLine(
        Offset(x, baseline + .8),
        Offset(x, baseline - length + .8),
        Paint()
          ..color = Colors.black.withValues(alpha: .5)
          ..strokeWidth = major ? 1.3 : .9,
      );
      canvas.drawLine(
        Offset(x, baseline),
        Offset(x, baseline - length),
        Paint()
          ..color = tick.withValues(alpha: major ? .95 : .7)
          ..strokeWidth = major ? 1.3 : .9,
      );
    }
    var fraction = count <= 1 ? .5 : index / (count - 1);
    if (rtl) fraction = 1 - fraction;
    final markerX = size.width * fraction;
    // Narrow brass needle: contact shadow, body, left highlight, head.
    canvas.drawLine(
      Offset(markerX + 1.3, 7),
      Offset(markerX + 1.3, baseline + 2),
      Paint()
        ..color = Colors.black.withValues(alpha: .45)
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      Offset(markerX, 6),
      Offset(markerX, baseline + 2),
      Paint()
        ..color = marker
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      Offset(markerX - .7, 7),
      Offset(markerX - .7, baseline),
      Paint()
        ..color = Colors.white.withValues(alpha: .55)
        ..strokeWidth = .8
        ..strokeCap = StrokeCap.round,
    );
    final head = Path()
      ..moveTo(markerX, 0)
      ..lineTo(markerX + 4, 5)
      ..lineTo(markerX, 10)
      ..lineTo(markerX - 4, 5)
      ..close();
    canvas.drawPath(
      head.shift(const Offset(1, 1)),
      Paint()..color = Colors.black.withValues(alpha: .4),
    );
    canvas.drawPath(head, Paint()..color = marker);
    canvas.drawPath(
      head,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .7
        ..color = Colors.black.withValues(alpha: .35),
    );
  }

  @override
  bool shouldRepaint(covariant _TuningScalePainter oldDelegate) =>
      oldDelegate.index != index ||
      oldDelegate.count != count ||
      oldDelegate.rtl != rtl ||
      oldDelegate.tick != tick ||
      oldDelegate.marker != marker;
}
