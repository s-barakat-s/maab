import 'package:flutter/material.dart';

/// Reusable realistic-material surface for the radio cabinet.
///
/// Layers, bottom to top: base color/gradient (procedural fallback),
/// an optional seamlessly-tiled texture asset, then directional lighting
/// (light from the upper-left, darker lower edges). The texture is decoded
/// once through the image cache and the whole surface sits behind a
/// [RepaintBoundary], so rotary/timer repaints never repaint the material.
///
/// Later materials (wood, brown leather, metal) reuse this by passing a
/// different [textureAsset], [baseGradient] and [textureScale].
class RadioMaterialSurface extends StatelessWidget {
  const RadioMaterialSurface({
    required this.borderRadius,
    required this.child,
    this.baseGradient,
    this.baseColor,
    this.textureAsset,
    this.textureScale = 2,
    this.textureOpacity = .92,
    this.highlightAlpha = .07,
    this.shadeAlpha = .18,
    this.border,
    this.boxShadow,
    this.padding,
    super.key,
  });

  final BorderRadius borderRadius;
  final Widget child;

  /// Procedural base shown under the texture and if the asset fails to load.
  final Gradient? baseGradient;
  final Color? baseColor;

  /// Optional seamless texture asset, tiled at natural density (never
  /// stretched across the surface).
  final String? textureAsset;

  /// Decode scale: higher = smaller, denser tiles. The 320px leather tile
  /// at scale 2 repeats every 160 logical px on every screen size.
  final double textureScale;
  final double textureOpacity;

  /// Directional lighting strength: soft upper-left highlight, lower shade.
  final double highlightAlpha;
  final double shadeAlpha;

  final BoxBorder? border;
  final List<BoxShadow>? boxShadow;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Container(
        decoration: BoxDecoration(
          color: baseColor,
          gradient: baseGradient,
          borderRadius: borderRadius,
          border: border,
          boxShadow: boxShadow,
        ),
        child: ClipRRect(
          borderRadius: borderRadius,
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              if (textureAsset != null)
                Positioned.fill(
                  child: Image.asset(
                    textureAsset!,
                    scale: textureScale,
                    repeat: ImageRepeat.repeat,
                    alignment: Alignment.topLeft,
                    filterQuality: FilterQuality.medium,
                    opacity: AlwaysStoppedAnimation(textureOpacity),
                    // Procedural fallback: base gradient stays visible.
                    errorBuilder: (_, _, _) => const SizedBox.expand(),
                  ),
                ),
              // Directional light: upper-left highlight fading to a darker
              // lower edge, above the texture so the grain catches light.
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Colors.white.withValues(alpha: highlightAlpha),
                        Colors.transparent,
                        Colors.black.withValues(alpha: shadeAlpha),
                      ],
                      stops: const [0, .38, 1],
                    ),
                  ),
                ),
              ),
              // Inner edge shading for a recessed, physical panel feel.
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: borderRadius,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: .35),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                        blurStyle: BlurStyle.inner,
                      ),
                    ],
                  ),
                ),
              ),
              Padding(padding: padding ?? EdgeInsets.zero, child: child),
            ],
          ),
        ),
      ),
    );
  }
}

/// Asset paths for radio material textures.
abstract final class RadioMaterialAssets {
  static const greenLeather =
      'assets/images/radio/materials/green_leather.webp';
  static const walnutGrain = 'assets/images/radio/materials/walnut_grain.webp';
  static const leatherHandle =
      'assets/images/radio/materials/radio_leather_handle.webp';
  static const grilleSlot =
      'assets/images/radio/materials/radio_grille_slot.webp';

  static const _v4 = 'assets/images/radio/materials/v4';
  static const v4UpperFascia = '$_v4/radio_upper_fascia.webp';
  static const v4LcdBezel = '$_v4/radio_lcd_bezel.webp';
  static const v4PortraitWoodShell =
      '$_v4/radio_portrait_wood_shell_clean.webp';
  static const v4LandscapeFascia = '$_v4/radio_landscape_fascia.webp';
  static const v4BrandPlaque = '$_v4/radio_brand_plaque.webp';
  static const v4TimerButton = '$_v4/radio_timer_button.webp';
  static const v4TransportIvory = '$_v4/radio_transport_ivory.webp';
  static const v4TransportGreen = '$_v4/radio_transport_green.webp';
  static const v4IvoryKey = '$_v4/radio_ivory_key.webp';
  static const v4SelectedKey = '$_v4/radio_selected_key.webp';

  static const _v5 = 'assets/images/radio/materials/v5';
  static const v5PortraitBase = '$_v5/radio_portrait_base.png';
  static const v5PortraitBaseV2 = '$_v5/radio_portrait_base_v2.png';
  static const v5PortraitBaseV3 = '$_v5/radio_portrait_base_v3.png';
  static const v5LandscapeBase = '$_v5/radio_landscape_base.png';
}
