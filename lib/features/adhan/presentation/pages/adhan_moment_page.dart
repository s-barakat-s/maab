import 'package:flutter/widgets.dart';
import 'package:tasbeh/features/adhan/domain/adhan_day.dart';
import 'package:tasbeh/features/adhan/domain/adhan_format.dart';
import 'package:tasbeh/features/adhan/presentation/adhan_scene.dart';
import 'package:tasbeh/features/adhan/presentation/motion/adhan_curves.dart';
import 'package:tasbeh/features/adhan/presentation/widgets/adhan_controls.dart';
import 'package:tasbeh/features/adhan/presentation/widgets/adhan_moves.dart';

/// The moment of the adhan: the name of the prayer rises with the light.
class AdhanMomentPage extends StatelessWidget {
  const AdhanMomentPage({
    required this.scene,
    required this.prayer,
    required this.time,
    required this.onStop,
    super.key,
  });

  final AdhanScene scene;
  final AdhanPrayer prayer;
  final DateTime time;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([scene.motion, scene.alerts]),
    builder: (context, _) =>
        scene.motion.momentWords <= 0 || scene.motion.momentLeave >= 1
        ? const SizedBox.shrink()
        : _page(),
  );

  Widget _page() {
    final AdhanScene(:theme, :layout, :motion, :alerts, :times) = scene;
    final t = motion.momentWords, staying = 1 - motion.momentLeave;
    final sky = theme.prayers[prayer.index];
    final alert = alerts.of(prayer.index);
    double arrive(double from, double to) =>
        AdhanCurve.settle(AdhanCurve.part(t, from, to));
    Widget piece(
      double top,
      Widget child, {
      required double shown,
      double opacity = 1,
      double from = 0,
      double leave = 0,
      double small = 1,
    }) => Positioned(
      left: layout.margin(22),
      right: layout.margin(22),
      top: layout.page(top),
      child: AdhanPiece(
        opacity: shown * opacity * staying,
        offset: Offset(0, from * (1 - shown) - leave * (1 - staying)),
        scale: AdhanCurve.mix(small, 1, shown),
        child: Center(child: child),
      ),
    );
    return Stack(
      children: [
        piece(
          196,
          Text('حان الآن وقت صلاة', style: theme.sans(17.5, color: sky.ink)),
          shown: arrive(.55, 1.2),
          opacity: .88,
          from: 16,
        ),
        piece(
          212,
          Text(
            prayer.label,
            maxLines: 1,
            textScaler: TextScaler.noScaling,
            style: theme.serif(
              104 * layout.display,
              color: sky.ink,
              height: 1.4,
            ),
          ),
          shown: arrive(.5, 1.5),
          from: 130,
          leave: 30,
          small: .78,
        ),
        piece(
          376,
          Text(
            '${AdhanFormat.clock(time)}  ·  ${times.city}',
            style: theme.number(24, color: sky.ink),
          ),
          shown: arrive(.9, 1.6),
          opacity: .88,
          from: 20,
        ),
        piece(
          690,
          AdhanTap(
            onTap: onStop,
            child: Container(
              height: 60,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(30),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [sky.button.$1, sky.button.$2],
                ),
              ),
              child: Text(
                'إيقاف الأذان',
                style: theme.sans(
                  16,
                  color: theme.onButton,
                  weight: FontWeight.w700,
                ),
              ),
            ),
          ),
          shown: arrive(1.1, 1.8),
          from: 50,
        ),
        piece(
          756,
          AdhanTap(
            selected: alert.iqama,
            onTap: () => alerts.update(
              prayer.index,
              alert.copyWith(iqama: !alert.iqama),
            ),
            child: SizedBox(
              height: 44,
              child: Center(
                widthFactor: 1,
                child: AdhanLine(
                  alert.iqama
                      ? 'سيصلك تذكير بالإقامة'
                      : 'ذكّرني بالإقامة بعد 10 دقائق',
                  style: theme.number(14.5, color: theme.soft, height: 1.4),
                ),
              ),
            ),
          ),
          shown: arrive(1.3, 2),
        ),
      ],
    );
  }
}
