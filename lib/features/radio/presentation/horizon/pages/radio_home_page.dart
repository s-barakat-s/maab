import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tasbeh/features/radio/domain/radio_category.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_catalogue.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_glyphs.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_look.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_metrics.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_parts.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_scene.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_stage.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_status.dart';
import 'package:tasbeh/features/radio/presentation/radio_presentation_utils.dart';
import 'package:tasbeh/features/radio/presentation/radio_routes.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_settings_screen.dart';

/// «أفق الصوت»: the station that is playing, and the way to all the others.
class RadioHomePage extends StatelessWidget {
  const RadioHomePage({
    required this.host,
    required this.metrics,
    required this.scroll,
    required this.intro,
    super.key,
  });

  final RadioStageHost host;
  final RadioMetrics metrics;
  final ScrollController scroll;
  final Animation<double> intro;

  @override
  Widget build(BuildContext context) {
    final m = metrics;
    return Stack(
      children: [
        SingleChildScrollView(
          controller: scroll,
          child: Column(
            children: [
              SizedBox(
                height: m.sectionsTop,
                child: _Player(host: host, metrics: m, intro: intro),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(m.side, 0, m.side, m.listEnd),
                child: _Entrance(
                  intro: intro,
                  from: .44,
                  rise: 26,
                  child: _Sections(host: host),
                ),
              ),
            ],
          ),
        ),
        // Rows pass under the status bar softly once the sky has gone.
        _TopFade(metrics: m, scroll: scroll),
      ],
    );
  }
}

class _Entrance extends StatelessWidget {
  const _Entrance({
    required this.intro,
    required this.from,
    required this.rise,
    required this.child,
  });

  final Animation<double> intro;
  final double from, rise;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: intro,
    child: child,
    builder: (context, child) {
      final p = Curves.easeOutQuart.transform(
        ((intro.value - from) / (1 - from)).clamp(0, 1),
      );
      return Transform.translate(
        offset: Offset(0, rise * (1 - p)),
        child: Opacity(opacity: p, child: child),
      );
    },
  );
}

class _TopFade extends StatelessWidget {
  const _TopFade({required this.metrics, required this.scroll});

  final RadioMetrics metrics;
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    final ground = RadioLook.of(context).ground;
    final m = metrics;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: scroll,
        builder: (context, child) {
          final at = scroll.hasClients ? scroll.offset : 0.0;
          final from = m.homeApex * .8;
          return Opacity(
            opacity: ((at - from) / 90).clamp(0.0, 1.0),
            child: child,
          );
        },
        child: SizedBox(
          height: m.padding.top + 40,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [ground, ground.withValues(alpha: 0)],
                stops: const [.45, 1],
              ),
            ),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}

class _Player extends StatelessWidget {
  const _Player({
    required this.host,
    required this.metrics,
    required this.intro,
  });

  final RadioStageHost host;
  final RadioMetrics metrics;
  final Animation<double> intro;

