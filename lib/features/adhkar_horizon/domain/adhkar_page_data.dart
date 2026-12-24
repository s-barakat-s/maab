/// The four wirds that are always on the page.
enum BasicWird {
  morning('أذكار الصباح', 'morning'),
  evening('أذكار المساء', 'evening'),
  afterPrayer('أذكار بعد الصلاة', 'prayer'),
  sleep('أذكار النوم', 'sleep');

  const BasicWird(this.title, this.planet);

  final String title, planet;

  /// The one to open first at this time of day.
  static BasicWird at(DateTime now) => switch (now.hour) {
    >= 4 && < 12 => morning,
    >= 12 && < 15 => afterPrayer,
    >= 15 && < 21 => evening,
    _ => sleep,
  };
}

/// Where the reader stands today, in adhkar.
class WirdProgress {
  const WirdProgress({
    this.total = 0,
    this.read = 0,
    this.done = false,
    this.inProgress = false,
  });

  final int total, read;
  final bool done;
  final bool inProgress;

  bool get started => (read > 0 || inProgress) && !done;
}

/// One dhikr of the person's own wird.
class CustomDhikr {
  const CustomDhikr({required this.text, this.count = 1, this.sourceId});

  final String text;
  final int count;

  /// The app's id when it was picked from its adhkar; null when written.
  final String? sourceId;

  CustomDhikr copyWith({String? text, int? count}) => CustomDhikr(
    text: text ?? this.text,
    count: count ?? this.count,
    sourceId: sourceId,
  );

  @override
  bool operator ==(Object other) =>
      other is CustomDhikr &&
      other.text == text &&
      other.count == count &&
      other.sourceId == sourceId;

  @override
  int get hashCode => Object.hash(text, count, sourceId);
}

/// The person's own wird. [id] is null until the app has saved it.
class CustomWird {
  const CustomWird({
    this.id,
    required this.name,
    required this.adhkar,
    this.progress = const WirdProgress(),
  });

  final String? id;
  final String name;
  final List<CustomDhikr> adhkar;
  final WirdProgress progress;
}

/// Something that can be added to a custom wird.
class DhikrChoice {
  const DhikrChoice({
    required this.id,
    required this.text,
    this.count = 1,
    this.label,
  });

  final String id, text;
  final int count;

  /// Short name for the quick suggestions, such as "الاستغفار".
  final String? label;
}

/// A section of Hisn al-Muslim and the colour of its small planet.
class DuaSection {
  const DuaSection(this.name, this.planet);

  final String name;

  /// morning, evening, prayer, sleep, travel, wake, rain or relief.
  final String planet;
}

class Dua {
  const Dua({
    required this.id,
    required this.section,
    required this.title,
    required this.text,
    this.source = '',
    this.note,
    this.count = 1,
    this.planet,
  });

  /// `{id, section, title, text, source, note, count, planet}`.
  factory Dua.fromJson(Map<String, dynamic> j) => Dua(
    id: j['id'] as String,
    section: j['section'] as String,
    title: j['title'] as String,
    text: j['text'] as String,
    source: j['source'] as String? ?? '',
    note: j['note'] as String?,
    count: j['count'] as int? ?? 1,
    planet: j['planet'] as String?,
  );

  final String id, section, title, text, source;

  /// What to do while saying it, shown above the text.
  final String? note;
  final int count;

  /// Overrides the colour of the section.
  final String? planet;
}
