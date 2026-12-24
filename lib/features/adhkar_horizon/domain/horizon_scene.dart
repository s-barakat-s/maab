import 'dart:math' as math;

import 'horizon_light.dart';
import 'horizon_motion.dart';

/// What the page shows when nothing moves.
class PageState {
  const PageState({required this.basics, required this.open, this.scroll = 0});

  /// The four basic wirds from the top. The open one is first, unless a custom
  /// wird is open: then they keep their natural order.
  final List<String> basics;
  final String open;
  final double scroll;

  PageState scrolled(double s) =>
      PageState(basics: basics, open: open, scroll: s);
}

/// How one wird is drawn: 0 a row (or card), 1 open under the horizon.
class ItemLook {
  const ItemLook(
    this.y,
    this.open, {
    this.shift = 0,
    this.name = 1,
    this.progress = 0,
    this.actions = 0,
    this.actionsShift = 0,
    double? planet,
    this.planetScale = 1,
    double? count,
    this.line = 0,
    double? card,
  }) : planet = planet ?? (open > 0 ? 0 : 1),
       count = count ?? (open * 4 > 1 ? 0 : 1 - open * 4),
       card = card ?? (open * 3 > 1 ? 0 : 1 - open * 3);

  /// Top on the screen.
  final double y, open;

  /// Opacities, except the shifts (in design units) and the scale.
  final double shift, name, progress, actions, actionsShift;
  final double planet, planetScale, count, line, card;

  ItemLook faded(double f) => f >= 1
      ? this
      : ItemLook(
          y,
          open,
          shift: shift,
          name: name * f,
          progress: progress * f,
          actions: actions * f,
          actionsShift: actionsShift,
          planet: planet * f,
          planetScale: planetScale,
          count: count * f,
          line: line * f,
          card: card * f,
        );
}

/// One moment of the page.
class HorizonScene {
  HorizonScene({
    required this.frames,
    required this.items,
    required this.duasY,
    required this.titleY,
    required this.header,
    required this.headerOpacity,
    required this.line,
    this.label,
    this.labelOpacity = 1,
  });

  final List<HorizonFrame> frames;
  final Map<String, ItemLook> items;
  final double duasY, titleY;

  /// The small header once the open wird has scrolled away.
  final String header;
  final double headerOpacity;

  /// Natural height of the open wird's line.
  final double line;

  /// While the light walks, the button keeps its place: whose word it shows.
  final String? label;
  final double labelOpacity;
}

/// Builds the scenes. Pure: the same input always draws the same page.
class HorizonStage {
  const HorizonStage({
    required this.basics,
    required this.customs,
    required this.lights,
    required this.width,
    required this.height,
    required this.bottom,
    required this.dark,
  });

  /// Natural order of the basic wirds, and the custom ones under them.
  final List<String> basics, customs;
  final Map<String, HorizonLight> lights;
  final double width, height, bottom;
  final bool dark;

  bool isBasic(String id) => basics.contains(id);

  HorizonLayout layout(PageState p) => HorizonLayout(
    basics: p.basics,
    customs: customs,
    open: p.open,
    bottom: bottom,
    viewport: height,
  );

  /// The page after [id] is chosen.
  PageState opened(String id) {
    final basic = isBasic(id);
    final p = PageState(
      basics: basic ? [id, ...basics.where((x) => x != id)] : basics,
      open: id,
    );
    return p.scrolled(layout(p).home(id, height, basic: basic));
  }

  double _line(PageState p) => layout(p)[p.open] - p.scroll + Horizon.sky;

  // Where the small planet of a row is.
  double _planetX(String id) => width - (isBasic(id) ? 46 : 69);
  double _planetY(String id) => isBasic(id) ? 34 : 46;
  double _planetR(String id) => isBasic(id) ? 20 : 23;

  /// Hairline under a row, except next to the open one and at the end.
  double _hairline(List<String> order, String open, String id) {
    final i = order.indexOf(id);
    if (i < 0 || id == open || i == order.length - 1 || order[i + 1] == open) {
      return 0;
    }
    return 1;
  }

