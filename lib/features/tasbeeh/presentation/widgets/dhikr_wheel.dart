import 'package:flutter/widgets.dart';

import 'tasbeeh_icons.dart';
import 'tasbeeh_theme.dart';

/// Vertical dhikr picker: drag or tap up/down. The chosen one is large, its
/// neighbours are small and faint.
class DhikrWheel extends StatefulWidget {
  const DhikrWheel({
    super.key,
    required this.items,
    required this.index,
    required this.onChanged,
    required this.theme,
  });

  final List<String> items;
  final int index;
  final ValueChanged<int> onChanged;
  final TasbeehTheme theme;

  static const double height = 176;
  static const double _row = 59;

  @override
  State<DhikrWheel> createState() => _DhikrWheelState();
}

class _DhikrWheelState extends State<DhikrWheel> {
  late final PageController _pages = PageController(
    initialPage: widget.index,
    viewportFraction: DhikrWheel._row / DhikrWheel.height,
  );

  @override
  void didUpdateWidget(DhikrWheel old) {
    super.didUpdateWidget(old);
    if (widget.index != old.index &&
        _pages.hasClients &&
        _pages.page?.round() != widget.index) {
      // An external selection (including a new custom phrase) must not
      // select intermediate pages back into the shared controller.
      _pages.jumpToPage(widget.index);
    }
  }

  void _go(int index) {
    if (index < 0 || index >= widget.items.length) return;
    _pages.animateToPage(
      index,
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    return SizedBox(
      height: DhikrWheel.height,
      child: Stack(
        children: [
          Positioned(top: 50, left: 50, right: 50, child: _Hairline(theme)),
          Positioned(bottom: 50, left: 50, right: 50, child: _Hairline(theme)),
          PageView.builder(
            controller: _pages,
            scrollDirection: Axis.vertical,
            itemCount: widget.items.length,
            onPageChanged: widget.onChanged,
            itemBuilder: (context, i) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: i == widget.index ? null : () => _go(i),
              child: AnimatedBuilder(
                animation: _pages,
                builder: (context, child) {
                  final page = _pages.position.hasContentDimensions
                      ? _pages.page!
                      : widget.index.toDouble();
                  final near = (1 - (page - i).abs()).clamp(0.0, 1.0);
                  final far = ((page - i).abs() - 1).clamp(0.0, 1.0);
                  return Opacity(
                    opacity: 1 - far,
                    child: OverflowBox(
                      maxHeight: 90,
                      child: Transform.scale(
                        scale: .5 + .5 * near,
                        child: Text(
                          widget.items[i],
                          maxLines: 1,
                          textAlign: TextAlign.center,
                          style: theme.devotional(
                            widget.items[i],
                            // long adhkar shrink instead of wrapping
                            widget.items[i].length > 20 ? 26 : 34,
                            color: Color.lerp(
                              theme.textFaint,
                              theme.text,
                              near,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          Positioned(
            left: 14,
            top: 44,
            child: Column(
              children: [
                _Arrow(TasbeehGlyph.up, theme, () => _go(widget.index - 1)),
                _Arrow(TasbeehGlyph.down, theme, () => _go(widget.index + 1)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Arrow extends StatelessWidget {
  const _Arrow(this.glyph, this.theme, this.onTap);

  final TasbeehGlyph glyph;
  final TasbeehTheme theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: glyph == TasbeehGlyph.up ? 'الذكر السابق' : 'الذكر التالي',
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      key: glyph == TasbeehGlyph.down
          ? const ValueKey('tasbeeh-next-phrase')
          : null,
      onTap: onTap,
      child: SizedBox(
        width: 48,
        height: 44,
        child: Align(
          alignment: glyph == TasbeehGlyph.up
              ? const Alignment(0, .7)
              : const Alignment(0, -.7),
          child: TasbeehIcon(
            glyph,
            color: theme.textFaint,
            size: 17,
            stroke: 2,
          ),
        ),
      ),
    ),
  );
}

class _Hairline extends StatelessWidget {
  const _Hairline(this.theme);

  final TasbeehTheme theme;

  @override
  Widget build(BuildContext context) {
    final clear = theme.hairline.withAlpha(0);
    return SizedBox(
      height: 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [clear, theme.hairline, theme.hairline, clear],
            stops: const [0, .3, .7, 1],
          ),
        ),
      ),
    );
  }
}