  void _swipe(DragEndDetails details) {
    final speed = details.primaryVelocity ?? 0;
    if (speed < -160) host.next();
    if (speed > 160) host.previous();
  }

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    final m = metrics;
    final edge = 22 + m.padding.left;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      excludeFromSemantics: true,
      onHorizontalDragEnd: _swipe,
      child: Stack(
        children: [
          Positioned(
            left: edge,
            right: 22 + m.padding.right,
            top: m.headerTop,
            height: RadioMetrics.headerHeight,
            child: _Entrance(
              intro: intro,
              from: 0,
              rise: 0,
              child: _Header(host: host),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            top: m.nameTop,
            height: m.nameHeight,
            child: _Entrance(
              intro: intro,
              from: .28,
              rise: 18,
              child: ListenableBuilder(
                listenable: host.scope,
                builder: (context, _) => RadioNameSwitcher(
                  name:
                      radioStationDisplayNameOrNull(
                        host.scope.selectedStation,
                      ) ??
                      'اختر إذاعة',
                  style: look.serif(35),
                  direction: host.direction,
                ),
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            top: m.statusTop,
            height: m.statusHeight,
            child: _Entrance(
              intro: intro,
              from: .28,
              rise: 18,
              child: Center(child: RadioStatusLine(host: host)),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: m.controlsTop,
            height: RadioMetrics.controlsHeight,
            child: _Entrance(
              intro: intro,
              from: .28,
              rise: 18,
              child: _Controls(host: host, width: m.width),
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.host});

  final RadioStageHost host;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    final tone = look.skyText;
    return Row(
      children: [
        if (Navigator.of(context).canPop()) ...[
          RadioRoundButton(
            label: 'رجوع',
            background: look.skyFill,
            onTap: () => Navigator.of(context).maybePop(),
            child: RadioIcon(RadioGlyph.back, color: tone),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Semantics(
              header: true,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('الإذاعة', style: look.serif(24, color: tone)),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        RadioRoundButton(
          label: 'ابحث في الإذاعات',
          background: look.skyFill,
          onTap: () => host.open(
            RadioPlace.stations,
            shelf: radioEverything(host.scope),
          ),
          child: RadioIcon(RadioGlyph.search, color: tone),
        ),
        const SizedBox(width: 10),
        ListenableBuilder(
          listenable: host.scope,
          builder: (context, _) {
            final station = host.scope.selectedStation;
            final on =
                station != null &&
                host.scope.repository.favoriteStationIds.contains(
                  station.stationId,
                );
            return RadioRoundButton(
              label: on ? 'احذف من المفضلة' : 'أضف إلى المفضلة',
              selected: on,
              background: look.skyFill,
              onTap: station == null
                  ? null
                  : () => unawaited(host.toggleFavorite(station)),
              child: RadioHeart(on: on, color: tone),
            );
          },
        ),
      ],
    );
  }
}

/// Timer, previous, (the shared play button), next, all stations. The order
/// is fixed left to right, like every player.
class _Controls extends StatelessWidget {
  const _Controls({required this.host, required this.width});

  final RadioStageHost host;
  final double width;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    final gap = ((width - 24 - 46 * 4 - 72) / 4).clamp(4.0, 20.0);
    return ListenableBuilder(
      listenable: host.scope,
      builder: (context, _) => Row(
        textDirection: TextDirection.ltr,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _TimerButton(host: host),
          SizedBox(width: gap),
          _Skip(
            label: 'السابق',
            glyph: RadioGlyph.previous,
            onTap: host.scope.canSelectPrevious ? host.previous : null,
          ),
          SizedBox(width: gap * 2 + 72),
          _Skip(
            label: 'التالي',
            glyph: RadioGlyph.next,
            onTap: host.scope.canSelectNext ? host.next : null,
          ),
          SizedBox(width: gap),
          RadioRoundButton(
            label: 'استكشف الإذاعات',
            onTap: () => host.open(RadioPlace.explore),
            child: RadioIcon(RadioGlyph.list, color: look.text),
          ),
        ],
      ),
    );
  }
}

class _Skip extends StatelessWidget {
  const _Skip({required this.label, required this.glyph, required this.onTap});

  final String label;
  final RadioGlyph glyph;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    duration: const Duration(milliseconds: 200),
    opacity: onTap == null ? .32 : 1,
    child: RadioRoundButton(
      label: label,
      onTap: onTap,
      background: const Color(0x00000000),
      child: RadioIcon(
        glyph,
        color: RadioLook.of(context).text,
        size: 24,
        stroke: 1.5,
      ),
    ),
  );
}

/// The timer's button; while the timer runs, a blue ring empties around it.
class _TimerButton extends StatelessWidget {
  const _TimerButton({required this.host});

  final RadioStageHost host;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    final timer = host.scope.sleepTimer;
    return ListenableBuilder(
      listenable: timer,
      builder: (context, _) => TweenAnimationBuilder<double>(
        tween: Tween(
          end: timer.isActive
              ? timer.remaining.inMilliseconds / timer.duration.inMilliseconds
              : 0,
        ),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeInOut,
        builder: (context, left, child) => CustomPaint(
          foregroundPainter: _TimerRing(left, look.nightRing),
          child: child,
        ),
        child: RadioRoundButton(
          label: radioTimerLabel(host) ?? 'مؤقت النوم',
          onTap: () => host.open(RadioPlace.timer),
          child: RadioIcon(RadioGlyph.timer, color: look.text),
        ),
      ),
    );
  }
}

class _TimerRing extends CustomPainter {
  const _TimerRing(this.left, this.color);

  final double left;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (left <= .001) return;
    canvas.drawArc(
      (Offset.zero & size).inflate(2),
      -1.5708,
      -6.2832 * left,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_TimerRing old) => old.left != left || old.color != color;
}

class _Sections extends StatelessWidget {
  const _Sections({required this.host});

  final RadioStageHost host;

  static const _shown = [
    RadioCategory.reciters,
    RadioCategory.qiraat,
    RadioCategory.seerahStories,
    RadioCategory.tafsirQuranSciences,
    RadioCategory.quranTranslations,
    RadioCategory.featuredRecitations,
    RadioCategory.sunnahHadith,
    RadioCategory.duaAdhkar,
  ];

  @override
  Widget build(BuildContext context) {
    final scope = host.scope;
    return ListenableBuilder(
      listenable: Listenable.merge([scope.repository, scope.listeningStats]),
      builder: (context, _) {
        final counts = scope.repository.categoryCounts;
        final week = RadioWeek.of(scope.listeningStats.record, DateTime.now());
        return Column(
          children: [
            for (final category in _shown)
              if (counts[category] case final count? when count > 0)
                RadioRow(
                  title: category.radioTitle,
                  note: radioCountLabel(count),
                  leading: RadioDisc(RadioTint.of(category)),
                  onTap: () => host.open(
                    RadioPlace.stations,
                    shelf: radioCategoryShelf(scope, category),
                  ),
                ),
            RadioRow(
              title: 'مكتبتي',
              leading: const RadioRowIcon(RadioGlyph.library),
              onTap: () => host.open(RadioPlace.library),
            ),
            RadioRow(
              title: 'رحلة الاستماع',
              note: week.total > Duration.zero
                  ? '${radioHours(week.total)} هذا الأسبوع'
                  : null,
              leading: const RadioRowIcon(RadioGlyph.chart),
              onTap: () => host.open(RadioPlace.journey),
            ),
            RadioRow(
              title: 'وضع القيادة',
              leading: const RadioRowIcon(RadioGlyph.car),
              onTap: () => host.open(RadioPlace.driving),
            ),
            RadioRow(
              title: 'إعدادات الإذاعة',
              leading: const RadioRowIcon(RadioGlyph.settings),
              last: true,
              onTap: () => unawaited(
                Navigator.of(
                  context,
                ).push(radioFadeRoute<void>(RadioSettingsScreen(scope: scope))),
              ),
            ),
          ],
        );
      },
    );
  }
}
