import 'package:flutter/material.dart';

import '../../../adhkar_strand/data/mushaf_fonts.dart';
import '../../domain/arabic_text.dart';
import '../../domain/horizon_motion.dart';
import 'horizon_icons.dart';
import 'horizon_theme.dart';

/// Anything that can be tapped: it gives way a little under the finger.
class HorizonTap extends StatefulWidget {
  const HorizonTap({
    super.key,
    required this.onTap,
    required this.child,
    this.label,
    this.enabled = true,
    this.selected,
    this.sink = .035,
    this.onHold,
  });

  final VoidCallback onTap;
  final Widget child;
  final String? label;
  final bool enabled;
  final bool? selected;
  final double sink;

  /// Repeats while the finger stays down, faster and faster.
  final VoidCallback? onHold;

  @override
  State<HorizonTap> createState() => _HorizonTapState();
}

class _HorizonTapState extends State<HorizonTap> {
  bool _down = false;
  int _hold = 0;

  void _set(bool v) {
    if (mounted && _down != v) setState(() => _down = v);
  }

  Future<void> _repeat() async {
    final turn = ++_hold;
    for (var i = 0; mounted && turn == _hold && widget.enabled; i++) {
      widget.onHold!();
      await Future<void>.delayed(
        Duration(milliseconds: i < 6 ? 130 : (i < 24 ? 60 : 24)),
      );
    }
  }

  @override
  void dispose() {
    _hold++;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: widget.enabled,
    selected: widget.selected,
    label: widget.label,
    excludeSemantics: widget.label != null,
    onTap: widget.enabled ? widget.onTap : null,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTapDown: widget.enabled ? (_) => _set(true) : null,
      onTapCancel: () => _set(false),
      onTapUp: (_) => _set(false),
      onTap: widget.enabled ? widget.onTap : null,
      onLongPressStart: widget.enabled && widget.onHold != null
          ? (_) => _repeat()
          : null,
      onLongPressEnd: widget.onHold == null
          ? null
          : (_) {
              _hold++;
              _set(false);
            },
      child: AnimatedScale(
        scale: _down ? 1 - widget.sink : 1,
        duration: Duration(milliseconds: _down ? 90 : 180),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    ),
  );
}

/// Opacity that costs nothing at 0 and 1, and cannot be tapped when faint.
class Faded extends StatelessWidget {
  const Faded(this.value, {super.key, required this.child, this.taps = true});

  final double value;
  final Widget child;
  final bool taps;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: !taps || value < .5,
    child: Opacity(opacity: value.clamp(0, 1), child: child),
  );
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.theme,
    required this.label,
    required this.onTap,
    this.width,
    this.height = 54,
    this.size = 16.5,
    this.enabled = true,
    this.labelOpacity = 1,
  });

  final HorizonTheme theme;
  final String label;
  final VoidCallback onTap;
  final double? width;
  final double height, size, labelOpacity;
  final bool enabled;

  @override
  Widget build(BuildContext context) => HorizonTap(
    onTap: onTap,
    enabled: enabled,
    label: label,
    child: Container(
      width: width,
      height: height,
      alignment: Alignment.center,
      padding: EdgeInsets.symmetric(horizontal: width == null ? 20 : 0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(height / 2),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: theme.primary,
        ),
        boxShadow: theme.primaryShadow,
      ),
      child: Text(
        label,
        style: theme.sans(
          size,
          bold: true,
          color: theme.onPrimary.withValues(alpha: labelOpacity),
        ),
      ),
    ),
  );
}

class RoundButton extends StatelessWidget {
  const RoundButton({
    super.key,
    required this.theme,
    required this.glyph,
    required this.label,
    required this.onTap,
    this.size = 54,
    this.icon = 21,
    this.stroke = 1.7,
    this.color,
  });

  final HorizonTheme theme;
  final HorizonGlyph glyph;
  final String label;
  final VoidCallback onTap;
  final double size, icon, stroke;
  final Color? color;

  @override
  Widget build(BuildContext context) => HorizonTap(
    onTap: onTap,
    label: label,
    sink: .07,
    child: Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, color: theme.fill),
      child: HorizonIcon(
        glyph,
        color: color ?? theme.text,
        size: icon,
        stroke: stroke,
      ),
    ),
  );
}

/// The small planet of a wird or a section.
class Planet extends StatelessWidget {
  const Planet(this.name, {super.key, required this.dark, this.size = 54});

  final String name;
  final bool dark;
  final double size;

  static AssetImage asset(String name, {required bool dark}) => AssetImage(
    'assets/adhkar_horizon/planet_${name}_${dark ? 'dark' : 'light'}.png',
  );

  @override
  Widget build(BuildContext context) => Image(
    image: asset(name, dark: dark),
    width: size,
    height: size,
    filterQuality: FilterQuality.medium,
    excludeFromSemantics: true,
    errorBuilder: (_, _, _) => SizedBox.square(dimension: size),
  );
}

/// The words of a dhikr in the mushaf hand. A text typed without diacritics is
/// set in Amiri: the mushaf hand drops the dots of a final ي.
TextSpan dhikrSpan(
  String text, {
  required double size,
  required Color color,
  double height = 1.9,
}) {
  if (!ArabicText.hasMarks(text)) {
    return TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: 'Amiri',
        fontSize: size,
        height: height * .92,
        color: color,
      ),
    );
  }
  final parts = text
      .replaceAll('*', '')
      .replaceAll('\u0652', '\u06E1')
      .split('،');
  return TextSpan(
    style: TextStyle(
      fontFamily: MushafFonts.hafs,
      fontFamilyFallback: const ['Amiri'],
      fontSize: size,
      height: height,
      color: color,
    ),
    children: [
      for (var i = 0; i < parts.length; i++) ...[
        TextSpan(text: parts[i]),
        if (i < parts.length - 1)
          TextSpan(
            text: '،',
            style: TextStyle(fontFamily: 'ThmanyahSans', fontSize: size * .92),
          ),
      ],
    ],
  );
}

