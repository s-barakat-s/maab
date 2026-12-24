import 'package:flutter/material.dart';

import '../../domain/adhkar_page_data.dart';
import '../../domain/arabic_text.dart';
import '../../domain/horizon_motion.dart';
import 'horizon_icons.dart';
import 'horizon_parts.dart';
import 'horizon_theme.dart';
import 'wird_items.dart';

/// "اختر من الأذكار": search or browse, and tap to add.
class PickerSheet extends StatefulWidget {
  const PickerSheet({
    super.key,
    required this.theme,
    required this.height,
    required this.bottom,
    required this.keyboard,
    required this.library,
    required this.taken,
    required this.onAdd,
    required this.onWrite,
    required this.onClosed,
  });

  final HorizonTheme theme;

  /// Height of the whole page, the safe area under it, and the keyboard.
  final double height, bottom, keyboard;
  final List<DhikrChoice> library;

  /// Ids that are already in the wird.
  final Set<String> taken;
  final ValueChanged<List<DhikrChoice>> onAdd;

  /// Nothing found: add the words as they were typed.
  final ValueChanged<String> onWrite;
  final VoidCallback onClosed;

  static const top = 184.0;

  @override
  State<PickerSheet> createState() => PickerSheetState();
}

class PickerSheetState extends State<PickerSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _v = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
    reverseDuration: const Duration(milliseconds: 600),
  );
  final _query = TextEditingController();
  final _focus = FocusNode();
  final _picked = <String, DhikrChoice>{};
  late final List<(DhikrChoice, String)> _all = [
    for (final c in widget.library)
      (c, ArabicText.plain('${c.text} ${c.label ?? ''}')),
  ];
  late List<DhikrChoice> _shown = widget.library;
  double _pull = 0;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      MediaQuery.disableAnimationsOf(context) ? _v.value = 1 : _v.forward();
    });
  }

  @override
  void dispose() {
    _v.dispose();
    _query.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> close([VoidCallback? then]) async {
    if (_closing) return;
    _closing = true;
    _focus.unfocus();
    then?.call();
    if (MediaQuery.disableAnimationsOf(context)) {
      _v.value = 0;
    } else {
      await _v.reverse();
    }
    if (mounted) widget.onClosed();
  }

  void _search(String q) => setState(() {
    final p = ArabicText.plain(q);
    _shown = p.isEmpty
        ? widget.library
        : [
            for (final (c, text) in _all)
              if (ArabicText.matches(text, p)) c,
          ];
  });

  void _toggle(DhikrChoice c) => setState(() {
    if (_picked.remove(c.id) == null) _picked[c.id] = c;
  });

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final h = widget.height - PickerSheet.top;
    final typed = _query.text.trim();
    final body = Column(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragUpdate: (d) =>
              setState(() => _pull = (_pull + d.delta.dy).clamp(0, h)),
          onVerticalDragEnd: (d) {
            if (_pull > 110 || (d.primaryVelocity ?? 0) > 700) {
              close();
            } else {
              setState(() => _pull = 0);
            }
          },
          child: SizedBox(
            height: 84,
            child: Stack(
              children: [
                Positioned(
                  top: 11,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: t.outline,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 30,
                  right: 24,
                  child: Text(
                    'اختر من الأذكار',
                    style: t.serif(23, height: 36 / 23),
                  ),
                ),
                Positioned(
                  top: 28,
                  left: 20,
                  child: RoundButton(
                    theme: t,
                    glyph: HorizonGlyph.close,
                    label: 'إغلاق',
                    size: 40,
                    icon: 18,
                    stroke: 2,
                    color: t.soft,
                    onTap: close,
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: HorizonSearch(
            theme: t,
            controller: _query,
            focus: _focus,
            hint: 'ابحث باسم الذكر أو كلمة منه',
            onChanged: _search,
          ),
        ),
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: _shown.isEmpty
                    ? _Nothing(
                        theme: t,
                        query: typed,
                        onWrite: () => close(() => widget.onWrite(typed)),
                      )
                    : ListView.builder(
                        padding: EdgeInsets.fromLTRB(
                          20,
                          22,
                          20,
                          116 + widget.bottom + widget.keyboard,
                        ),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        itemCount: _shown.length + 1,
                        itemBuilder: (context, i) => i == 0
                            ? Padding(
                                padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
                                child: Text(
                                  typed.isEmpty
                                      ? 'مقترحة لك'
                                      : ArabicText.results(_shown.length),
                                  style: t.sans(
                                    13.5,
                                    color: t.faint,
                                    height: 20 / 13.5,
                                  ),
                                ),
                              )
                            : _ChoiceRow(
                                key: ValueKey(_shown[i - 1].id),
                                theme: t,
                                choice: _shown[i - 1],
                                picked: _picked.containsKey(_shown[i - 1].id),
                                taken: widget.taken.contains(_shown[i - 1].id),
                                onTap: () => _toggle(_shown[i - 1]),
                              ),
                      ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: EdgeFade(
                  color: t.sheet.last,
                  height: 150 + widget.bottom,
                  solid: .45,
                ),
              ),
              Positioned(
                left: 20,
                right: 20,
                bottom: 16 + widget.bottom,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 220),
                  opacity: _picked.isEmpty ? .32 : 1,
                  child: PrimaryButton(
                    theme: t,
                    label: 'تم',
                    height: 58,
                    size: 17,
                    width: double.infinity,
                    enabled: _picked.isNotEmpty,
                    onTap: () =>
                        close(() => widget.onAdd(_picked.values.toList())),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );

    return AnimatedBuilder(
      animation: _v,
      builder: (context, child) {
        // Closing is quicker than opening, and never starts with a jump.
        final v = _v.status == AnimationStatus.reverse
            ? 1 - Horizon.spring(1 - _v.value, 1)
            : Horizon.spring(_v.value, 1);
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: close,
                child: Opacity(
                  opacity: v * (1 - _pull / h * .6),
                  child: ColoredBox(color: t.scrim),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              height: h,
              top: PickerSheet.top + (1 - v) * (h + 10) + _pull,
              child: child!,
            ),
          ],
        );
      },
      child: DecoratedBox(
        decoration: sheetDecoration(t),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(34)),
          child: body,
        ),
      ),
    );
  }
}

