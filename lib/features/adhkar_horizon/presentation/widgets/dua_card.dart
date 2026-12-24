import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/adhkar_page_data.dart';
import '../../domain/arabic_text.dart';
import '../../domain/horizon_motion.dart';
import 'horizon_icons.dart';
import 'horizon_parts.dart';
import 'horizon_theme.dart';
import 'wird_items.dart';

BoxDecoration duaCardDecoration(HorizonTheme t, double open) => BoxDecoration(
  color: Color.lerp(t.card, t.cardOpen, open),
  borderRadius: BorderRadius.circular(24),
  border: Border.all(color: t.cardLine),
  boxShadow: t.cardShadow,
);

/// Title with the searched letters in colour.
TextSpan matchSpan(String title, String query, HorizonTheme t) {
  final style = t.serif(18, height: 1.45);
  final hit = query.trim().isEmpty ? null : ArabicText.find(title, query);
  if (hit == null) return TextSpan(text: title, style: style);
  return TextSpan(
    style: style,
    children: [
      TextSpan(text: title.substring(0, hit.$1)),
      TextSpan(
        text: title.substring(hit.$1, hit.$2),
        style: TextStyle(color: t.match),
      ),
      TextSpan(text: title.substring(hit.$2)),
    ],
  );
}

/// The background of the card that leads to Hisn al-Muslim.
class DuasCardGround extends StatelessWidget {
  const DuasCardGround({
    super.key,
    required this.theme,
    this.radius = 26,
    this.child,
  });

  final HorizonTheme theme;
  final double radius;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: theme.cardLine),
      boxShadow: theme.cardShadow,
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: theme.duas,
        stops: const [0, .62],
      ),
    ),
    child: child,
  );
}

/// One dua. A tap opens it where it is.
class DuaCard extends StatefulWidget {
  const DuaCard({
    super.key,
    required this.theme,
    required this.dua,
    required this.planet,
    required this.open,
    required this.favourite,
    required this.query,
    required this.counted,
    required this.onOpen,
    required this.onCount,
    required this.onFavourite,
    required this.onShare,
  });

  final HorizonTheme theme;
  final Dua dua;
  final String planet, query;
  final bool open, favourite;
  final int counted;
  final VoidCallback onOpen, onFavourite;
  final ValueChanged<int> onCount;
  final VoidCallback? onShare;

  @override
  State<DuaCard> createState() => _DuaCardState();
}