/// The search fields of the pages.
class HorizonSearch extends StatelessWidget {
  const HorizonSearch({
    super.key,
    required this.theme,
    required this.controller,
    required this.focus,
    required this.hint,
    this.height = 54,
    this.onChanged,
  });

  final HorizonTheme theme;
  final TextEditingController controller;
  final FocusNode focus;
  final String hint;
  final double height;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([focus, controller]),
    builder: (context, _) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: focus.requestFocus,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: height,
        padding: const EdgeInsetsDirectional.only(start: 18, end: 6),
        decoration: BoxDecoration(
          color: theme.field,
          borderRadius: BorderRadius.circular(height / 2),
          border: Border.all(
            width: 1.5,
            color: theme.fieldLine.withValues(
              alpha: focus.hasFocus ? theme.fieldLine.a : 0,
            ),
          ),
        ),
        child: Row(
          children: [
            HorizonIcon(
              HorizonGlyph.search,
              color: theme.soft,
              size: 19,
              stroke: 1.9,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: TextField(
                controller: controller,
                focusNode: focus,
                onChanged: onChanged,
                textInputAction: TextInputAction.search,
                autocorrect: false,
                enableSuggestions: false,
                cursorColor: theme.text,
                cursorWidth: 1.5,
                style: theme.sans(15),
                decoration: InputDecoration.collapsed(
                  hintText: hint,
                  hintStyle: theme.sans(15, color: theme.soft),
                ),
              ),
            ),
            if (controller.text.isNotEmpty)
              HorizonTap(
                label: 'مسح البحث',
                sink: .1,
                onTap: () {
                  controller.clear();
                  onChanged?.call('');
                },
                child: SizedBox.square(
                  dimension: 40,
                  child: Center(
                    child: HorizonIcon(
                      HorizonGlyph.close,
                      color: theme.soft,
                      size: 16,
                      stroke: 2,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Ground colour that hides what scrolls under an edge.
class EdgeFade extends StatelessWidget {
  const EdgeFade({
    super.key,
    required this.color,
    required this.height,
    this.top = false,
    this.solid = .5,
  });

  final Color color;
  final double height, solid;
  final bool top;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      height: height,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: top ? Alignment.bottomCenter : Alignment.topCenter,
          end: top ? Alignment.topCenter : Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0), color, color],
          stops: [0, solid, 1],
        ),
      ),
    ),
  );
}

/// Lets a list dissolve at its top edge once it has been scrolled.
class TopFade extends StatelessWidget {
  const TopFade({
    super.key,
    required this.scroll,
    required this.height,
    required this.child,
  });

  final ScrollController scroll;
  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: scroll,
    builder: (context, child) {
      final moved = scroll.hasClients && scroll.positions.length == 1
          ? scroll.offset
          : 0.0;
      final a = 1 - Horizon.clamp01(moved / 16);
      return ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (r) => LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.fromRGBO(0, 0, 0, a), const Color(0xFF000000)],
          stops: [0, (height / r.height).clamp(0, 1)],
        ).createShader(r),
        child: child,
      );
    },
    child: child,
  );
}

/// A short question from the bottom of the page.
class ConfirmSheet extends StatelessWidget {
  const ConfirmSheet({
    super.key,
    required this.theme,
    required this.open,
    required this.title,
    required this.yes,
    required this.no,
    required this.onYes,
    required this.onNo,
    required this.onDismiss,
    required this.bottom,
  });

  final HorizonTheme theme;
  final bool open;
  final String title, yes, no;
  final VoidCallback onYes, onNo, onDismiss;
  final double bottom;

  static const height = 226.0;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    excluding: !open,
    child: IgnorePointer(
      ignoring: !open,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onDismiss,
              child: AnimatedOpacity(
                opacity: open ? 1 : 0,
                duration: const Duration(milliseconds: 260),
                child: ColoredBox(color: theme.scrim),
              ),
            ),
          ),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeOutCubic,
            left: 0,
            right: 0,
            bottom: open ? 0 : -(height + bottom + 20),
            child: Container(
              padding: EdgeInsets.fromLTRB(20, 30, 20, 20 + bottom),
              decoration: sheetDecoration(theme),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: theme.serif(22),
                  ),
                  const SizedBox(height: 22),
                  PrimaryButton(
                    theme: theme,
                    label: yes,
                    onTap: onYes,
                    width: double.infinity,
                    height: 56,
                  ),
                  const SizedBox(height: 4),
                  HorizonTap(
                    onTap: onNo,
                    label: no,
                    child: SizedBox(
                      height: 50,
                      width: double.infinity,
                      child: Center(
                        child: Text(
                          no,
                          style: theme.sans(
                            15.5,
                            bold: true,
                            color: theme.soft,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

BoxDecoration sheetDecoration(HorizonTheme theme) => BoxDecoration(
  borderRadius: const BorderRadius.vertical(top: Radius.circular(34)),
  border: Border(top: BorderSide(color: theme.sheetLine)),
  gradient: LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: theme.sheet,
    stops: const [0, .46, 1],
  ),
);

/// Drives one [Horizon.spring], forwards and back.
class SpringCurve extends Curve {
  const SpringCurve();

  @override
  double transformInternal(double t) => Horizon.spring(t, 1);
}