class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({
    super.key,
    required this.theme,
    required this.choice,
    required this.picked,
    required this.taken,
    required this.onTap,
  });

  final HorizonTheme theme;
  final DhikrChoice choice;
  final bool picked, taken;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = theme;
    return HorizonTap(
      onTap: onTap,
      sink: .012,
      selected: picked,
      label: '${choice.text}، ${ArabicText.times(choice.count)}',
      child: Container(
        height: 82,
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: t.line)),
        ),
        child: Row(
          children: [
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text.rich(
                    dhikrSpan(
                      choice.text,
                      size: 20.5,
                      color: t.text,
                      height: 40 / 20.5,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text.rich(
                    numbers(
                      '${ArabicText.times(choice.count)}${taken ? ' · في وردك' : ''}',
                      t,
                      13,
                      t.faint,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: picked ? t.primary.first : t.fill,
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                transitionBuilder: (child, a) => ScaleTransition(
                  scale: Tween(begin: .6, end: 1.0).animate(a),
                  child: FadeTransition(opacity: a, child: child),
                ),
                child: HorizonIcon(
                  picked ? HorizonGlyph.check : HorizonGlyph.plus,
                  key: ValueKey(picked),
                  color: picked ? t.onPrimary : t.text,
                  size: 19,
                  stroke: picked ? 2.4 : 2,
                ),
              ),
            ),
            const SizedBox(width: 2),
          ],
        ),
      ),
    );
  }
}

class _Nothing extends StatelessWidget {
  const _Nothing({
    required this.theme,
    required this.query,
    required this.onWrite,
  });

  final HorizonTheme theme;
  final String query;
  final VoidCallback onWrite;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(40, 46, 40, 0),
    child: Column(
      children: [
        Text('لم نجد هذا الذكر', style: theme.serif(20)),
        const SizedBox(height: 6),
        Text(
          'يمكنك إضافته بكلماتك كما كتبته.',
          textAlign: TextAlign.center,
          style: theme.sans(14.5, color: theme.soft),
        ),
        const SizedBox(height: 20),
        OutlineAction(
          theme: theme,
          glyph: HorizonGlyph.plus,
          label: 'أضفه كما كتبته',
          onTap: onWrite,
          width: 200,
        ),
      ],
    ),
  );
}

/// The quiet outlined buttons.
class OutlineAction extends StatelessWidget {
  const OutlineAction({
    super.key,
    required this.theme,
    required this.glyph,
    required this.label,
    required this.onTap,
    this.width,
  });

  final HorizonTheme theme;
  final HorizonGlyph glyph;
  final String label;
  final VoidCallback onTap;
  final double? width;

  @override
  Widget build(BuildContext context) => HorizonTap(
    onTap: onTap,
    label: label,
    child: Container(
      width: width,
      height: 54,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(27),
        border: Border.all(color: theme.outline),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          HorizonIcon(glyph, color: theme.text, size: 18, stroke: 2),
          const SizedBox(width: 9),
          Text(label, style: theme.sans(15, bold: true)),
        ],
      ),
    ),
  );
}
