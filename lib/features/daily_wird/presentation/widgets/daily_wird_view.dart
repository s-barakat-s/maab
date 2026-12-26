import 'package:flutter/material.dart';
import 'package:tasbeh/features/adhkar_horizon/presentation/widgets/horizon_icons.dart';
import 'package:tasbeh/features/adhkar_horizon/presentation/widgets/horizon_parts.dart'
    show Planet;
import 'package:tasbeh/shared/horizon/horizon_page.dart';
import 'package:tasbeh/shared/horizon/horizon_palette.dart';
import 'package:tasbeh/shared/horizon/horizon_sky.dart';

/// One deed of the day, as the page shows it.
@immutable
class DailyWirdDeed {
  const DailyWirdDeed({
    required this.id,
    required this.title,
    required this.detail,
    required this.done,
    required this.planet,
    required this.opens,
    this.begun = false,
  });

  final String id, title, detail;
  final bool done;

  /// The small world of its adhkar: `assets/adhkar_horizon/planet_*`.
  final String planet;

  /// It is done inside the app; otherwise a touch only marks it.
  final bool opens;

  /// Something of it is already done today.
  final bool begun;
}

/// «ورد اليوم»: what comes next stands under the sunset, the rest below it.
class DailyWirdView extends StatelessWidget {
  const DailyWirdView({
    required this.deeds,
    required this.ready,
    required this.onOpen,
    required this.onToggle,
    required this.onAdd,
    super.key,
  });

  final List<DailyWirdDeed> deeds;

  /// False for the moment before today is loaded.
  final bool ready;
  final ValueChanged<String> onOpen, onToggle;
  final VoidCallback onAdd;

  static const _tone = HorizonTone.dusk;

  @override
  Widget build(BuildContext context) {
    final palette = HorizonPalette.of(context);
    final ink = _tone.onSky(palette);
    final done = deeds.where((deed) => deed.done).length;
    final next = deeds.where((deed) => !deed.done).firstOrNull;
    final rest = [
      for (final deed in deeds)
        if (deed.id != next?.id) deed,
    ];
    return HorizonPage(
      title: 'ورد اليوم',
      ink: ink,
      action: HorizonRoundButton(
        glyph: HorizonGlyph.plus,
        label: 'إضافة عمل يومي',
        color: ink,
        onTap: onAdd,
      ),
      builder: (context, entrance) {
        final media = MediaQuery.of(context);
        final header =
            HorizonPage.headerTop(context) + HorizonPage.headerHeight;
        final wide = (media.size.width / 390).clamp(.85, 1.25);
        final apex = header + 158 * wide;
        return Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: apex + 330,
              child: HorizonSky(
                tone: _tone,
                apex: apex,
                light: entrance.drive(
                  CurveTween(
                    curve: const Interval(0, .7, curve: Curves.easeOutCubic),
                  ),
                ),
              ),
            ),
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: HorizonPage.maxWidth,
                  minHeight: media.size.height,
                ),
                child: Column(
                  children: [
                    SizedBox(
                      height: apex,
                      child: Padding(
                        padding: EdgeInsets.only(top: header, bottom: 44),
                        child: ready && deeds.isNotEmpty
                            ? HorizonReveal(
                                animation: entrance,
                                from: .12,
                                child: _Count(
                                  done: done,
                                  all: deeds.length,
                                  ink: ink,
                                ),
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (ready)
                      HorizonReveal(
                        animation: entrance,
                        from: .26,
                        child: _Now(
                          next: next,
                          empty: deeds.isEmpty,
                          onOpen: onOpen,
                          onToggle: onToggle,
                          onAdd: onAdd,
                        ),
                      ),
                    const SizedBox(height: 26),
                    if (ready)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 26),
                        child: Column(
                          children: [
                            for (final (i, deed) in rest.indexed)
                              HorizonReveal(
                                key: ValueKey(deed.id),
                                animation: entrance,
                                from: (.38 + i * .06).clamp(0, .58),
                                child: _Row(
                                  deed: deed,
                                  index: i,
                                  last: i == rest.length - 1,
                                  onOpen: () => onOpen(deed.id),
                                  onToggle: () => onToggle(deed.id),
                                ),
                              ),
                          ],
                        ),
                      ),
                    SizedBox(height: 30 + media.padding.bottom),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// A title may carry «ﷺ», which only this face of the app can write.
TextStyle _titled(TextStyle style) =>
    style.copyWith(fontFamilyFallback: const ['Amiri']);

/// «2 / 5».
class _Count extends StatelessWidget {
  const _Count({required this.done, required this.all, required this.ink});

  final int done, all;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final p = HorizonPalette.of(context);
    return Semantics(
      label: 'أتممت $done من $all',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          textDirection: TextDirection.ltr,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 420),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: const Interval(.4, 1, curve: Curves.easeIn),
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: animation.drive(
                    Tween(
                      begin: Offset(
                        0,
                        child.key == ValueKey(done) ? .28 : -.28,
                      ),
                      end: Offset.zero,
                    ),
                  ),
                  child: child,
                ),
              ),
              child: Text(
                '$done',
                key: ValueKey(done),
                textScaler: TextScaler.noScaling,
                style: p.number(66, color: ink),
              ),
            ),
            Text(
              ' / $all',
              textDirection: TextDirection.ltr,
              textScaler: TextScaler.noScaling,
              style: p.number(32, color: ink.withValues(alpha: ink.a * .56)),
            ),
          ],
        ),
      ),
    );
  }
}

/// The deed whose turn it is. A new one comes up as the last one leaves.
class _Now extends StatelessWidget {
  const _Now({
    required this.next,
    required this.empty,
    required this.onOpen,
    required this.onToggle,
    required this.onAdd,
  });

