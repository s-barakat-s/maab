/// Search and small wording helpers for Arabic.
abstract final class ArabicText {
  static final _marks = RegExp(
    '[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0640]',
  );

  /// The same text for a search with or without diacritics, hamza, ة or ى.
  static String plain(String s) => s
      .replaceAll(_marks, '')
      .replaceAll(RegExp('[أإآٱ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ی', 'ي')
      .replaceAll('ة', 'ه')
      .replaceAll('ؤ', 'و')
      .replaceAll('ئ', 'ي')
      .replaceAll(RegExp('[^\u0621-\u064A0-9a-zA-Z ]'), ' ')
      .replaceAll(RegExp(' +'), ' ')
      .trim()
      .toLowerCase();

  /// Every word of [query] is somewhere in [text]. Both already [plain].
  static bool matches(String text, String query) =>
      query.split(' ').every((w) => w.isEmpty || text.contains(w));

  /// Start and end of the letters of [query] inside [text], to colour them.
  static (int, int)? find(String text, String query) {
    final q = plain(query).split(' ').first;
    if (q.isEmpty) return null;
    final letters = StringBuffer();
    final at = <int>[];
    for (var i = 0; i < text.length; i++) {
      if (_marks.hasMatch(text[i])) continue;
      final p = text[i] == ' ' ? ' ' : plain(text[i]);
      if (p.isEmpty) continue;
      letters.write(p);
      at.add(i);
    }
    final i = letters.toString().indexOf(q);
    if (i < 0) return null;
    var end = at[i + q.length - 1] + 1;
    while (end < text.length && _marks.hasMatch(text[end])) {
      end++;
    }
    return (at[i], end);
  }

  static bool hasMarks(String s) => _marks.hasMatch(s);

  static String adhkar(int n) => switch (n) {
    0 => 'لا أذكار',
    1 => 'ذكر واحد',
    2 => 'ذكران',
    _ => '$n ${_few(n) ? 'أذكار' : (n % 100 >= 11 ? 'ذكرًا' : 'ذكر')}',
  };

  static String times(int n) => switch (n) {
    1 => 'مرة واحدة',
    2 => 'مرتان',
    _ => '$n ${unit(n)}',
  };

  /// The word next to a number that is shown on its own.
  static String unit(int n) => _few(n) ? 'مرات' : 'مرة';

  static String results(int n) => switch (n) {
    1 => 'نتيجة واحدة',
    2 => 'نتيجتان',
    _ => '$n ${_few(n) ? 'نتائج' : 'نتيجة'}',
  };

  static bool _few(int n) => n % 100 >= 3 && n % 100 <= 10;

  /// Accepts ٣ and 3.
  static int? number(String s) => int.tryParse(
    s.replaceAllMapped(
      RegExp('[٠-٩]'),
      (m) => '${m[0]!.codeUnitAt(0) - 0x660}',
    ),
  );
}
