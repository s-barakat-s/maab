import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/shared/widgets/rafiqi_svg_icon.dart';

/// Colours of the Quran pages: calm paper, one ink and one gold, in the light
/// and the dark theme. Presentation only.
@immutable
final class QuranReadingStyle {
  const QuranReadingStyle._({
    required this.dark,
    required this.page,
    required this.glow,
    required this.sheet,
    required this.text,
    required this.soft,
    required this.faint,
    required this.line,
    required this.fill,
    required this.accent,
    required this.gold,
    required this.primary,
    required this.onPrimary,
    required this.meaningWash,
    required this.bubble,
    required this.onBubble,
    required this.scrim,
    required this.shadow,
  });

  factory QuranReadingStyle.of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? _dark : _light;

  final bool dark;

  /// The paper the mushaf is printed on.
  final Color page;

  /// The light behind the ayah at the top of the index.
  final Color glow;
  final Color sheet;
  final Color text;
  final Color soft;
  final Color faint;
  final Color line;
  final Color fill;
  final Color accent;
  final Color gold;

  /// Main button, top to bottom.
  final List<Color> primary;
  final Color onPrimary;

  /// The patch of warmer paper behind a word that has a meaning. It never
  /// touches the letters, so the Tajweed colours stay exactly as printed.
  final Color meaningWash;
  final Color bubble;
  final Color onBubble;
  final Color scrim;
  final List<BoxShadow> shadow;

  static const _light = QuranReadingStyle._(
    dark: false,
    page: Color(0xFFFBF8EE),
    glow: Color(0xFFFFFFFF),
    sheet: Color(0xFFFFFEFA),
    text: Color(0xFF0F2F26),
    soft: Color.fromRGBO(15, 47, 38, .74),
    faint: Color.fromRGBO(15, 47, 38, .62),
    line: Color.fromRGBO(60, 52, 24, .11),
    fill: Color.fromRGBO(82, 70, 30, .07),
    accent: Color(0xFF1E7A5B),
    gold: Color(0xFF96712E),
    primary: [Color(0xFF174A3C), Color(0xFF0D3027)],
    onPrimary: Color(0xFFF7F5EC),
    meaningWash: Color(0xFFF0E6CC),
    bubble: Color(0xFF143F33),
    onBubble: Color(0xFFF6F3E6),
    scrim: Color.fromRGBO(40, 36, 18, .22),
    shadow: [
      BoxShadow(
        color: Color.fromRGBO(60, 52, 24, .28),
        blurRadius: 44,
        spreadRadius: -14,
        offset: Offset(0, 16),
      ),
    ],
  );

  static const _dark = QuranReadingStyle._(
    dark: true,
    page: Color(0xFF0A1512),
    glow: Color(0xFF143A2E),
    sheet: Color(0xFF0F211C),
    text: Color(0xFFEFF0E2),
    soft: Color.fromRGBO(239, 240, 226, .74),
    faint: Color.fromRGBO(239, 240, 226, .58),
    line: Color.fromRGBO(239, 240, 226, .1),
    fill: Color.fromRGBO(239, 240, 226, .075),
    accent: Color(0xFF6FD0A6),
    gold: Color(0xFFD3B273),
    primary: [Color(0xFFF4F3E4), Color(0xFFDCDCC4)],
    onPrimary: Color(0xFF0B2A21),
    meaningWash: Color.fromRGBO(255, 238, 200, .115),
    bubble: Color(0xFFF1EFDF),
    onBubble: Color(0xFF0E2A21),
    scrim: Color.fromRGBO(2, 7, 5, .55),
    shadow: [
      BoxShadow(
        color: Color.fromRGBO(0, 0, 0, .6),
        blurRadius: 44,
        spreadRadius: -14,
        offset: Offset(0, 16),
      ),
    ],
  );

  TextStyle sans(double size, {bool bold = false, Color? color}) => TextStyle(
    fontFamily: AppFonts.thmanyahSans,
    fontSize: size,
    height: 1.45,
    fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
    color: color ?? text,
  );

  TextStyle title(double size, {Color? color}) => TextStyle(
    fontFamily: AppFonts.thmanyahSerifDisplay,
    fontSize: size,
    height: 1.4,
    fontWeight: FontWeight.w700,
    color: color ?? text,
  );
}

/// Line icons of the Quran pages, `assets/icons/svg/quran_*.svg`.
enum QuranGlyph {
  back,
  bookmark,
  bookmarkFilled('bookmark_filled'),
  headphones,
  meanings,
  tajweed,
  search,
  display,
  jump,
  tafsir,
  translation,
  highlight,
  copy,
  share,
  play,
  pause,
  next,
  previous,
  stop,
  close,
  check,
  chevron,
  chevronDown('chevron_down'),
  download;

  const QuranGlyph([this._file]);

  final String? _file;

  String get asset => 'assets/icons/svg/quran_${_file ?? name}.svg';
}

