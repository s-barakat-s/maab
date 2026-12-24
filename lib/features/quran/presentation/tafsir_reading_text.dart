import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';

/// A display-only view of a tafsir entry. Breaks come exclusively from the
/// provider, including blank lines, so copying visible text preserves them.
final class TafsirReadingText {
  TafsirReadingText({
    required this.rawText,
    required String ayahText,
    required AyahKey key,
  }) : lines = List.unmodifiable(_visibleLines(rawText, ayahText, key));

  final String rawText;
  final List<String> lines;

  static final _header = RegExp(r'^\{([^{}]+)\}[.۔،]?$');
  static final _number = RegExp(
    r'\s*(?:\(([0-9٠-٩۰-۹]+)\)|\[([0-9٠-٩۰-۹]+)\])\s*$',
  );
  static final _vowelsAndSukun = RegExp(r'[\u064b-\u0652\u06e1]');
  static final _spacing = RegExp(r'\s+');

  static List<String> _visibleLines(String raw, String ayah, AyahKey key) {
    final lines = raw.replaceAll('\r\n', '\n').split('\n');
    if (lines.length < 2) return lines;
    final wrapped = _header.firstMatch(lines.first.trim());
    if (wrapped == null) return lines;
    var candidate = wrapped.group(1)!;
    final marker = _number.firstMatch(candidate);
    if (marker != null) {
      if (_parseNumber(marker.group(1) ?? marker.group(2)!) != key.ayahNumber) {
        return lines;
      }
      candidate = candidate.substring(0, marker.start);
    }
    final normalizedAyah = _normalize(ayah);
    if (normalizedAyah.isEmpty || _normalize(candidate) != normalizedAyah) {
      return lines;
    }
    // Suppress the header only when commentary follows. Leave the raw entry
    // intact and remove only the blank separator immediately after the header.
    final firstComment = lines.indexWhere((line) => line.trim().isNotEmpty, 1);
    return firstComment < 0 ? lines : lines.sublist(firstComment);
  }

  static String _normalize(String text) => text
      .replaceAll('ٱ', 'ا')
      .replaceAll('\u0670', 'ا')
      .replaceAll(_vowelsAndSukun, '')
      .trim()
      .replaceAll(_spacing, ' ');

  static int? _parseNumber(String text) {
    final ascii = String.fromCharCodes(
      text.codeUnits.map((unit) {
        if (unit >= 0x0660 && unit <= 0x0669) return unit - 0x0660 + 0x30;
        if (unit >= 0x06f0 && unit <= 0x06f9) return unit - 0x06f0 + 0x30;
        return unit;
      }),
    );
    return int.tryParse(ascii);
  }
}
