import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tasbeh/features/adhan/domain/adhan_alerts.dart';
import 'package:tasbeh/features/adhan/domain/adhan_format.dart';
import 'package:tasbeh/features/adhan/presentation/theme/adhan_theme.dart';
import 'package:tasbeh/features/adhan/presentation/widgets/adhan_icons.dart';

const _quick = Duration(milliseconds: 280);
const _press = Duration(milliseconds: 130);

/// Anything that can be touched: it gives a little under the finger.
class AdhanTap extends StatefulWidget {
  const AdhanTap({
    required this.child,
    required this.onTap,
    this.label,
    this.selected,
    this.give = .95,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final String? label;
  final bool? selected;
  final double give;

  @override
  State<AdhanTap> createState() => _AdhanTapState();
}

class _AdhanTapState extends State<AdhanTap> {
  bool _down = false;

  void _set(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: widget.onTap != null,
    label: widget.label,
    selected: widget.selected,
    excludeSemantics: widget.label != null,
    onTap: widget.onTap,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onTapDown: widget.onTap == null ? null : (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      child: AnimatedScale(
        scale: _down ? widget.give : 1,
        duration: _press,
        curve: Curves.easeOut,
        child: widget.child,
      ),
    ),
  );
}

class AdhanRoundButton extends StatelessWidget {
  const AdhanRoundButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.fill,
    required this.onTap,
    this.size = 22,
    super.key,
  });

  final AdhanIcon icon;
  final String label;
  final Color color, fill;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AdhanTap(
    onTap: onTap,
    label: label,
    give: .9,
    child: Container(
      width: 46,
      height: 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
      child: icon.draw(size: size, color: color),
    ),
  );
}

/// Title in the middle and the way back on the right.
class AdhanHeader extends StatelessWidget {
  const AdhanHeader({
    required this.title,
    required this.theme,
    required this.color,
    required this.fill,
    required this.onBack,
    super.key,
  });

  final String title;
  final AdhanTheme theme;
  final Color color, fill;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      AdhanRoundButton(
        icon: AdhanIcon.back,
        label: 'رجوع',
        size: 20,
        color: color,
        fill: fill,
        onTap: onBack,
      ),
      Expanded(
        child: Text(
          title,
          textAlign: TextAlign.center,
          maxLines: 1,
          style: theme.serif(21, color: color),
        ),
      ),
      const SizedBox(width: 46),
    ],
  );
}

class AdhanSwitch extends StatelessWidget {
  const AdhanSwitch({
    required this.on,
    required this.color,
    required this.theme,
    required this.label,
    required this.onTap,
    this.scale = 1,
    super.key,
  });

