import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/features/adhkar_horizon/presentation/painters/horizon_painter.dart';
import 'package:tasbeh/features/adhkar_horizon/presentation/widgets/horizon_icons.dart';
import 'package:tasbeh/features/adhkar_horizon/presentation/widgets/horizon_parts.dart'
    show Planet;
import 'package:tasbeh/features/quran/application/translation/quran_translation_controller.dart';
import 'package:tasbeh/features/quran/domain/translations/quran_translation_catalog.dart';
import 'package:tasbeh/features/quran/presentation/quran_ayah_share_image.dart';
import 'package:tasbeh/features/quran/presentation/quran_translation_download_sheet.dart';
import 'package:tasbeh/shared/horizon/horizon_page.dart';
import 'package:tasbeh/shared/horizon/horizon_palette.dart';
import 'package:tasbeh/shared/horizon/horizon_sky.dart';

/// Reads the chosen range from installed repositories. This path never
/// invokes a translation controller's install or download methods.
Future<List<QuranAyahShareTranslation>> loadInstalledShareTranslations(
  QuranAyahShareSelection selection,
  QuranTranslationController english,
) async {
  final preferences = await SharedPreferences.getInstance();
  final selected = preferences.getString(quranTranslationSelectionKey);
  final catalog = [english.spec, ...additionalQuranTranslations];
  final choices = <QuranAyahShareTranslation>[];
  for (final spec in [
    ...catalog.where((spec) => spec.key == selected),
    ...catalog.where((spec) => spec.key != selected),
  ]) {
    try {
      final installed = await english.store.openInstalled(spec);
      if (installed == null) continue;
      try {
        final verses = <String>[];
        for (final ayah in selection.ayahs) {
          final entry = await installed.repository.getEntry(ayah.key);
          if (entry == null ||
              entry.key != ayah.key ||
              entry.translation.isEmpty) {
            break;
          }
          verses.add(entry.translation);
        }
        if (verses.length == selection.ayahs.length) {
          choices.add(QuranAyahShareTranslation(spec, verses));
        }
      } finally {
        await installed.repository.close();
      }
    } on Exception {
      // A corrupt or outdated translation is not offered for sharing.
    }
  }
  return choices;
}

class QuranAyahShareSheet extends StatefulWidget {
  const QuranAyahShareSheet({
    required this.selection,
    required this.loadTranslations,
    super.key,
  });

  final QuranAyahShareSelection selection;
  final Future<List<QuranAyahShareTranslation>> Function() loadTranslations;

  @override
  State<QuranAyahShareSheet> createState() => _QuranAyahShareSheetState();
}

class _QuranAyahShareSheetState extends State<QuranAyahShareSheet> {
  static const _lights = {
    HorizonTone.emerald: ('prayer', 'أخضر'),
    HorizonTone.dawn: ('morning', 'الشروق'),
    HorizonTone.dusk: ('evening', 'الغروب'),
    HorizonTone.night: ('sleep', 'الليل'),
  };

  late final Future<void> _fonts = _load();
  List<QuranAyahShareTranslation> _choices = const [];
  var _tone = HorizonTone.emerald;
  var _showBrand = true;
  var _sharing = false;

  /// Null shows the ayahs alone.
  QuranAyahShareTranslation? _translation;

  Future<void> _load() async {
    await loadQuranShareFonts();
    await HorizonShader.load();
    if (!mounted) return;
    // Text that does not fit alone needs no translation to choose from.
    if (_measure(_look(context)) != null) unawaited(_loadChoices());
  }

  Future<void> _loadChoices() async {
    try {
      final choices = await widget.loadTranslations();
      if (mounted) setState(() => _choices = choices);
    } on Exception {
      // Sharing the ayahs alone still works.
    }
  }

  QuranShareLook _look(BuildContext context) => QuranShareLook(
    tone: _tone,
    dark: Theme.of(context).brightness == Brightness.dark,
  );

  /// Measured again only when the picture itself changes. The preview owns the
  /// layouts it is given and lets go of each one when it is off the page.
  QuranAyahShareLayout? _layout;
  Object? _measured;

