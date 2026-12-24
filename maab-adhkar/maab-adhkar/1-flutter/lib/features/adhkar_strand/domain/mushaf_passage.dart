/// Ayat in two forms: the printed Madinah mushaf, and Uthmani text for the
/// free KFGQPC Hafs font when the printed one is not installed.
class MushafPassage {
  const MushafPassage({
    required this.font,
    required this.rows,
    required this.ayat,
    required this.firstAyah,
    required this.ayahPerLine,
  });

  /// Family of the printed page, loaded by MushafFonts.
  final String font;

  /// Balanced lines. One private-use character is one whole word. [mark] stands
  /// before the glyph that closes an ayah, so that it can be tinted.
  final List<String> rows;

  /// Uthmani text of each ayah, encoded for the KFGQPC Hafs font.
  final List<String> ayat;
  final int firstAyah;

  /// Short suras put every ayah on its own line.
  final bool ayahPerLine;

  static const String mark = '\u06DD';
}
