import '../domain/wird.dart';
import 'mushaf_passages.dart';

/// Ayat al-Kursi in these two wirds is not marked as Quran in the app's data.
const _kursi = {
  'hisn-after_prayer-c338a73d735a7670',
  'hisn-sleep-c338a73d735a7670',
};

/// Builds a [Wird] from the app's normalized adhkar
/// (`assets/data/adhkar/normalized/*.json`, decoded).
Wird wirdFromJson(String title, List<dynamic> adhkar) {
  final items = adhkar.cast<Map<String, dynamic>>().toList()
    ..sort((a, b) => (a['order'] as int).compareTo(b['order'] as int));
  final steps = <WirdStep>[];
  for (var slot = 0; slot < items.length; slot++) {
    final item = items[slot];
    final parts = (item['steps'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    // Compound: its steps, as many times over as the whole is repeated.
    final rounds = parts.isEmpty ? 1 : item['repeatCount'] as int? ?? 1;
    for (var round = 1; round <= rounds; round++) {
      for (final part in parts.isEmpty ? [item] : parts) {
        final quran = part['quran'] as Map<String, dynamic>?;
        steps.add(
          wirdStep(
            id: part['id'] as String,
            text: part['text'] as String,
            count: part['repeatCount'] as int? ?? 1,
            slot: slot,
            round: round,
            rounds: rounds,
            surah: quran?['isQuran'] == true
                ? quran!['surah'] as String?
                : null,
            ayahFrom: quran?['ayahFrom'] as int?,
            ayahTo: quran?['ayahTo'] as int?,
          ),
        );
      }
    }
  }
  return Wird(title, steps);
}

/// The same for one dhikr, when the app already holds it as an entity.
WirdStep wirdStep({
  required String id,
  required String text,
  required int count,
  required int slot,
  int round = 1,
  int rounds = 1,
  String? surah,
  int? ayahFrom,
  int? ayahTo,
}) {
  final key = _kursi.contains(id)
      ? 'البقرة:255-255'
      : ayahFrom == null
      ? surah
      : '$surah:$ayahFrom-${ayahTo ?? ayahFrom}';
  final passage = mushafPassages[key];
  return WirdStep(
    id: id,
    text: text,
    count: count,
    slot: slot,
    round: round,
    rounds: rounds,
    passage: passage,
    lead: passage == null ? null : _lead(text),
  );
}

String? _lead(String text) {
  final letters = text
      .replaceAll(RegExp('[\u064B-\u065F\u0670]'), '')
      .trimLeft();
  if (letters.startsWith('أعوذ بالله')) {
    return 'أَعُوذُ بِاللَّهِ مِنَ الشَّيْطَانِ الرَّجِيمِ';
  }
  if (letters.startsWith('بسم الله')) {
    return 'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ';
  }
  return null;
}