  final DailyWirdDeed? next;
  final bool empty;
  final ValueChanged<String> onOpen, onToggle;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final p = HorizonPalette.of(context);
    final deed = next;
    final (title, detail, action, onTap) = switch (deed) {
      null when empty => (
        'ابدأ بخطوة صغيرة',
        'أضف أول أذكار أو عمل يومي وابدأ مداومتك',
        'أضف وردك الأول',
        onAdd,
      ),
      null => ('أتممت ورد اليوم', 'بارك الله في مداومتك', null, null),
      final deed when deed.opens => (
        deed.title,
        deed.detail,
        deed.begun ? 'أكمل' : 'ابدأ',
        () => onOpen(deed.id),
      ),
      final deed => (
        deed.title,
        deed.detail,
        'تم الإنجاز',
        () => onToggle(deed.id),
      ),
    };
    return AnimatedSize(
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeInOutCubic,
      alignment: Alignment.topCenter,
      clipBehavior: Clip.none,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 460),
        switchInCurve: const Interval(.35, 1, curve: Curves.easeOutCubic),
        switchOutCurve: const Interval(.6, 1, curve: Curves.easeIn),
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topCenter,
          clipBehavior: Clip.none,
          children: [
            for (final child in previous)
              Positioned(top: 0, left: 0, right: 0, child: child),
            ?current,
          ],
        ),
        child: Padding(
          key: ValueKey(deed?.id ?? empty),
          padding: const EdgeInsets.symmetric(horizontal: 26),
          child: Column(
            children: [
              // What leaves keeps its own line breaks.
              const SizedBox(width: double.infinity),
              Text(
                title,
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: _titled(p.serif(33)),
              ),
              const SizedBox(height: 4),
              Text(
                detail,
                textAlign: TextAlign.center,
                style: p.sans(15, color: p.soft),
              ),
              if (action != null) ...[
                const SizedBox(height: 20),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 210),
                  child: HorizonButton(label: action, onTap: onTap),
                ),
              ],
              if (deed != null && deed.opens) ...[
                const SizedBox(height: 4),
                Semantics(
                  button: true,
                  label: 'تسجيل منجز',
                  excludeSemantics: true,
                  onTap: () => onToggle(deed.id),
                  child: TextButton(
                    onPressed: () => onToggle(deed.id),
                    style: TextButton.styleFrom(
                      foregroundColor: p.accent,
                      minimumSize: const Size(48, 48),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      'سجّله منجزًا',
                      style: p.sans(14.5, color: p.soft),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A row that glides to its new place when the day moves on.
class _Row extends StatefulWidget {
  const _Row({
    required this.deed,
    required this.index,
    required this.last,
    required this.onOpen,
    required this.onToggle,
  });

  final DailyWirdDeed deed;
  final int index;
  final bool last;
  final VoidCallback onOpen, onToggle;

  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> with SingleTickerProviderStateMixin {
  late final _glide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );
  double _from = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_glide.isDismissed) {
      MediaQuery.disableAnimationsOf(context)
          ? _glide.value = 1
          : _glide.forward();
    }
  }

  @override
  void didUpdateWidget(_Row old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index || MediaQuery.disableAnimationsOf(context)) {
      return;
    }
    final box = context.findRenderObject() as RenderBox?;
    final height = box != null && box.hasSize ? box.size.height : 75.0;
    _from = (old.index - widget.index) * height;
    _glide.forward(from: .001);
  }

  @override
  void dispose() {
    _glide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = HorizonPalette.of(context);
    final deed = widget.deed;
    return AnimatedBuilder(
      animation: _glide,
      builder: (context, child) => Transform.translate(
        offset: Offset(
          0,
          _from * (1 - Curves.easeInOutCubic.transform(_glide.value)),
        ),
        child: Opacity(
          // A row that has just arrived waits for the others to make room.
          opacity: _from == 0
              ? const Interval(
                  .5,
                  1,
                  curve: Curves.easeOut,
                ).transform(_glide.value)
              : 1,
          child: child,
        ),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: widget.last
              ? null
              : Border(bottom: BorderSide(color: p.line)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 74),
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: deed.opens ? widget.onOpen : widget.onToggle,
                  borderRadius: BorderRadius.circular(18),
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 300),
                    opacity: deed.done ? .58 : 1,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        children: [
                          SizedBox.square(
                            dimension: 42,
                            child: OverflowBox(
                              maxWidth: 60,
                              maxHeight: 60,
                              child: Planet(
                                deed.planet,
                                dark: p.dark,
                                size: 60,
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  deed.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: _titled(p.serif(18)),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  deed.detail,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: p.sans(13, color: p.faint),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              _Mark(done: deed.done, onTap: widget.onToggle),
            ],
          ),
        ),
      ),
    );
  }
}

/// The ring at the end of a row: empty, or closed with a tick.
class _Mark extends StatelessWidget {
  const _Mark({required this.done, required this.onTap});

  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = HorizonPalette.of(context);
    return Semantics(
      button: true,
      label: done ? 'إلغاء الإنجاز' : 'تسجيل منجز',
      child: InkResponse(
        onTap: onTap,
        radius: 26,
        child: SizedBox.square(
          dimension: 48,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOut,
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: p.accent.withValues(alpha: done ? .16 : 0),
                border: Border.all(
                  width: 1.6,
                  color: done ? p.accent.withValues(alpha: 0) : p.faint,
                ),
              ),
              child: AnimatedScale(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutBack,
                scale: done ? 1 : 0,
                child: HorizonIcon(
                  HorizonGlyph.check,
                  color: p.accent,
                  size: 16,
                  stroke: 2.4,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