  /// Rows fade out as they pass under the header.
  ItemLook _underHeader(
    ItemLook item,
    String open,
    double scroll,
    double header,
  ) => item.open > 0 ? item : item.faded(_seen(item.y, open, scroll, header));

  double _seen(double y, String open, double scroll, double header) {
    final s = Horizon.clamp01(scroll / 40);
    final rest = dark || isBasic(open) ? 44.0 : 68.0;
    final from = Horizon.lerp(rest * s, 166, header);
    final over = Horizon.lerp(1 + 43 * s, 22, header);
    return Horizon.clamp01((y + 34 - from) / over);
  }

  HorizonScene rest(PageState p) {
    final at = layout(p);
    final line = _line(p), look = OpenLook(line);
    final hide = Horizon.smooth(.5, 1, look.collapsed);
    return HorizonScene(
      frames: [HorizonFrame.at(lights[p.open]!, line)],
      items: {
        for (final id in [...basics, ...customs])
          id: id == p.open
              ? ItemLook(
                  at[id] - p.scroll,
                  1,
                  shift: look.shift,
                  name: look.name,
                  progress: look.progress,
                  actions: look.actions,
                  actionsShift: look.shift * .6,
                  planet: 0,
                  count: 0,
                )
              : _underHeader(
                  ItemLook(
                    at[id] - p.scroll,
                    0,
                    line: _hairline(p.basics, p.open, id),
                  ),
                  p.open,
                  p.scroll,
                  hide,
                ),
      },
      duasY: at.duas - p.scroll,
      titleY: 54 - p.scroll,
      header: p.open,
      headerOpacity: look.header,
      line: line,
    );
  }

  /// From one basic wird to another: the line stays, its light walks.
  HorizonScene walk(PageState p, PageState n, double x) {
    final a = p.open, b = n.open;
    final e = Horizon.smooth(0, 1.7, x), move = Horizon.spring(x, .95);
    final s = Horizon.lerp(p.scroll, 0, Horizon.spring(x, 1.1));
    final from = layout(p), to = layout(n);
    final line = Horizon.top - s + Horizon.sky, look = OpenLook(line);
    final hide = Horizon.smooth(.5, 1, look.collapsed);
    final items = <String, ItemLook>{};
    for (final id in [...basics, ...customs]) {
      if (id == a) {
        final out = 1 - Horizon.smooth(0, .38, x);
        final f = Horizon.out(.45, .95, x);
        items[id] = x < .42
            ? ItemLook(
                Horizon.top - s,
                1,
                shift: look.shift - 10 * (1 - out),
                name: look.name * out,
                progress: look.progress * out,
                actions: look.actions,
                actionsShift: look.shift * .6,
                planet: 0,
                count: 0,
              )
            : ItemLook(
                to[id] - s + 8 * (1 - f),
                0,
                name: f,
                planet: f,
                count: f,
                line: _hairline(n.basics, b, id) * f,
              );
      } else if (id == b) {
        final out = 1 - Horizon.smooth(0, .28, x);
        final f = Horizon.out(.5, 1.1, x);
        items[id] = x < .42
            ? ItemLook(
                from[id] - s,
                0,
                name: out,
                planet: out,
                count: out,
                line: _hairline(p.basics, a, id) * out,
              )
            : ItemLook(
                Horizon.top - s,
                1,
                shift: look.shift + 14 * (1 - f),
                name: look.name * f,
                progress: look.progress * f,
                actions: look.actions,
                actionsShift: look.shift * .6,
                planet: 0,
                count: 0,
              );
      } else {
        items[id] = ItemLook(
          Horizon.lerp(from[id], to[id], move) - s,
          0,
          line: Horizon.lerp(
            _hairline(p.basics, a, id),
            _hairline(n.basics, b, id),
            move,
          ),
        );
      }
      items[id] = _underHeader(items[id]!, a, s, hide);
    }
    final dip = math.sin(math.pi * Horizon.clamp01(x / 1.7));
    return HorizonScene(
      frames: [
        HorizonFrame.at(
          HorizonLight.mix(lights[a]!, lights[b]!, e),
          line,
          power: 1 - (dark ? .42 : .30) * dip,
          wide: 1 - .18 * dip,
        ),
      ],
      items: items,
      duasY: Horizon.lerp(from.duas, to.duas, move) - s,
      titleY: 54 - s,
      header: x < .25 ? a : b,
      headerOpacity:
          look.header *
          (x < .25 ? 1 - x / .25 : Horizon.clamp01((x - .25) / .2)),
      line: line,
      label: x < .4 ? a : b,
      labelOpacity: x < .4
          ? 1 - Horizon.smooth(.12, .4, x)
          : Horizon.smooth(.4, .75, x),
    );
  }