  QuranAyahShareLayout? _measure(QuranShareLook look) {
    final key = (look, _translation, _showBrand);
    if (_measured != key) {
      _measured = key;
      _layout = layoutQuranAyahShareImage(
        selection: widget.selection,
        look: look,
        translation: _translation,
        showBrand: _showBrand,
      );
    }
    return _layout;
  }

  Future<void> _share(QuranShareLook look) async {
    setState(() => _sharing = true);
    try {
      final bytes = await renderQuranAyahShareImage(
        selection: widget.selection,
        look: look,
        translation: _translation,
        showBrand: _showBrand,
      );
      await const MethodChannel(
        'maab/share',
      ).invokeMethod<void>('shareAyahImage', {'png': bytes});
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذرت مشاركة الصورة. حاول مرة أخرى.')),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = HorizonPalette.of(context);
    final look = _look(context);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: FutureBuilder<void>(
        future: _fonts,
        builder: (context, snapshot) {
          final loaded = snapshot.connectionState == ConnectionState.done;
          final layout = loaded && !snapshot.hasError ? _measure(look) : null;
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              children: [
                Semantics(
                  header: true,
                  child: Text('مشاركة آية', style: palette.serif(21)),
                ),
                const SizedBox(height: 14),
                if (!loaded)
                  SizedBox(height: MediaQuery.sizeOf(context).height * .5)
                else if (layout == null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 44),
                    child: Text(
                      snapshot.hasError
                          ? 'تعذر إنشاء الصورة.'
                          : 'حدد عددًا أقل من الآيات لإنشاء صورة واضحة.',
                      textAlign: TextAlign.center,
                      style: palette.sans(16, color: palette.soft),
                    ),
                  )
                else ...[
                  _Preview(
                    layout: layout,
                    look: look,
                    // Room for the row of translations under it.
                    room: _translation == null || _choices.length < 2 ? 0 : 54,
                    label: 'معاينة صورة الآيات · ${widget.selection.reference}',
                  ),
                  const SizedBox(height: 18),
                  _lightsRow(palette),
                ],
                const SizedBox(height: 14),
                _options(palette),
                const SizedBox(height: 18),
                ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: HorizonPage.maxWidth,
                  ),
                  child: HorizonButton(
                    label: 'مشاركة',
                    glyph: HorizonGlyph.share,
                    height: 58,
                    onTap: _sharing || layout == null
                        ? null
                        : () => unawaited(_share(look)),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _lightsRow(HorizonPalette palette) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (final MapEntry(key: tone, value: (planet, name)) in _lights.entries)
        Semantics(
          button: true,
          selected: tone == _tone,
          label: name,
          child: InkResponse(
            onTap: () => setState(() => _tone = tone),
            radius: 30,
            splashFactory: NoSplash.splashFactory,
            highlightColor: Colors.transparent,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    width: 2,
                    color: palette.text.withValues(
                      alpha: tone == _tone ? 1 : 0,
                    ),
                  ),
                ),
                child: OverflowBox(
                  maxWidth: 60,
                  maxHeight: 60,
                  child: Planet(planet, dark: palette.dark, size: 60),
                ),
              ),
            ),
          ),
        ),
    ],
  );

  Widget _options(HorizonPalette palette) => Column(
    children: [
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 10,
        runSpacing: 8,
        children: [
          if (_choices.isNotEmpty)
            _Choice(
              label: 'إظهار الترجمة',
              on: _translation != null,
              onTap: () => setState(
                () =>
                    _translation = _translation == null ? _choices.first : null,
              ),
            ),
          _Choice(
            label: 'إظهار اسم مآب',
            on: _showBrand,
            onTap: () => setState(() => _showBrand = !_showBrand),
          ),
        ],
      ),
      // In step with the picture, so the page itself stays still.
      AnimatedSize(
        duration: _PreviewState._duration,
        curve: Curves.easeInOutCubic,
        alignment: Alignment.topCenter,
        child: _translation == null || _choices.length < 2
            ? const SizedBox(width: double.infinity)
            : SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  children: [
                    for (final choice in _choices)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: _Choice(
                          label: choice.spec.displayLabel,
                          on: identical(choice, _translation),
                          quiet: true,
                          onTap: () => setState(() => _translation = choice),
                        ),
                      ),
                  ],
                ),
              ),
      ),
    ],
  );
}

