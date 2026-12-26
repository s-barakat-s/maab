import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:tasbeh/features/home/presentation/widgets/dome/home_dome.dart';
import 'package:tasbeh/features/home/presentation/widgets/dome/home_style.dart';

/// The page itself: a dome that stays behind, and a sheet that slides over it.
///
/// The opening plays once each time the app is started, when [revealed]
/// becomes true (at once when it is null). Coming back to Home is immediate.
class HomePage extends StatefulWidget {
  const HomePage({
    required this.prayerName,
    required this.topBar,
    required this.times,
    required this.cards,
    this.remainingLabel,
    this.revealed,
    this.bottomInset = 40,
    super.key,
  });

  final String prayerName;
  final String? remainingLabel;
  final Widget topBar;
  final Widget times;
  final List<Widget> cards;
  final ValueListenable<bool>? revealed;

  /// Room for what the shell draws over the end of the page.
  final double bottomInset;

  @visibleForTesting
  static void replayOpening() => _HomePageState._opened = false;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with SingleTickerProviderStateMixin {
  static bool _opened = false;

  final _scroll = ScrollController();
  final _words = ValueNotifier<double>(1);
  late final _wordsOpacity = Animation<double>.fromValueListenable(_words);
  late final AnimationController _opening;

  @override
  void initState() {
    super.initState();
    _opening = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
      value: _opened ? 1 : 0,
    );
    _scroll.addListener(
      () => _words.value = (1 - _scroll.offset / 120).clamp(0.0, 1.0),
    );
    if (!_opened) widget.revealed?.addListener(_open);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final style = HomeStyle.of(context);
    precacheImage(AssetImage(style.dome), context);
    if (!_opened) {
      precacheImage(AssetImage(style.domeUnlit), context);
      _open();
    }
  }

  @override
  void dispose() {
    widget.revealed?.removeListener(_open);
    _opening.dispose();
    _scroll.dispose();
    _words.dispose();
    super.dispose();
  }

  void _open() {
    if (_opened || !(widget.revealed?.value ?? true)) return;
    _opened = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _opening.value = 1;
    } else {
      _opening.forward();
    }
  }

  Animation<double> _part(double from, double to) => CurveTween(
    curve: Interval(from, to, curve: Curves.easeOutCubic),
  ).animate(_opening);

  double get _offset => _scroll.hasClients ? _scroll.offset : 0;

  @override
  Widget build(BuildContext context) {
    final style = HomeStyle.of(context);
    final metrics = HomeDomeMetrics.of(context);
    final covered = metrics.sheetTop - metrics.topInset;
    return ColoredBox(
      color: style.ground,
      child: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: AnimatedBuilder(
              animation: _scroll,
              builder: (context, child) {
                final offset = _offset;
                // Pulled down, the dome grows with the finger. Pushed up, it
                // sinks slowly behind the sheet.
                return Transform.scale(
                  alignment: Alignment.topCenter,
                  scale: offset < 0 ? 1 - offset / metrics.sheetTop : 1,
                  child: Transform.translate(
                    offset: Offset(0, -offset.clamp(0, covered) * .42),
                    child: child,
                  ),
                );
              },
              child: RepaintBoundary(
                child: HomeDome(
                  metrics: metrics,
                  entrance: _opening,
                  wordsOpacity: _wordsOpacity,
                  prayerName: widget.prayerName,
                  remainingLabel: widget.remainingLabel,
                ),
              ),
            ),
          ),
          ScrollConfiguration(
            behavior: ScrollConfiguration.of(
              context,
            ).copyWith(overscroll: false, scrollbars: false),
            child: SingleChildScrollView(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: metrics.sheetTop,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        20,
                        metrics.topInset + 11,
                        24,
                        0,
                      ),
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: FadeTransition(
                          opacity: _part(.2, .6),
                          child: widget.topBar,
                        ),
                      ),
                    ),
                  ),
                  HomeRise(
                    offset: HomeDome.riseOf(_opening, metrics),
                    child: _sheet(style),
                  ),
                ],
              ),
            ),
          ),
          // Keeps the clock readable once the sheet reaches it.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: metrics.topInset + 16,
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _scroll,
                builder: (context, _) {
                  final shown = ((_offset - covered + 40) / 40).clamp(0.0, 1.0);
                  return DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          style.ground.withValues(alpha: shown),
                          style.ground.withValues(alpha: shown),
                          style.ground.withValues(alpha: 0),
                        ],
                        stops: [
                          0,
                          metrics.topInset / (metrics.topInset + 16),
                          1,
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: widget.bottomInset + 24,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [style.ground.withValues(alpha: 0), style.ground],
                    stops: const [0, .75],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sheet(HomeStyle style) => Stack(
    clipBehavior: Clip.none,
    children: [
      _sheetBody(style),
      // The sheet has no end: pulled past the last card, it just goes on.
      Positioned(
        left: 0,
        right: 0,
        bottom: -_beyond,
        height: _beyond + 1,
        child: ColoredBox(color: style.ground),
      ),
    ],
  );

  static const _beyond = 600.0;

  Widget _sheetBody(HomeStyle style) => DecoratedBox(
    decoration: BoxDecoration(
      color: style.ground,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(34)),
      boxShadow: style.sheetShadow,
      border: style.dark ? Border(top: BorderSide(color: style.line)) : null,
    ),
    child: Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, widget.bottomInset + 20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FadeTransition(opacity: _part(.22, .6), child: widget.times),
              for (final (index, card) in widget.cards.indexed)
                Padding(
                  padding: EdgeInsets.only(top: index == 0 ? 16 : 12),
                  child: _arriving(index, card),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _arriving(int index, Widget card) {
    final start = (.32 + index * .07).clamp(0.0, .6);
    final arrival = _part(start, start + .4);
    return FadeTransition(
      opacity: arrival,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, .16),
          end: Offset.zero,
        ).animate(arrival),
        child: card,
      ),
    );
  }
}
