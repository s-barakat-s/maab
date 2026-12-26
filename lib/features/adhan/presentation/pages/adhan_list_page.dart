import 'package:flutter/widgets.dart';
import 'package:tasbeh/features/adhan/domain/adhan_alerts.dart';
import 'package:tasbeh/features/adhan/domain/adhan_day.dart';
import 'package:tasbeh/features/adhan/domain/adhan_format.dart';
import 'package:tasbeh/features/adhan/presentation/adhan_scene.dart';
import 'package:tasbeh/features/adhan/presentation/motion/adhan_curves.dart';
import 'package:tasbeh/features/adhan/presentation/widgets/adhan_controls.dart';
import 'package:tasbeh/features/adhan/presentation/widgets/adhan_moves.dart';

/// The five names leave the row and become the list of alerts.
class AdhanListPage extends StatelessWidget {
  const AdhanListPage({required this.scene, super.key});

  final AdhanScene scene;

  static const nameSize = 33.0, nameLine = 1.3;

  /// Top of a name inside its row, also where its flight starts.
  static double nameTop(AdhanScene scene, int index) =>
      scene.layout.listTop(index) + scene.layout.listRow / 2 - 35;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([scene.motion, scene.alerts]),
    builder: (context, _) {
      final motion = scene.motion;
      if (motion.list <= 0 || motion.one >= 1) return const SizedBox.shrink();
      return _page(context, 1 - AdhanCurve.unit(motion.one * 5));
    },
  );

  Widget _page(BuildContext context, double staying) {
    final AdhanScene(:theme, :layout, :motion, :alerts, :times) = scene;
    final open = motion.list;
    final late = AdhanCurve.unit(open * 3 - 2) * staying;
    Widget last(double top, Widget child) => Positioned(
      left: layout.margin(28),
      right: layout.margin(28),
      top: layout.page(top),
      height: layout.span(60),
      child: AdhanPiece(
        opacity: late,
        offset: Offset(0, 20 * (1 - open)),
        child: child,
      ),
    );
    return Stack(
      children: [
        Positioned(
          left: layout.margin(20),
          right: layout.margin(20),
          top: layout.page(54),
          height: 46,
          child: AdhanPiece(
            opacity: AdhanCurve.unit(open * 2 - 1) * staying,
            child: AdhanHeader(
              title: 'التنبيهات',
              theme: theme,
              color: theme.text,
              fill: theme.fill,
              onBack: motion.back,
            ),
          ),
        ),
        for (final prayer in AdhanPrayer.values)
          _prayer(context, prayer, open, staying),
        last(
          640,
          AdhanReminderRow(
            title: 'تذكير قبل الأذان',
            minutes: alerts.commonReminder,
            onChanged: alerts.remindAll,
            theme: theme,
            button: theme.emerald.button,
          ),
        ),
        last(
          700,
          AdhanRow(
            title: 'المدينة وطريقة الحساب',
            value: times.city,
            theme: theme,
            last: true,
          ),
        ),
      ],
    );
  }

  Widget _prayer(
    BuildContext context,
    AdhanPrayer prayer,
    double open,
    double staying,
  ) {
    final AdhanScene(:theme, :layout, :motion, :alerts, :moment) = scene;
    final index = prayer.index;
    final alert = alerts.of(index);
    final margin = layout.margin(28);
    // Each name leaves the row a little after the one before it.
    final move = AdhanCurve.unit((open - .05 * index) / .8);
    final style = theme.serif(nameSize, height: nameLine);
    final width = adhanTextWidth(context, prayer.label, style);
    final from = Offset(
      layout.rowX(index.toDouble()) + width * .23 - (layout.width - margin),
      layout.number(660) - nameTop(scene, index) - 14,
    );
    final flying =
        motion.one > 0 && index == motion.prayer.value.round().clamp(0, 4);
    return Positioned(
      left: margin,
      right: margin,
      top: layout.listTop(index),
      height: layout.listRow,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: index == AdhanPrayer.values.length - 1
              ? null
              : Border(
                  bottom: BorderSide(
                    color: theme.line.withValues(
                      alpha:
                          theme.line.a *
                          AdhanCurve.unit(open * 3 - 2) *
                          staying,
                    ),
                  ),
                ),
        ),
        child: Row(
          children: [
            Expanded(
              child: AdhanTap(
                give: .985,
                onTap: () => motion.openPrayer(index),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Transform(
                    alignment: Alignment.topRight,
                    transform:
                        Matrix4.translationValues(
                          from.dx * (1 - move),
                          from.dy * (1 - move),
                          0,
                        )..scaleByDouble(
                          AdhanCurve.mix(.46, 1, move),
                          AdhanCurve.mix(.46, 1, move),
                          1,
                          1,
                        ),
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 280),
                      opacity: alert.audible ? 1 : .5,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Opacity(
                            opacity: flying
                                ? 0
                                : AdhanCurve.unit(move * 2.4 - .5) * staying,
                            child: Text(prayer.label, style: style),
                          ),
                          Opacity(
                            opacity: AdhanCurve.unit(move * 2.4 - .5) * staying,
                            child: _details(prayer, alert),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            AdhanPiece(
              opacity: AdhanCurve.unit(open * 2.5 - 1.5) * staying,
              child: AdhanSwitch(
                on: alert.audible,
                color: theme.dots[index],
                theme: theme,
                scale: 1.14,
                label: 'أذان ${prayer.label}',
                onTap: () => alerts.toggle(index),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _details(AdhanPrayer prayer, AdhanAlert alert) {
    final AdhanScene(:theme, :moment) = scene;
    return SizedBox(
      height: 27,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            AdhanFormat.clock(moment.day.timeOf(prayer)),
            style: theme.number(15, color: theme.soft),
          ),
          const SizedBox(width: 9),
          Text(switch (alert.mode) {
            AdhanAlertMode.full => AdhanAlerts.voices[alert.voice],
            final mode => mode.label,
          }, style: theme.sans(14, color: theme.faint)),
        ],
      ),
    );
  }
}