  final bool on;
  final Color color;
  final AdhanTheme theme;
  final String label;
  final double scale;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    toggled: on,
    label: label,
    onTap: onTap,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: SizedBox(
        height: 48,
        child: Center(
          widthFactor: 1,
          child: AnimatedContainer(
            duration: _quick,
            curve: Curves.easeInOutCubic,
            width: 50 * scale,
            height: 30 * scale,
            padding: EdgeInsets.all(3 * scale),
            decoration: BoxDecoration(
              color: on ? color : theme.fill,
              borderRadius: BorderRadius.circular(15 * scale),
            ),
            child: AnimatedAlign(
              duration: _quick,
              curve: Curves.easeInOutCubic,
              alignment: on ? Alignment.centerLeft : Alignment.centerRight,
              child: AnimatedContainer(
                duration: _quick,
                width: 24 * scale,
                height: 24 * scale,
                decoration: BoxDecoration(
                  color: on ? Colors.white : theme.knobOff,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A few words side by side, with a thumb that slides to the chosen one.
class AdhanSegments extends StatelessWidget {
  const AdhanSegments({
    required this.words,
    required this.selected,
    required this.onSelected,
    required this.theme,
    required this.button,
    this.number = false,
    this.fill,
    this.padding = 4,
    super.key,
  });

  final List<String> words;

  /// Null: no thumb.
  final int? selected;
  final ValueChanged<int> onSelected;
  final AdhanTheme theme;
  final (Color, Color) button;
  final bool number;
  final Color? fill;
  final double padding;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final radius = BorderRadius.circular(box.maxHeight / 2);
      return DecoratedBox(
        decoration: BoxDecoration(color: fill, borderRadius: radius),
        child: Padding(
          padding: EdgeInsets.all(padding),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (selected case final index?)
                AnimatedAlign(
                  duration: _quick,
                  curve: Curves.easeInOutCubic,
                  alignment: AlignmentDirectional(
                    2 * index / (words.length - 1) - 1,
                    0,
                  ),
                  child: FractionallySizedBox(
                    widthFactor: 1 / words.length,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [button.$1, button.$2],
                        ),
                        borderRadius: radius,
                      ),
                    ),
                  ),
                ),
              Row(
                children: [
                  for (var i = 0; i < words.length; i++)
                    Expanded(
                      child: AdhanTap(
                        label: words[i],
                        selected: i == selected,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onSelected(i);
                        },
                        child: Center(
                          child: AnimatedDefaultTextStyle(
                            duration: _quick,
                            style:
                                (number ? theme.number(16) : theme.sans(14.5))
                                    .copyWith(
                                      color: i == selected
                                          ? theme.onButton
                                          : theme.soft,
                                    ),
                            child: Text(words[i], maxLines: 1),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// A row with a name, a value and what happens when it is touched.
class AdhanRow extends StatelessWidget {
  const AdhanRow({
    required this.title,
    required this.theme,
    this.value,
    this.trailing,
    this.onTap,
    this.last = false,
    super.key,
  });

  final String title;
  final AdhanTheme theme;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final row = DecoratedBox(
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: theme.line)),
      ),
      child: Row(
        children: [
          Text(title, maxLines: 1, style: theme.sans(15.5)),
          const SizedBox(width: 12),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: trailing ?? _value(),
            ),
          ),
        ],
      ),
    );
    return onTap == null ? row : AdhanTap(onTap: onTap, give: .985, child: row);
  }

  Widget _value() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(
        child: Text(
          value ?? '',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.sans(14.5, color: theme.soft),
        ),
      ),
      if (onTap != null) ...[
        const SizedBox(width: 8),
        AdhanIcon.more.draw(size: 16, color: theme.soft),
      ],
    ],
  );
}

/// The minutes before the adhan: the value opens into its choices in place.
class AdhanReminderRow extends StatefulWidget {
  const AdhanReminderRow({
    required this.title,
    required this.minutes,
    required this.onChanged,
    required this.theme,
    required this.button,
    this.last = false,
    super.key,
  });

  final String title;

  /// Null: the prayers differ.
  final int? minutes;
  final ValueChanged<int> onChanged;
  final AdhanTheme theme;
  final (Color, Color) button;
  final bool last;

  @override
  State<AdhanReminderRow> createState() => _AdhanReminderRowState();
}

class _AdhanReminderRowState extends State<AdhanReminderRow> {
  bool _open = false;
  int _touch = 0;

  Future<void> _choose(int index) async {
    widget.onChanged(AdhanAlerts.reminders[index]);
    final touch = ++_touch;
    await Future<void>.delayed(const Duration(milliseconds: 750));
    if (mounted && touch == _touch) setState(() => _open = false);
  }

  @override
  Widget build(BuildContext context) {
    final minutes = widget.minutes;
    return AdhanRow(
      title: widget.title,
      theme: widget.theme,
      last: widget.last,
      onTap: () => setState(() => _open = !_open),
      trailing: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        switchInCurve: const Interval(.35, 1, curve: Curves.easeOut),
        switchOutCurve: const Interval(.35, 1, curve: Curves.easeIn),
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(-.06, 0),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        ),
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.centerLeft,
          children: [...previous, ?current],
        ),
        child: _open
            ? SizedBox(
                key: const ValueKey('choices'),
                width: 236,
                height: 40,
                child: AdhanSegments(
                  words: [
                    for (final value in AdhanAlerts.reminders)
                      value == 0 ? 'بدون' : '$value',
                  ],
                  selected: minutes == null
                      ? null
                      : AdhanAlerts.reminders.indexOf(minutes),
                  onSelected: _choose,
                  theme: widget.theme,
                  button: widget.button,
                  number: true,
                  padding: 0,
                ),
              )
            : Row(
                key: const ValueKey('value'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    switch (minutes) {
                      null => 'حسب كل صلاة',
                      0 => 'بدون',
                      final value => AdhanFormat.minutes(value),
                    },
                    style: widget.theme.number(14.5, color: widget.theme.soft),
                  ),
                  const SizedBox(width: 8),
                  AdhanIcon.more.draw(size: 16, color: widget.theme.soft),
                ],
              ),
      ),
    );
  }
}