  /// A wird opens where it is; the one that was open sets like a sun.
  HorizonScene place(PageState p, PageState n, double x) {
    final a = p.open, b = n.open;
    final e = Horizon.spring(x, Horizon.placeMove);
    final from = layout(p), to = layout(n);
    double y(String id) =>
        Horizon.lerp(from[id] - p.scroll, to[id] - n.scroll, e);
    final line = _line(p), look = OpenLook(line);
    final s = Horizon.lerp(p.scroll, n.scroll, e);
    final hide =
        Horizon.smooth(.5, 1, look.collapsed) * (1 - Horizon.smooth(0, .55, x));
    final low = line < Horizon.apex;
    final home = p.basics.indexOf(a);
    final moved = isBasic(a) && n.basics.indexOf(a) != home && !isBasic(b);
    bool crosses(String id) =>
        isBasic(id) &&
        isBasic(b) &&
        id != b &&
        (p.basics.indexOf(id) < p.basics.indexOf(b)) !=
            (n.basics.indexOf(id) < n.basics.indexOf(b));

    final items = <String, ItemLook>{};
    for (final id in [...basics, ...customs]) {
      final under = _hairline(n.basics, b, id);
      ItemLook item;
      if (id == a && moved) {
        // It closes on top and lights up again in its own place.
        if (x < .34) {
          final f = 1 - Horizon.clamp01(x / .26);
          item = ItemLook(
            from[id] - p.scroll - 60 * e,
            1,
            shift: look.shift,
            name: look.name * f,
            progress: look.progress * f,
            actions: look.actions * Horizon.clamp01(1 - x / .13),
            actionsShift: look.shift * .6,
            planet: 0,
            count: 0,
          );
        } else {
          final f = Horizon.out(.60, 1.12, x);
          item = ItemLook(
            to[id] - n.scroll + (1 - e) * 60,
            0,
            name: f,
            planet: f,
            planetScale: Horizon.lerp(.55, 1, f),
            count: f,
            line: under * f,
          );
        }
      } else if (id != a && crosses(id)) {
        if (x < .3) {
          final f = 1 - Horizon.clamp01(x / .2);
          item = ItemLook(from[id] - p.scroll, 0, name: f, planet: f, count: f);
        } else {
          final f = Horizon.out(.42, .95, x);
          item = ItemLook(
            to[id] - n.scroll - (1 - e) * 40,
            0,
            name: f,
            planet: f,
            count: f,
            line: under * f,
          );
        }
      } else if (id == a) {
        final f = 1 - Horizon.clamp01(x / .13), l = Horizon.out(.18, .80, x);
        item = ItemLook(
          y(id),
          1 - e,
          shift: look.shift * (1 - e),
          name: Horizon.lerp(
            look.name,
            1,
            Horizon.smooth(low ? .35 : .15, low ? .95 : .75, x),
          ),
          progress: look.progress * f,
          actions: look.actions * f,
          actionsShift: look.shift * .6,
          planet: l,
          planetScale: isBasic(id) ? Horizon.lerp(.55, 1, l) : 1,
          count: Horizon.out(.35, .85, x),
          line: under * Horizon.out(.5, 1, x),
          card: l,
        );
      } else if (id == b) {
        final z = Horizon.out(.60, 1.18, x);
        item = ItemLook(
          y(id),
          e,
          progress: Horizon.out(.58, 1.15, x),
          actions: z,
          actionsShift: 16 * (1 - z),
          planet: 1 - Horizon.clamp01(x / .09),
          count: 1 - Horizon.clamp01(x / .16),
          card: 1 - Horizon.clamp01(x / .3),
        );
      } else {
        item = ItemLook(
          y(id),
          0,
          line: Horizon.lerp(
            _hairline(p.basics, a, id),
            under,
            Horizon.clamp01(x / .5),
          ),
        );
      }
      items[id] = id == b
          ? item.faded(
              Horizon.lerp(
                _seen(from[id] - p.scroll, a, p.scroll, hide),
                1,
                Horizon.smooth(0, .3, x),
              ),
            )
          : id == a
          // On its way back to being a row it obeys the header more and more.
          ? item.faded(Horizon.lerp(1, _seen(item.y, b, n.scroll, 0), e))
          : _underHeader(item, isBasic(a) ? b : a, s, hide);
    }

    return HorizonScene(
      frames: [
        _setting(p, n, x, e, line, moved, from, y),
        _rising(b, x, e, y(b)),
      ],
      items: items,
      duasY: Horizon.lerp(from.duas - p.scroll, to.duas - n.scroll, e),
      titleY: 54 - s,
      header: a,
      headerOpacity: look.header * (1 - Horizon.clamp01(x / .26)),
      line: line,
    );
  }