final class QuranIcon extends StatelessWidget {
  const QuranIcon(this.glyph, {this.size = 22, this.color, super.key});

  final QuranGlyph glyph;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => RafiqiSvgIcon(
    glyph.asset,
    size: size,
    color: color ?? QuranReadingStyle.of(context).text,
  );
}

/// A quiet round button: back, bookmark, close.
final class QuranRoundButton extends StatelessWidget {
  const QuranRoundButton({
    required this.glyph,
    required this.label,
    required this.onPressed,
    this.size = 46,
    this.iconSize = 21,
    this.color,
    this.background,
    this.toggled,
    super.key,
  });

  final QuranGlyph glyph;
  final String label;
  final VoidCallback? onPressed;
  final double size;
  final double iconSize;
  final Color? color;
  final Color? background;
  final bool? toggled;

  @override
  Widget build(BuildContext context) {
    final style = QuranReadingStyle.of(context);
    return Semantics(
      button: true,
      toggled: toggled,
      label: label,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: SizedBox.square(
          dimension: size,
          child: Material(
            color: background ?? style.fill,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              child: Center(
                child: QuranIcon(
                  glyph,
                  size: iconSize,
                  color: onPressed == null
                      ? (color ?? style.text).withValues(alpha: .35)
                      : color,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One tool: a round icon with its name under it, so nothing is a riddle.
@immutable
final class QuranTool {
  const QuranTool({
    required this.glyph,
    required this.label,
    required this.onPressed,
    this.key,
    this.active = false,
    this.busy = false,
    this.hint,
  });

  final QuranGlyph glyph;
  final String label;
  final VoidCallback? onPressed;
  final Key? key;
  final bool active;
  final bool busy;

  /// Longer wording for screen readers and the tooltip.
  final String? hint;
}

final class QuranToolRow extends StatelessWidget {
  const QuranToolRow({required this.tools, super.key});

  final List<QuranTool> tools;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final tool in tools) Expanded(child: _QuranToolButton(tool)),
    ],
  );
}

final class _QuranToolButton extends StatelessWidget {
  _QuranToolButton(this.tool) : super(key: tool.key);

  final QuranTool tool;

  @override
  Widget build(BuildContext context) {
    final style = QuranReadingStyle.of(context);
    final enabled = tool.onPressed != null;
    final foreground = tool.active ? style.onPrimary : style.text;
    final extent = MediaQuery.sizeOf(context).width < 350 ? 41.0 : 48.0;
    return Semantics(
      button: true,
      enabled: enabled,
      toggled: tool.active,
      label: tool.hint ?? tool.label,
      excludeSemantics: true,
      onTap: tool.onPressed,
      child: Tooltip(
        message: tool.hint ?? tool.label,
        excludeFromSemantics: true,
        child: InkWell(
          onTap: tool.onPressed,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: extent,
                  height: extent,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: tool.active ? style.primary.first : style.fill,
                  ),
                  alignment: Alignment.center,
                  child: tool.busy
                      ? SizedBox.square(
                          dimension: 19,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: foreground,
                          ),
                        )
                      : QuranIcon(
                          tool.glyph,
                          color: enabled
                              ? foreground
                              : foreground.withValues(alpha: .38),
                        ),
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    tool.label,
                    maxLines: 1,
                    style: style.sans(
                      12.5,
                      bold: tool.active,
                      color: enabled
                          ? (tool.active ? style.text : style.soft)
                          : style.faint.withValues(alpha: .4),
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

/// The one strong button of a sheet.
final class QuranPrimaryButton extends StatelessWidget {
  const QuranPrimaryButton({
    required this.label,
    required this.onPressed,
    this.glyph,
    this.busy = false,
    this.height = 52,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final QuranGlyph? glyph;
  final bool busy;
  final double height;

  @override
  Widget build(BuildContext context) {
    final style = QuranReadingStyle.of(context);
    final radius = BorderRadius.circular(height / 2);
    return Semantics(
      button: true,
      enabled: onPressed != null,
      child: Opacity(
        opacity: onPressed == null && !busy ? .45 : 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: style.primary,
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onPressed,
              borderRadius: radius,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: height),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 6,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (busy)
                        SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: style.onPrimary,
                          ),
                        )
                      else if (glyph case final icon?)
                        QuranIcon(icon, size: 18, color: style.onPrimary),
                      if (busy || glyph != null) const SizedBox(width: 9),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: style.sans(
                            15.5,
                            bold: true,
                            color: style.onPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Title and close button at the head of a Quran sheet or panel.
final class QuranSheetHeader extends StatelessWidget {
  const QuranSheetHeader({
    required this.title,
    required this.onClose,
    this.titleKey,
    this.closeKey,
    this.closeLabel = 'إغلاق',
    this.trailing,
    super.key,
  });

  final String title;
  final VoidCallback? onClose;
  final Key? titleKey;
  final Key? closeKey;
  final String closeLabel;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final style = QuranReadingStyle.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            key: titleKey,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style.title(20),
          ),
        ),
        if (trailing case final widget?) ...[widget, const SizedBox(width: 8)],
        QuranRoundButton(
          key: closeKey,
          glyph: QuranGlyph.close,
          label: closeLabel,
          size: 42,
          iconSize: 19,
          onPressed: onClose,
        ),
      ],
    );
  }
}

/// The app theme, tuned to the paper and ink of the Quran pages, so every sheet
/// opened from them speaks the same language.
ThemeData quranSheetTheme(BuildContext context) {
  final style = QuranReadingStyle.of(context);
  final theme = Theme.of(context);
  final action = style.primary.first;
  // Solid, so widgets that set their own opacity on it stay quiet.
  final line = Color.alphaBlend(style.line, style.sheet);
  final tint = Color.alphaBlend(
    style.accent.withValues(alpha: style.dark ? .13 : .1),
    style.sheet,
  );
  final label = style.sans(15, bold: true);
  final field = OutlineInputBorder(
    borderRadius: BorderRadius.circular(18),
    borderSide: BorderSide(color: style.line),
  );
  return theme.copyWith(
    scaffoldBackgroundColor: style.page,
    canvasColor: style.sheet,
    dividerColor: style.line,
    colorScheme: theme.colorScheme.copyWith(
      primary: action,
      onPrimary: style.onPrimary,
      surface: style.sheet,
      onSurface: style.text,
      onSurfaceVariant: style.soft,
      primaryContainer: tint,
      onPrimaryContainer: style.accent,
      secondaryContainer: tint,
      onSecondaryContainer: style.accent,
      surfaceContainerLowest: style.sheet,
      surfaceContainerLow: style.sheet,
      surfaceContainer: style.sheet,
      surfaceContainerHigh: tint,
      surfaceContainerHighest: tint,
      outline: line,
      outlineVariant: line,
    ),
    textTheme: theme.textTheme
        .apply(
          fontFamily: AppFonts.thmanyahSans,
          bodyColor: style.text,
          displayColor: style.text,
        )
        .copyWith(
          headlineSmall: style.title(20),
          titleLarge: style.title(20),
          titleMedium: style.sans(16, bold: true),
        ),
    listTileTheme: theme.listTileTheme.copyWith(
      iconColor: style.text,
      selectedColor: style.accent,
      titleTextStyle: style.sans(15.5),
      subtitleTextStyle: style.sans(12.5, color: style.soft),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: action,
        foregroundColor: style.onPrimary,
        minimumSize: const Size(64, 50),
        shape: const StadiumBorder(),
        textStyle: label,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: style.text,
        minimumSize: const Size(64, 50),
        side: BorderSide(color: style.line, width: 1.2),
        shape: const StadiumBorder(),
        textStyle: label,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: style.soft,
        textStyle: style.sans(14, bold: true),
      ),
    ),
    inputDecorationTheme: theme.inputDecorationTheme.copyWith(
      filled: true,
      fillColor: style.fill,
      labelStyle: style.sans(14, color: style.soft),
      hintStyle: style.sans(14, color: style.faint),
      helperStyle: style.sans(12, color: style.faint),
      border: field,
      enabledBorder: field,
      focusedBorder: field.copyWith(
        borderSide: BorderSide(color: style.accent, width: 1.4),
      ),
    ),
    sliderTheme: theme.sliderTheme.copyWith(
      trackHeight: 3,
      activeTrackColor: style.accent,
      inactiveTrackColor: style.line,
      thumbColor: action,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? style.accent
            : style.text.withValues(alpha: .18),
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    extensions: [
      ...theme.extensions.values.where((value) => value is! AppColors),
      context.appColors.copyWith(
        background: style.page,
        surface: style.sheet,
        surfaceElevated: style.sheet,
        surfaceSoft: Color.alphaBlend(style.fill, style.sheet),
        primary: style.dark ? style.text : action,
        onPrimary: style.onPrimary,
        textPrimary: style.text,
        textSecondary: style.soft,
        primaryContainer: tint,
        onPrimaryContainer: style.accent,
        outline: line,
        border: line,
      ),
    ],
  );
}

/// Bottom sheet with the rounded paper of the Quran pages.
Future<T?> showQuranSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: QuranReadingStyle.of(context).scrim,
    elevation: 0,
    // The paper is painted here, not by the route, so it follows the theme when
    // it is switched from inside the sheet.
    builder: (context) => Theme(
      data: quranSheetTheme(context),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Material(
          color: QuranReadingStyle.of(context).sheet,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const QuranSheetGrip(),
                Flexible(child: Builder(builder: builder)),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

final class QuranSheetGrip extends StatelessWidget {
  const QuranSheetGrip({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 36,
    height: 4,
    margin: const EdgeInsets.only(top: 10, bottom: 6),
    decoration: BoxDecoration(
      color: QuranReadingStyle.of(context).text.withValues(alpha: .18),
      borderRadius: BorderRadius.circular(2),
    ),
  );
}
