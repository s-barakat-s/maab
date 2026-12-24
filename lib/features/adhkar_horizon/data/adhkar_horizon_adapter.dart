import '../../adhkar/domain/entities/adhkar.dart';
import '../../adhkar/domain/entities/adhkar_progress.dart';
import '../../adhkar/domain/entities/custom_adhkar_collection.dart';
import '../domain/adhkar_page_data.dart';
import '../domain/arabic_text.dart';

/// Keep the existing repository identities, including the after_prayer key.
String categoryIdFor(BasicWird wird) => switch (wird) {
  BasicWird.afterPrayer => 'after_prayer',
  _ => wird.name,
};

WirdProgress horizonProgress(AdhkarProgressSummary summary) => WirdProgress(
  total: summary.totalSteps,
  read: summary.completedSteps,
  done: summary.isCompleted,
  inProgress: summary.hasProgress,
);

CustomWird horizonCustom(
  CustomAdhkarCollection collection,
  WirdProgress progress,
) => CustomWird(
  id: collection.id,
  name: collection.name,
  progress: progress,
  adhkar: [
    for (final item
        in collection.items.toList()
          ..sort((a, b) => a.order.compareTo(b.order)))
      CustomDhikr(text: item.text, count: item.repeatCount, sourceId: item.id),
  ],
);

/// Match each occurrence once so duplicate picks retain separate progress IDs.
CustomAdhkarCollection collectionFromHorizon(
  CustomWird wird, {
  CustomAdhkarCollection? previous,
  DateTime? now,
}) {
  final time = now ?? DateTime.now();
  final id = previous?.id ?? wird.id ?? 'custom-${time.microsecondsSinceEpoch}';
  final unused = [...?previous?.items];
  final items = <CustomDhikrItem>[];
  for (final (index, dhikr) in wird.adhkar.indexed) {
    final match =
        unused.where((item) => item.id == dhikr.sourceId).firstOrNull ??
        unused
            .where(
              (item) =>
                  item.sourceId == dhikr.sourceId && item.text == dhikr.text,
            )
            .firstOrNull ??
        unused.where((item) => item.text == dhikr.text).firstOrNull;
    unused.remove(match);
    items.add(
      CustomDhikrItem(
        id: match?.id ?? '$id-${time.microsecondsSinceEpoch}-$index',
        text: dhikr.text,
        repeatCount: dhikr.count,
        order: index,
        sourceId: match != null && match.text == dhikr.text
            ? match.sourceId
            : dhikr.sourceId,
      ),
    );
  }
  return CustomAdhkarCollection(
    id: id,
    name: wird.name,
    items: items,
    createdAt: previous?.createdAt ?? time,
    updatedAt: time,
  );
}

/// A rename or reorder keeps today's counts; changed content starts a new read.
bool sameCustomContent(CustomAdhkarCollection a, CustomAdhkarCollection b) {
  if (a.items.length != b.items.length) return false;
  final byId = {for (final item in a.items) item.id: item};
  return b.items.every(
    (item) =>
        byId[item.id]?.text == item.text &&
        byId[item.id]?.repeatCount == item.repeatCount,
  );
}

List<DhikrChoice> horizonLibrary(Iterable<AdhkarCategory> categories) {
  final seen = <String>{};
  return [
    for (final category in categories)
      for (final item in category.items)
        if (!item.isPrelude && seen.add(ArabicText.plain(item.text)))
          DhikrChoice(id: item.id, text: item.text, count: item.repeatCount),
  ];
}

/// Approved short chip labels, backed by existing library content/counts.
/// A missing source is omitted; example religious texts are never substituted.
List<DhikrChoice> horizonSuggestions(List<DhikrChoice> library) {
  const labels = [
    ('رضيت بالله', 'رضيت بالله ربًّا'),
    ('أستغفر الله وأتوب إليه', 'الاستغفار'),
    ('سبحان الله وبحمده', 'سبحان الله وبحمده'),
    ('اللهم صل وسلم', 'الصلاة على النبي'),
    ('لا حول ولا قوة إلا بالله', 'لا حول ولا قوة إلا بالله'),
  ];
  final choices = <DhikrChoice>[];
  for (final (prefix, label) in labels) {
    final query = ArabicText.plain(prefix);
    final source = library
        .where((c) => ArabicText.plain(c.text).startsWith(query))
        .firstOrNull;
    if (source != null) {
      choices.add(
        DhikrChoice(
          id: source.id,
          text: source.text,
          count: source.count,
          label: label,
        ),
      );
    }
  }
  return choices;
}
