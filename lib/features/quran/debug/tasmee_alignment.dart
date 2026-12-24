/// Comparison copies only. Neither canonical text nor raw ASR is rewritten.
String normalizeTasmeeWord(String text) => text
    .replaceAll(
      RegExp(r'[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0640]'),
      '',
    )
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll(RegExp(r'[\u0600-\u060F\u061B\u061F،.!?:;"()\[\]{}«»]'), '')
    .trim();

enum TasmeeEditKind { match, missing, inserted, substituted }

class TasmeeEdit {
  const TasmeeEdit(this.kind, this.reference, this.recognized);
  final TasmeeEditKind kind;
  final String? reference;
  final String? recognized;
}

/// Unit-cost word Levenshtein. Ties: diagonal, deletion, insertion.
List<TasmeeEdit> alignTasmeeWords(String reference, String recognized) {
  List<String> words(String text) => text
      .split(RegExp(r'\s+'))
      .where((w) => normalizeTasmeeWord(w).isNotEmpty)
      .toList();
  final a = words(reference), b = words(recognized);
  if (a.length > 1024 || b.length > 1024) {
    throw const FormatException('المقطع أطول من حد المقارنة التجريبية');
  }
  final an = a.map(normalizeTasmeeWord).toList();
  final bn = b.map(normalizeTasmeeWord).toList();
  final d = List.generate(a.length + 1, (_) => List.filled(b.length + 1, 0));
  for (var i = 0; i <= a.length; i++) {
    d[i][0] = i;
  }
  for (var j = 0; j <= b.length; j++) {
    d[0][j] = j;
  }
  for (var i = 1; i <= a.length; i++) {
    for (var j = 1; j <= b.length; j++) {
      final diagonal = d[i - 1][j - 1] + (an[i - 1] == bn[j - 1] ? 0 : 1);
      final deletion = d[i - 1][j] + 1, insertion = d[i][j - 1] + 1;
      d[i][j] = [diagonal, deletion, insertion].reduce((x, y) => x < y ? x : y);
    }
  }
  final result = <TasmeeEdit>[];
  var i = a.length, j = b.length;
  while (i > 0 || j > 0) {
    if (i > 0 &&
        j > 0 &&
        d[i][j] == d[i - 1][j - 1] + (an[i - 1] == bn[j - 1] ? 0 : 1)) {
      result.add(
        TasmeeEdit(
          an[i - 1] == bn[j - 1]
              ? TasmeeEditKind.match
              : TasmeeEditKind.substituted,
          a[--i],
          b[--j],
        ),
      );
    } else if (i > 0 && d[i][j] == d[i - 1][j] + 1) {
      result.add(TasmeeEdit(TasmeeEditKind.missing, a[--i], null));
    } else {
      result.add(TasmeeEdit(TasmeeEditKind.inserted, null, b[--j]));
    }
  }
  return result.reversed.toList(growable: false);
}
