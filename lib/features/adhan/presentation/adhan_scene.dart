import 'package:flutter/widgets.dart';
import 'package:tasbeh/features/adhan/domain/adhan_alerts.dart';
import 'package:tasbeh/features/adhan/domain/adhan_day.dart';
import 'package:tasbeh/features/adhan/domain/adhan_moment.dart';
import 'package:tasbeh/features/adhan/presentation/motion/adhan_motion.dart';
import 'package:tasbeh/features/adhan/presentation/theme/adhan_layout.dart';
import 'package:tasbeh/features/adhan/presentation/theme/adhan_theme.dart';

/// What every adhan page needs to draw itself.
@immutable
class AdhanScene {
  const AdhanScene({
    required this.theme,
    required this.layout,
    required this.motion,
    required this.alerts,
    required this.times,
    required this.moment,
  });

  final AdhanTheme theme;
  final AdhanLayout layout;
  final AdhanMotion motion;
  final AdhanAlerts alerts;
  final AdhanTimesSource times;
  final AdhanMoment moment;
}

/// Width of one line of text as it will be drawn, for words that travel.
double adhanTextWidth(BuildContext context, String text, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.rtl,
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}
