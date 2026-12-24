import 'package:flutter/material.dart';

import '../../domain/horizon_motion.dart';
import '../../domain/horizon_scene.dart';
import 'horizon_icons.dart';
import 'horizon_parts.dart';
import 'horizon_theme.dart';

/// One wird of the page, basic or custom.
class WirdEntry {
  const WirdEntry({
    required this.id,
    required this.title,
    required this.planet,
    required this.basic,
    required this.count,
    required this.progress,
    required this.action,
    this.done = false,
    this.create = false,
    this.onStart,
    this.onListen,
    this.onCustomise,
    this.onEdit,
  });

  final String id, title, planet;
  final bool basic, done, create;

  /// Words of the row, of the open wird, and of its button.
  final String count, progress, action;
  final VoidCallback? onStart, onListen, onCustomise, onEdit;
}

/// Builds the pieces of an entry at the place its [ItemLook] says. They are
/// direct children of the page's stack.
class WirdItemView {
  WirdItemView({required this.theme, required this.width});

  final HorizonTheme theme;
  final double width;

  static const _nameSize = 42.0;
  final _widths = <String, double>{};

  double nameWidth(String name) => _widths[name] ??= () {
    final p = TextPainter(
      text: TextSpan(text: name, style: theme.serif(_nameSize, height: 1.3)),
      textDirection: TextDirection.rtl,
      maxLines: 1,
    )..layout();
    final w = p.width;
    p.dispose();
    return w;
  }();

  /// The open name always fits between the margins.
  double openScale(String name) {
    final w = nameWidth(name);
    return w > width - 48 ? (width - 48) / w : 1;
  }

