import 'package:flutter/foundation.dart';
import 'package:tasbeh/features/quran/domain/personal/quran_personal_models.dart';

typedef KhatmahData = (
  QuranKhatmah? active,
  List<QuranKhatmah> history,
  QuranReadingPosition? position,
);

/// Everything the khatmah pages may ask for. They store nothing themselves.
@immutable
final class KhatmahDesk {
  const KhatmahDesk({
    required this.load,
    required this.create,
    required this.mark,
    required this.delete,
    required this.openPage,
  });

  final Future<KhatmahData> Function() load;
  final Future<void> Function(int dailyPages) create;
  final Future<void> Function(String khatmahId, int page, bool read) mark;
  final Future<void> Function(String khatmahId) delete;

  /// Completes when the reader is closed again.
  final Future<void> Function(int page) openPage;
}

extension KhatmahReading on QuranKhatmah {
  /// Pages read without a gap from the first one on.
  int get readUpTo => (nextPage ?? 605) - 1;

  QuranKhatmah withPages(Set<int> pages) => QuranKhatmah(
    id: id,
    name: name,
    startedAt: startedAt,
    targetDate: targetDate,
    dailyGoalPages: dailyGoalPages,
    completedPages: pages,
    completedAt: completedAt,
  );
}
