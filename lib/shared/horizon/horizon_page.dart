import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tasbeh/features/adhkar_horizon/presentation/widgets/horizon_icons.dart';
import 'package:tasbeh/shared/horizon/horizon_palette.dart';

/// The frame of a page on the horizon: its content scrolls as one piece under
/// a header that stays, and everything arrives with one quiet entrance.
class HorizonPage extends StatefulWidget {
  const HorizonPage({
    required this.title,
    required this.builder,
    this.ink,
    this.action,
    super.key,
  });

  final String title;

  /// Colour of the title and the buttons, over the sky.
  final Color? ink;

  /// The round button at the far end of the header.
  final Widget? action;

  /// Builds the content from the very top of the screen. The animation runs
  /// once, 0 to 1, when the page opens.
  final Widget Function(BuildContext context, Animation<double> entrance)
  builder;

  static const headerHeight = 46.0;

  /// Top of the header.
  static double headerTop(BuildContext context) =>
      MediaQuery.paddingOf(context).top + 8;

  /// Content never gets wider than this, on a tablet or in landscape.
  static const maxWidth = 520.0;

  @override
  State<HorizonPage> createState() => _HorizonPageState();
}

class _HorizonPageState extends State<HorizonPage>
    with SingleTickerProviderStateMixin {
  late final _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  final _scroll = ScrollController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _entrance.value = 1;
    } else if (_entrance.isDismissed) {
      _entrance.forward();
    }
  }

  @override
  void dispose() {
    _entrance.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = HorizonPalette.of(context);
    final top = HorizonPage.headerTop(context);
    final overlay = p.dark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: Material(
        color: p.ground,
        child: Stack(
          children: [
            Positioned.fill(
              child: SingleChildScrollView(
                controller: _scroll,
                child: widget.builder(context, _entrance),
              ),
            ),
            // Only there once something scrolls under the header.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: top + HorizonPage.headerHeight + 26,
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _scroll,
                  builder: (context, child) => Opacity(
                    opacity: _scroll.hasClients
                        ? (_scroll.offset / 90).clamp(0, 1)
                        : 0,
                    child: child,
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [.72, 1],
                        colors: [p.ground, p.ground.withValues(alpha: 0)],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: top,
              left: 20,
              right: 20,
              child: HorizonHeader(
                title: widget.title,
                ink: widget.ink,
                action: widget.action,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HorizonHeader extends StatelessWidget {
  const HorizonHeader({required this.title, this.ink, this.action, super.key});

  final String title;
  final Color? ink;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final p = HorizonPalette.of(context);
    return Row(
      children: [
        HorizonRoundButton(
          glyph: HorizonGlyph.back,
          label: 'رجوع',
          color: ink,
          onTap: () => Navigator.maybePop(context),
        ),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textScaler: MediaQuery.textScalerOf(
                context,
              ).clamp(maxScaleFactor: 1.3),
              style: p.serif(21, color: ink),
            ),
          ),
        ),
        action ?? const SizedBox(width: HorizonPage.headerHeight),
      ],
    );
  }
}

class HorizonRoundButton extends StatelessWidget {
  const HorizonRoundButton({
    required this.glyph,
    required this.label,
    required this.onTap,
    this.color,
    super.key,
  });

  final HorizonGlyph glyph;
  final String label;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = HorizonPalette.of(context);
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: p.button,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox.square(
            dimension: HorizonPage.headerHeight,
            child: Center(
              child: HorizonIcon(glyph, size: 20, color: color ?? p.text),
            ),
          ),
        ),
      ),
    );
  }
}

/// The one filled button of a page.
class HorizonButton extends StatelessWidget {
  const HorizonButton({
    required this.label,
    required this.onTap,
    this.glyph,
    this.height = 54,
    super.key,
  });

  final String label;
  final VoidCallback? onTap;
  final HorizonGlyph? glyph;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = HorizonPalette.of(context);
    final radius = BorderRadius.circular(height / 2);
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: onTap == null ? .5 : 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: p.primaryShadow,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: p.primary,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: height),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 10,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (glyph != null) ...[
                      HorizonIcon(glyph!, size: 19, color: p.onPrimary),
                      const SizedBox(width: 10),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: p.sans(16, bold: true, color: p.onPrimary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fades its child in, with a short rise, during a part of the entrance.
class HorizonReveal extends StatelessWidget {
  const HorizonReveal({
    required this.animation,
    required this.from,
    required this.child,
    this.length = .42,
    this.rise = 14,
    super.key,
  });

  final Animation<double> animation;

  /// Part of the entrance, 0 to 1.
  final double from, length;
  final double rise;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = animation.drive(
      CurveTween(
        curve: Interval(
          from,
          (from + length).clamp(0, 1),
          curve: Curves.easeOutCubic,
        ),
      ),
    );
    return FadeTransition(
      opacity: t,
      child: AnimatedBuilder(
        animation: t,
        child: child,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, rise * (1 - t.value)),
          child: child,
        ),
      ),
    );
  }
}

/// A sheet in the same colours, with its title.
Future<T?> showHorizonSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  final p = HorizonPalette.of(context);
  return showModalBottomSheet<T>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: false,
    backgroundColor: p.sheet,
    barrierColor: p.dark
        ? const Color.fromRGBO(2, 8, 6, .62)
        : const Color.fromRGBO(18, 52, 42, .38),
    constraints: const BoxConstraints(maxWidth: HorizonPage.maxWidth),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
    ),
    clipBehavior: Clip.antiAlias,
    builder: (context) => SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        12,
        24,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 18),
              decoration: BoxDecoration(
                color: p.line,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          builder(context),
        ],
      ),
    ),
  );
}
