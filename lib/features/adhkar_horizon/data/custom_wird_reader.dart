import '../../adhkar_strand/data/wird_from_json.dart';
import '../../adhkar_strand/domain/wird.dart';
import '../domain/adhkar_page_data.dart';
import '../domain/arabic_text.dart';

/// The person's own wird, ready for `WirdScreen` of part 2: it is read with
/// the beads exactly like the four basic wirds.
///
/// [source] holds the app's normalized adhkar by id. It is only needed so that
/// a picked passage of the Quran keeps its mushaf page and a compound dhikr
/// keeps its steps.
Wird wirdFromCustom(
  CustomWird wird, {
  Map<String, Map<String, dynamic>> source = const {},
}) => wirdFromJson(wird.name, [
  for (final (i, d) in wird.adhkar.indexed)
    {
      ...?source[d.sourceId],
      'id': d.sourceId ?? 'own-$i',
      'text': d.text,
      'repeatCount': d.count,
      'order': i,
    },
]);

/// Everything the person can pick, without repeats, from the decoded files in
/// `assets/data/adhkar/normalized/` and from Hisn al-Muslim.
List<DhikrChoice> dhikrLibrary(
  Iterable<List<dynamic>> adhkar, {
  Iterable<Dua> duas = const [],
  Iterable<DhikrChoice> first = const [],
}) {
  final seen = <String>{};
  final out = <DhikrChoice>[];
  void add(DhikrChoice c) {
    if (c.text.isNotEmpty && seen.add(ArabicText.plain(c.text))) out.add(c);
  }

  first.forEach(add);
  for (final list in adhkar) {
    for (final j in list.cast<Map<String, dynamic>>()) {
      final text = j['text'] as String?;
      if (text == null) continue; // compound: read as part of its own wird
      add(
        DhikrChoice(
          id: j['id'] as String,
          text: text,
          count: j['repeatCount'] as int? ?? 1,
        ),
      );
    }
  }
  for (final d in duas) {
    add(DhikrChoice(id: d.id, text: d.text, count: d.count, label: d.title));
  }
  return out;
}