  HorizonFrame _setting(
    PageState p,
    PageState n,
    double x,
    double e,
    double line,
    bool moved,
    HorizonLayout from,
    double Function(String) y,
  ) {
    final a = lights[p.open]!, b = lights[n.open]!;
    final base = HorizonFrame.at(a, line);
    final low = line < Horizon.apex;
    final live =
        (moved ? from[p.open] - p.scroll - 120 * e : y(p.open)) +
        Horizon.lerp(Horizon.sky, 16, e);
    final dim = 1 - Horizon.smooth(0, low ? .55 : .85, x);
    final up = layout(n)[n.open] <= layout(n)[p.open];
    final keep = up ? 1 - Horizon.smooth(0, .62, x) : dim;
    final ground = dark ? HorizonLight.ground : HorizonLight.paper;
    final details = 1 - Horizon.smooth(0, .45, x);
    return HorizonFrame(
      light: base.light.fading(
        details: details,
        top: mixRgb(up ? ground : b.top, a.top, keep),
        bottom: mixRgb(up ? ground : b.bottom, a.bottom, keep),
        soft: Horizon.lerp(up ? 1 : b.soft, a.soft, keep),
      ),
      apex: base.apex + (live - line) * (low ? .6 : 1),
      radius: base.radius,
      power: dim,
    );
  }

  HorizonFrame _rising(String id, double x, double e, double y) {
    final r0 = _planetR(id), u = math.min(1.0, e * 1.25);
    final radius = math.exp(
      Horizon.lerp(math.log(r0), math.log(Horizon.radius), e),
    );
    return HorizonFrame(
      light: lights[id]!.fading(details: Horizon.smooth(.55, 1.22, x)),
      radius: radius,
      centerX: Horizon.lerp(_planetX(id), width / 2, u * (2 - u)),
      apex: y + Horizon.lerp(_planetY(id) - r0, Horizon.sky, e),
      angleScale: Horizon.lerp(1.05, Horizon.radius / 195, e),
      edge: Horizon.lerp(0, .10, Horizon.smooth(.90, 1, e)),
      glow: math.pow(radius / Horizon.radius, .72).toDouble().clamp(.12, 1.0),
      skyAlpha: Horizon.smooth(.12, .95, x),
      groundAlpha: Horizon.smooth(.62, 1.05, x),
      opacity: Horizon.clamp01(x / .09),
    );
  }

  /// On the way into another page the line rises to the top as its header.
  HorizonFrame rise(
    double line,
    HorizonLight from,
    HorizonLight to,
    double u,
    double e,
  ) => HorizonFrame.at(
    HorizonLight.mix(from, to, Horizon.smooth(0, .9, u)),
    Horizon.lerp(line, Horizon.apex - 356, e),
  );
}