  List<Widget> build(
    WirdEntry e,
    ItemLook look, {
    required double height,
    required double presence,
    required VoidCallback onOpen,
    String? action,
    double actionOpacity = 1,
  }) {
    final y = look.y, line = y + Horizon.sky;
    if (y > height + 60 || y < -470) return const [];
    final w0 = nameWidth(e.title), full = openScale(e.title);
    final small = Horizon.nameScale * (full < 1 ? .92 : 1);
    final right = width - (e.basic ? 79 : 107);
    final nameX = Horizon.lerp(right - w0 * small / 2, width / 2, look.open);
    final nameY =
        Horizon.lerp(y + (e.basic ? 34 : 32), line + 81, look.open) +
        look.shift;
    final rowed = look.open == 0;
    final countText = _progressText(e, e.count, 13.5, theme.faint);

    Key key(String part) => ValueKey('${e.id}/$part');
    Widget at(
      String part,
      double top,
      double opacity,
      Widget child, {
      double? left,
      double? right,
      bool taps = false,
    }) => Positioned(
      key: key(part),
      top: top,
      left: left,
      right: right,
      child: Faded(opacity * presence, taps: taps, child: child),
    );

    return [
      if (!e.basic && look.card > .002)
        at(
          'card',
          y,
          look.card,
          Container(
            height: Horizon.card,
            decoration: BoxDecoration(
              color: theme.card,
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: theme.cardLine),
              boxShadow: theme.cardShadow,
            ),
          ),
          left: 28,
          right: 28,
        ),
      if (rowed)
        Positioned(
          key: key('tap'),
          top: y,
          left: e.basic ? 0 : 28,
          right: e.basic ? 0 : 28,
          height: e.basic ? Horizon.row : Horizon.card,
          child: IgnorePointer(
            ignoring: look.name < .5,
            child: Semantics(
              button: true,
              label: '${e.title}، ${e.count}',
              onTap: onOpen,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: onOpen,
              ),
            ),
          ),
        ),
      if (look.line > .002)
        at(
          'line',
          y + Horizon.row,
          look.line,
          Container(height: 1, color: theme.line),
          left: 28,
          right: 28,
        ),
      if (look.planet > .002)
        Positioned(
          key: key('planet'),
          top: y + (e.basic ? 7 : 19),
          left: width - (e.basic ? 73 : 96),
          child: Faded(
            look.planet * presence,
            taps: false,
            child: Transform.scale(
              scale: look.planetScale,
              child: e.create
                  ? Container(
                      width: 46,
                      height: 46,
                      margin: const EdgeInsets.all(4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: theme.primary,
                        ),
                      ),
                      child: HorizonIcon(
                        HorizonGlyph.plus,
                        color: theme.onPrimary,
                        size: 22,
                        stroke: 2,
                      ),
                    )
                  : Planet(e.planet, dark: theme.dark),
            ),
          ),
        ),
      if (look.count > .002)
        e.basic
            ? at(
                'count',
                y + 24,
                look.count,
                ExcludeSemantics(child: countText),
                left: 28,
              )
            : at(
                'count',
                y + 49,
                look.count,
                ExcludeSemantics(child: countText),
                right: 107,
              ),
      if (look.name > .002)
        Positioned(
          key: key('name'),
          left: nameX - w0 / 2,
          top: nameY - 27,
          child: Faded(
            look.name * presence,
            taps: false,
            child: Transform.scale(
              scale: Horizon.lerp(small, full, look.open),
              child: ExcludeSemantics(
                excluding: rowed,
                child: Text(
                  e.title,
                  maxLines: 1,
                  softWrap: false,
                  style: theme.serif(_nameSize, height: 1.3),
                ),
              ),
            ),
          ),
        ),
      if (look.progress > .002)
        at(
          'progress',
          line + 112 + look.shift,
          look.progress,
          Center(child: _progressText(e, e.progress, 15, theme.soft)),
          left: 0,
          right: 0,
        ),
      if (look.actions > .002)
        at(
          'actions',
          line + 168 + look.actionsShift,
          look.actions,
          _actions(e, action ?? e.action, actionOpacity),
          left: 0,
          right: 0,
          taps: true,
        ),
    ];
  }

  Widget _progressText(WirdEntry e, String text, double size, Color color) =>
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (e.done) ...[
            HorizonIcon(
              HorizonGlyph.check,
              color: color,
              size: size + 1.5,
              stroke: 2.4,
            ),
            const SizedBox(width: 6),
          ],
          Text.rich(numbers(text, theme, size, color)),
        ],
      );

  Widget _actions(WirdEntry e, String label, double labelOpacity) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      if (e.onCustomise case final onTap?) ...[
        RoundButton(
          theme: theme,
          glyph: HorizonGlyph.settings,
          label: 'تخصيص ${e.title}',
          onTap: onTap,
        ),
        const SizedBox(width: 12),
      ],
      PrimaryButton(
        theme: theme,
        label: label,
        labelOpacity: labelOpacity,
        width: 190,
        onTap: e.onStart ?? () {},
      ),
      if (e.onListen case final onTap?) ...[
        const SizedBox(width: 12),
        RoundButton(
          theme: theme,
          glyph: HorizonGlyph.headphones,
          label: 'استماع',
          onTap: onTap,
        ),
      ],
      if (e.onEdit case final onTap?) ...[
        const SizedBox(width: 12),
        HorizonTap(
          onTap: onTap,
          label: 'تعديل ${e.title}',
          child: Container(
            height: 54,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: BoxDecoration(
              color: theme.fill,
              borderRadius: BorderRadius.circular(27),
            ),
            child: Row(
              children: [
                HorizonIcon(
                  HorizonGlyph.pen,
                  color: theme.text,
                  size: 18,
                  stroke: 1.9,
                ),
                const SizedBox(width: 9),
                Text('تعديل', style: theme.sans(15, bold: true)),
              ],
            ),
          ),
        ),
      ],
    ],
  );
}

/// Latin digits in Outfit, the rest in the app's sans.
TextSpan numbers(
  String text,
  HorizonTheme theme,
  double size,
  Color color, {
  bool bold = false,
}) {
  final parts = <TextSpan>[];
  text.splitMapJoin(
    RegExp(r'[0-9/]+'),
    onMatch: (m) {
      parts.add(
        TextSpan(
          text: m[0],
          style: theme.number(
            size,
            color: color,
            weight: bold ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      );
      return '';
    },
    onNonMatch: (s) {
      if (s.isNotEmpty) parts.add(TextSpan(text: s));
      return '';
    },
  );
  return TextSpan(
    style: theme.sans(size, color: color, bold: bold),
    children: parts,
  );
}
