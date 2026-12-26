import 'package:flutter/widgets.dart';
import 'package:tasbeh/features/adhan/domain/adhan_alerts.dart';
import 'package:tasbeh/features/adhan/domain/adhan_day.dart';
import 'package:tasbeh/features/adhan/domain/adhan_format.dart';
import 'package:tasbeh/features/adhan/presentation/adhan_scene.dart';
import 'package:tasbeh/features/adhan/presentation/motion/adhan_curves.dart';
import 'package:tasbeh/features/adhan/presentation/pages/adhan_list_page.dart';
import 'package:tasbeh/features/adhan/presentation/widgets/adhan_controls.dart';
import 'package:tasbeh/features/adhan/presentation/widgets/adhan_moves.dart';

/// One prayer in a page of its own; sideways are the other four.
class AdhanPrayerPage extends StatelessWidget {
  const AdhanPrayerPage({required this.scene, super.key});

  final AdhanScene scene;

  /// Where the chosen voice is written, for its way to the voice page.
  static double voiceRowMiddle(AdhanScene scene) =>
      scene.layout.page(516) + scene.layout.span(62) / 2;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([scene.motion, scene.alerts]),
    builder: (context, _) {
      final motion = scene.motion;
      if (motion.one <= 0 || motion.voicePage >= 1) {
        return const SizedBox.shrink();
      }
      return _page(context, 1 - AdhanCurve.unit(motion.voicePage * 4));
    },
  );

  Widget _page(BuildContext context, double staying) {
    final AdhanScene(:theme, :layout, :motion, :alerts) = scene;
    final open = motion.one;
    final position = motion.prayer.value.clamp(0.0, 4.0);
    final index = position.round();
    final alert = alerts.of(index);
    final sky = theme.sky(position);
    final ink = open < 1 && !theme.dark
        ? Color.lerp(theme.text, sky.ink, AdhanCurve.unit(open * 7))!
        : sky.ink;
    var order = 0;
    Widget rising(double top, double height, Widget child, [double? margin]) {
      final late = order++;
      return Positioned(
        left: margin ?? layout.margin(28),
        right: margin ?? layout.margin(28),
        top: layout.page(top),
        height: height,
        child: AdhanPiece(
          opacity: AdhanCurve.unit(open * 3 - 1.6 - late * .15) * staying,
          offset: Offset(
            0,
            (34 + late * 8) * (1 - open) + 40 * motion.voicePage,
          ),
          child: child,
        ),
      );
    }

    void change(AdhanAlert next) => alerts.update(index, next);
    final row = layout.span(62);
    return Stack(
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: layout.page(110),
          height: layout.page(436) - layout.page(110),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragUpdate: (drag) {
              motion.prayer.value =
                  (motion.prayer.value + drag.delta.dx / (layout.width * .77))
                      .clamp(-.18, 4.18);
            },
            onHorizontalDragEnd: (drag) => motion.settle(
              motion.prayer,
              (drag.primaryVelocity ?? 0) / (layout.width * .77),
              last: 4,
              from: position.roundToDouble(),
            ),
          ),
        ),
        Positioned(
          left: layout.margin(20),
          right: layout.margin(20),
          top: layout.page(54),
          height: 46,
          child: AdhanPiece(
            opacity: AdhanCurve.unit(open * 6 - 5) * staying,
            child: AdhanHeader(
              title: 'التنبيهات',
              theme: theme,
              color: ink,
              fill: theme.skyFill,
              onBack: motion.back,
            ),
          ),
        ),
        for (final prayer in AdhanPrayer.values)
          if ((prayer.index - position).abs() < .67)
            ..._name(context, prayer, position, ink, staying),
        rising(
          444,
          52,
          AdhanSegments(
            words: [for (final mode in AdhanAlertMode.values) mode.label],
            selected: alert.mode.index,
            onSelected: (mode) =>
                change(alert.copyWith(mode: AdhanAlertMode.values[mode])),
            theme: theme,
            button: sky.button,
            fill: theme.fill,
          ),
          layout.margin(22),
        ),
        rising(
          516,
          row,
          AdhanRow(
            title: 'المؤذن',
            value: motion.voicePage > 0 ? '' : AdhanAlerts.voices[alert.voice],
            theme: theme,
            onTap: () {
              motion.voice.value = alert.voice.toDouble();
              motion.openVoice();
            },
          ),
        ),
        rising(
          578,
          row,
          AdhanReminderRow(
            key: ValueKey('reminder $index'),
            title: 'تذكير قبلها',
            minutes: alert.reminder,
            onChanged: (value) => change(alert.copyWith(reminder: value)),
            theme: theme,
            button: sky.button,
          ),
        ),
        rising(
          640,
          row,
          AdhanRow(
            title: 'تذكير بالإقامة',
            theme: theme,
            last: true,
            trailing: AdhanSwitch(
              on: alert.iqama,
              color: theme.switchOn,
              theme: theme,
              label: 'تذكير بالإقامة',
              onTap: () => change(alert.copyWith(iqama: !alert.iqama)),
            ),
          ),
        ),
        rising(732, 54, _others(position), 0),
      ],
    );
  }

  List<Widget> _name(
    BuildContext context,
    AdhanPrayer prayer,
    double position,
    Color ink,
    double staying,
  ) {
    final AdhanScene(:theme, :layout, :motion, :moment) = scene;
    final open = motion.one, away = prayer.index - position;
    final near = AdhanCurve.unit(1 - away.abs() * 1.5);
    final size = 96 * layout.display, up = -60 * motion.voicePage;
    final line = size * 1.35;
    var offset = Offset(-away * 300 * layout.unit, up), scale = 1.0;
    if (open < 1) {
      final small = theme.serif(
        AdhanListPage.nameSize,
        height: AdhanListPage.nameLine,
      );
      final from = Offset(
        layout.width -
            layout.margin(28) -
            adhanTextWidth(context, prayer.label, small) / 2 -
            layout.width / 2,
        AdhanListPage.nameTop(scene, prayer.index) +
            AdhanListPage.nameSize * AdhanListPage.nameLine / 2 -
            layout.page(150) -
            line / 2,
      );
      offset += from * (1 - open);
      scale = AdhanCurve.mix(AdhanListPage.nameSize / size, 1, open);
    }
    return [
      Positioned(
        left: 0,
        right: 0,
        top: layout.page(150),
        height: line,
        child: IgnorePointer(
          child: AdhanPiece(
            opacity: near * staying,
            offset: offset,
            scale: scale,
            child: Center(
              child: Text(
                prayer.label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.visible,
                textScaler: TextScaler.noScaling,
                style: theme.serif(size, color: ink, height: 1.35),
              ),
            ),
          ),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        top: layout.page(290),
        child: IgnorePointer(
          child: AdhanPiece(
            opacity: near * AdhanCurve.unit(open * 4 - 3) * .92 * staying,
            offset: Offset(-away * 240 * layout.unit, up),
            child: Text(
              AdhanFormat.clock(moment.day.timeOf(prayer)),
              textAlign: TextAlign.center,
              style: theme.number(24, color: ink),
            ),
          ),
        ),
      ),
    ];
  }

  /// The other prayers: the soft mark slides with the page.
  Widget _others(double position) {
    final AdhanScene(:theme, :layout, :motion) = scene;
    final item = (layout.rowWidth - 16) / 5;
    double middle(double index) =>
        (layout.width + layout.rowWidth) / 2 - 8 - item * (index + .5);
    return Stack(
      children: [
        Positioned(
          left: middle(position) - 34,
          width: 68,
          top: 5,
          height: 44,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: theme.fill,
              borderRadius: BorderRadius.circular(22),
            ),
          ),
        ),
        for (final prayer in AdhanPrayer.values)
          Positioned(
            left: middle(prayer.index.toDouble()) - item / 2,
            width: item,
            top: 0,
            height: 54,
            child: AdhanTap(
              label: prayer.label,
              selected: prayer.index == position.round(),
              onTap: () => motion.glide(motion.prayer, prayer.index),
              child: Center(
                child: Text(
                  prayer.label,
                  maxLines: 1,
                  style: theme.sans(
                    14.5,
                    color: Color.lerp(
                      theme.text,
                      theme.faint,
                      AdhanCurve.unit((prayer.index - position).abs() * 2),
                    ),
                    weight: (prayer.index - position).abs() < .5
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