class _DuaCardState extends State<DuaCard> with SingleTickerProviderStateMixin {
  late final AnimationController _o = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
    reverseDuration: const Duration(milliseconds: 620),
    value: widget.open ? 1 : 0,
  );
  final _bodyKey = GlobalKey();
  bool _copied = false;
  Timer? _copyTimer;

  @override
  void didUpdateWidget(DuaCard old) {
    super.didUpdateWidget(old);
    if (old.open == widget.open) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _o.value = widget.open ? 1 : 0;
      return;
    }
    if (!widget.open) {
      _o.reverse();
      return;
    }
    _o.forward();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  /// Brings the end of a long dua into view while it opens, never its start
  /// out of it.
  void _reveal() {
    final body = _bodyKey.currentContext?.size;
    if (!mounted || body == null) return;
    final list = Scrollable.of(context);
    final view = list.context.findRenderObject()! as RenderBox;
    final box = context.findRenderObject()! as RenderBox;
    final top = box.localToGlobal(Offset.zero, ancestor: view).dy;
    final over = top + 82 + body.height - (view.size.height - 84);
    final by = math.min(over, top - 12);
    if (by <= 0) return;
    // The list grows with the card, so its end is not known yet.
    final from = list.position.pixels;
    void follow() {
      if (!mounted || !widget.open) return;
      list.position.jumpTo(
        (from + by * Horizon.spring(_o.value, 1)).clamp(
          0,
          list.position.maxScrollExtent,
        ),
      );
    }

    _o.addListener(follow);
    void done(AnimationStatus s) {
      if (s == AnimationStatus.forward) return;
      _o
        ..removeListener(follow)
        ..removeStatusListener(done);
    }

    _o.addStatusListener(done);
  }

  @override
  void dispose() {
    _copyTimer?.cancel();
    _o.dispose();
    super.dispose();
  }

  Future<void> _copy() async {
    final d = widget.dua;
    await Clipboard.setData(
      ClipboardData(text: d.source.isEmpty ? d.text : '${d.text}\n${d.source}'),
    );
    if (!mounted) return;
    HapticFeedback.selectionClick();
    setState(() => _copied = true);
    _copyTimer?.cancel();
    _copyTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme, d = widget.dua;
    final body = _body(t, d);
    return AnimatedBuilder(
      animation: _o,
      builder: (context, _) {
        final back = _o.status == AnimationStatus.reverse;
        final o = back
            ? 1 - Horizon.spring(1 - _o.value, 1)
            : Horizon.spring(_o.value, 1);
        final shown = Horizon.smooth(.35, .95, o);
        return Container(
          clipBehavior: Clip.antiAlias,
          decoration: duaCardDecoration(t, o),
          child: Column(
            children: [
              Semantics(
                button: true,
                expanded: widget.open,
                label: d.title,
                onTap: widget.onOpen,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  onTap: widget.onOpen,
                  child: SizedBox(
                    height: 82,
                    child: Row(
                      children: [
                        const SizedBox(width: 9),
                        Planet(widget.planet, dark: t.dark),
                        const SizedBox(width: 5),
                        Expanded(
                          child: ExcludeSemantics(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Transform.translate(
                                  offset: Offset(0, 13 * o),
                                  child: Text.rich(
                                    matchSpan(d.title, widget.query, t),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Opacity(
                                  opacity: 1 - Horizon.clamp01(o * 2.2),
                                  child: Text.rich(
                                    dhikrSpan(
                                      d.text,
                                      size: 17,
                                      color: t.faint,
                                      height: 1.5,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        AnimatedScale(
                          scale: widget.favourite ? 1 : .5,
                          duration: const Duration(milliseconds: 320),
                          curve: Curves.easeOutCubic,
                          child: AnimatedOpacity(
                            opacity: widget.favourite ? 1 : 0,
                            duration: const Duration(milliseconds: 200),
                            child: HorizonIcon(
                              HorizonGlyph.bookmark,
                              color: t.soft,
                              size: 20,
                              filled: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 18),
                      ],
                    ),
                  ),
                ),
              ),
              if (o > 0)
                ClipRect(
                  child: Align(
                    alignment: Alignment.topCenter,
                    heightFactor: o,
                    child: Faded(
                      key: _bodyKey,
                      shown,
                      child: Transform.translate(
                        offset: Offset(0, -12 * (1 - shown)),
                        child: body,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _body(HorizonTheme t, Dua d) => Column(
    children: [
      if (d.note case final note?)
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
          child: BalancedText(
            TextSpan(
              text: note,
              style: t.sans(13.5, color: t.soft, height: 1.7),
            ),
          ),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
        child: BalancedText(
          dhikrSpan(d.text, size: 26, color: t.text, height: 1.92),
        ),
      ),
      if (d.source.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
          child: Text(
            d.source,
            textAlign: TextAlign.center,
            style: t.sans(13, color: t.faint),
          ),
        ),
      if (d.count > 1)
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 0),
          child: _Counter(
            theme: t,
            count: widget.counted,
            of: d.count,
            onTap: () {
              final n = widget.counted >= d.count ? 1 : widget.counted + 1;
              n == d.count
                  ? HapticFeedback.mediumImpact()
                  : HapticFeedback.lightImpact();
              widget.onCount(n);
            },
          ),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 18, 14, 14),
        child: Row(
          children: [
            Expanded(child: _favourite(t)),
            const SizedBox(width: 8),
            RoundButton(
              theme: t,
              glyph: _copied ? HorizonGlyph.check : HorizonGlyph.copy,
              label: _copied ? 'نُسخ' : 'نسخ',
              size: 46,
              icon: 19,
              stroke: _copied ? 2.4 : 1.8,
              onTap: _copy,
            ),
            if (widget.onShare case final share?) ...[
              const SizedBox(width: 8),
              RoundButton(
                theme: t,
                glyph: HorizonGlyph.share,
                label: 'مشاركة',
                size: 46,
                icon: 19,
                stroke: 1.8,
                onTap: share,
              ),
            ],
          ],
        ),
      ),
    ],
  );

  Widget _favourite(HorizonTheme t) {
    final on = widget.favourite;
    final color = on ? t.onKept : t.onPrimary;
    return HorizonTap(
      onTap: widget.onFavourite,
      selected: on,
      label: on ? 'في المفضلة' : 'أضف للمفضلة',
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        height: 46,
        decoration: BoxDecoration(
          color: on ? t.kept : t.primary.first,
          borderRadius: BorderRadius.circular(23),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            HorizonIcon(
              HorizonGlyph.bookmark,
              color: color,
              size: 17,
              stroke: 2,
              filled: on,
            ),
            const SizedBox(width: 7),
            Text(
              on ? 'في المفضلة' : 'أضف للمفضلة',
              style: t.sans(14.5, bold: true, color: color),
            ),
          ],
        ),
      ),
    );
  }
}

/// A small bar for what is said a few times: no beads, no new page.
class _Counter extends StatelessWidget {
  const _Counter({
    required this.theme,
    required this.count,
    required this.of,
    required this.onTap,
  });

  final HorizonTheme theme;
  final int count, of;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = theme, done = count >= of;
    return HorizonTap(
      onTap: onTap,
      sink: .02,
      label: done ? 'تم، $of من $of' : '$count من $of',
      child: Container(
        height: 58,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: t.counter,
          borderRadius: BorderRadius.circular(29),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: count / of),
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                builder: (context, v, _) => Align(
                  alignment: Alignment.centerRight,
                  child: FractionallySizedBox(
                    widthFactor: v.clamp(0, 1),
                    heightFactor: 1,
                    child: ColoredBox(color: t.counterFill),
                  ),
                ),
              ),
            ),
            Center(
              child: done
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        HorizonIcon(
                          HorizonGlyph.check,
                          color: t.text,
                          size: 18,
                          stroke: 2.4,
                        ),
                        const SizedBox(width: 7),
                        Text('تم', style: t.sans(15.5, bold: true)),
                      ],
                    )
                  : Text.rich(
                      numbers('$count من $of', t, 15.5, t.text, bold: true),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Centred words in lines of about the same length.
class BalancedText extends StatelessWidget {
  const BalancedText(this.span, {super.key});

  final TextSpan span;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final p = TextPainter(
        text: span,
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.center,
      );
      int lines(double w) =>
          (p..layout(maxWidth: w)).computeLineMetrics().length;
      final n = lines(box.maxWidth);
      var low = box.maxWidth * .4, high = box.maxWidth;
      if (n > 1 && n < 7) {
        while (high - low > 4) {
          final mid = (low + high) / 2;
          lines(mid) > n ? low = mid : high = mid;
        }
      }
      p.dispose();
      return Center(
        child: SizedBox(
          width: high,
          child: Text.rich(span, textAlign: TextAlign.center),
        ),
      );
    },
  );
}