/// The picture itself. When something in it is changed, the sky turns from one
/// light into the other and the words that stay move to their new places; the
/// ayahs are never seen twice.
class _Preview extends StatefulWidget {
  const _Preview({
    required this.layout,
    required this.look,
    required this.room,
    required this.label,
  });

  /// Belongs to the preview from here on.
  final QuranAyahShareLayout layout;
  final QuranShareLook look;
  final double room;
  final String label;

  @override
  State<_Preview> createState() => _PreviewState();
}

typedef _Scene = ({QuranAyahShareLayout layout, QuranShareLook look});

class _PreviewState extends State<_Preview>
    with SingleTickerProviderStateMixin {
  static const _duration = Duration(milliseconds: 420);

  late final _turn = AnimationController(vsync: this, duration: _duration)
    ..addStatusListener(_settle);
  late final _eased = CurvedAnimation(
    parent: _turn,
    curve: Curves.easeInOutCubic,
  );
  late _Scene _to = (layout: widget.layout, look: widget.look);
  _Scene? _from, _next;

  /// One for each of the two skies that can be on at once.
  ui.FragmentShader? _shader, _shaderBelow;

  @override
  void didUpdateWidget(_Preview old) {
    super.didUpdateWidget(old);
    if (identical(widget.layout, (_next ?? _to).layout)) return;
    final scene = (layout: widget.layout, look: widget.look);
    if (_turn.isAnimating) {
      // The change on its way ends first, sooner than it would have.
      _next?.layout.dispose();
      _next = scene;
      unawaited(
        _turn.animateTo(1, duration: const Duration(milliseconds: 120)),
      );
    } else {
      _show(scene);
    }
  }

  void _show(_Scene scene) {
    _from = _to;
    _to = scene;
    unawaited(_turn.forward(from: 0));
  }

  void _settle(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    final done = _from;
    final next = _next;
    setState(() {
      _from = null;
      _next = null;
      if (next != null) _show(next);
    });
    done?.layout.dispose();
  }

  @override
  void dispose() {
    _eased.dispose();
    _turn.dispose();
    _shader?.dispose();
    _shaderBelow?.dispose();
    for (final scene in [_from, _to, _next]) {
      scene?.layout.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final height = (screen.height * .54 - widget.room).clamp(220.0, 560.0);
    final palette = widget.look.palette;
    if (widget.look.dark) {
      _shader ??= HorizonShader.create();
      _shaderBelow ??= HorizonShader.create();
    }
    return Semantics(
      image: true,
      label: widget.label,
      child: AnimatedContainer(
        duration: _duration,
        curve: Curves.easeInOutCubic,
        height: height,
        alignment: Alignment.center,
        child: AnimatedBuilder(
          animation: _eased,
          builder: (context, _) {
            final from = _from;
            final t = from == null ? 1.0 : _eased.value;
            final size = from == null
                ? _to.layout.size
                : Size.lerp(from.layout.size, _to.layout.size, t)!;
            return AspectRatio(
              aspectRatio: size.aspectRatio,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(30),
                  color: palette.ground,
                  boxShadow: palette.cardShadow,
                ),
                foregroundDecoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: palette.line),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(30),
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _PicturePainter(
                        from: from,
                        to: _to,
                        t: t,
                        size: size,
                        shader: _shader,
                        shaderBelow: _shaderBelow,
                        pixels: MediaQuery.devicePixelRatioOf(context),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _PicturePainter extends CustomPainter {
  const _PicturePainter({
    required this.from,
    required this.to,
    required this.t,
    required this.size,
    required this.shader,
    required this.shaderBelow,
    required this.pixels,
  });

  /// Null when nothing is changing.
  final _Scene? from;
  final _Scene to;
  final double t;

  /// Of the picture as it is sent, whatever its size on the page.
  final Size size;
  final ui.FragmentShader? shader, shaderBelow;
  final double pixels;

  @override
  void paint(Canvas canvas, Size box) {
    final scale = box.width / size.width;
    canvas.scale(scale);
    final from = this.from;
    if (from == null) {
      paintQuranAyahShareImage(
        canvas,
        to.layout,
        to.look,
        pixels: pixels * scale,
        shader: shader,
      );
      return;
    }

    final recolored = from.look != to.look;
    final horizon = _between(from.layout.horizon, to.layout.horizon);
    void sky(_Scene scene, ui.FragmentShader? shader) => paintQuranShareSky(
      canvas,
      size,
      horizon,
      scene.look,
      pixels: pixels * scale,
      shader: shader,
    );
    if (recolored) sky(from, shaderBelow);
    _fade(canvas, recolored ? t : 1, () => sky(to, shader));

    // What is in both pictures moves; the rest leaves before the new arrives,
    // and keeps its distance from the ayahs, or from the line above it.
    final stays = <TextPainter, (TextPainter, double)>{
      for (final (painter, _) in to.layout.blocks)
        for (final (old, top) in from.layout.blocks)
          if (_same(old, painter)) painter: (old, top),
    };
    final ayahs = stays[to.layout.quran]?.$2;
    final ayahsTop = to.layout.blocks.first.$2;
    void part(_Scene scene, double alpha, Iterable<TextPainter> without) {
      if (alpha <= 0) return;
      for (final (painter, top) in scene.layout.blocks) {
        if (without.contains(painter)) continue;
        final shift = top > scene.layout.horizon
            ? horizon - scene.layout.horizon
            : ayahs == null
            ? 0.0
            : _between(ayahs, ayahsTop) - scene.layout.blocks.first.$2;
        _fade(canvas, alpha, () => _write(canvas, painter, top + shift));
      }
    }

    part(from, 1 - t * 2.2, [for (final (old, _) in stays.values) old]);
    part(to, t * 2.2 - 1.2, stays.keys);
    for (final (painter, end) in to.layout.blocks) {
      if (stays[painter] case (final old, final start)) {
        final top = _between(start, end);
        if (!recolored) {
          _write(canvas, painter, top);
          continue;
        }
        // Adding the two parts up keeps the words solid all the way.
        canvas.saveLayer(null, Paint());
        _fade(canvas, 1 - t, () => _write(canvas, old, top));
        _fade(
          canvas,
          t,
          () => _write(canvas, painter, top),
          blend: BlendMode.plus,
        );
        canvas.restore();
      }
    }
  }

  double _between(double a, double b) => a + (b - a) * t;

  static bool _same(TextPainter a, TextPainter b) =>
      a.height == b.height &&
      a.text!.style!.fontSize == b.text!.style!.fontSize &&
      a.text!.toPlainText() == b.text!.toPlainText();

  static void _write(Canvas canvas, TextPainter painter, double top) =>
      painter.paint(canvas, Offset(quranShareSideInset, top));

  static void _fade(
    Canvas canvas,
    double alpha,
    VoidCallback paint, {
    BlendMode blend = BlendMode.srcOver,
  }) {
    if (alpha >= 1 && blend == BlendMode.srcOver) return paint();
    canvas.saveLayer(
      null,
      Paint()
        ..color = Color.fromRGBO(0, 0, 0, alpha.clamp(0, 1))
        ..blendMode = blend,
    );
    paint();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PicturePainter old) =>
      old.t != t ||
      old.from != from ||
      old.to != to ||
      old.size != size ||
      old.pixels != pixels;
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.on,
    required this.onTap,
    this.quiet = false,
  });

  final String label;
  final bool on, quiet;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = HorizonPalette.of(context);
    return Semantics(
      button: true,
      toggled: quiet ? null : on,
      selected: quiet ? on : null,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              color: on ? palette.accent.withValues(alpha: .16) : palette.fill,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  child: on
                      ? Padding(
                          padding: const EdgeInsetsDirectional.only(end: 7),
                          child: HorizonIcon(
                            HorizonGlyph.check,
                            color: palette.accent,
                            size: 16,
                            stroke: 2.2,
                          ),
                        )
                      : const SizedBox(height: 16),
                ),
                Flexible(
                  child: Text(
                    label,
                    style: palette.sans(
                      14.5,
                      color: on ? palette.text : palette.soft,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
