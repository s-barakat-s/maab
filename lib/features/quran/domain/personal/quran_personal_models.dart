import 'package:meta/meta.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';

@immutable
final class QuranReadingPosition {
  const QuranReadingPosition({
    required this.pageNumber,
    required this.updatedAt,
    this.ayahKey,
    this.surahName,
  });

  final int pageNumber;
  final AyahKey? ayahKey;
  final String? surahName;
  final DateTime updatedAt;
}

@immutable
final class QuranPageBookmark {
  const QuranPageBookmark({
    required this.pageNumber,
    required this.createdAt,
    this.ayahKey,
    this.title,
  });

  final int pageNumber;
  final AyahKey? ayahKey;
  final DateTime createdAt;
  final String? title;
}

@immutable
final class QuranAyahBookmark {
  const QuranAyahBookmark({
    required this.ayahKey,
    required this.createdAt,
    this.title,
  });

  final AyahKey ayahKey;
  final DateTime createdAt;
  final String? title;
}

@immutable
final class QuranRangeBookmark {
  const QuranRangeBookmark({
    required this.id,
    required this.start,
    required this.end,
    required this.createdAt,
    this.title,
  });

  final String id;
  final AyahKey start;
  final AyahKey end;
  final DateTime createdAt;
  final String? title;
}

@immutable
final class QuranReadingRibbon {
  const QuranReadingRibbon({
    required this.pageNumber,
    required this.updatedAt,
    this.ayahKey,
  });

  final int pageNumber;
  final AyahKey? ayahKey;
  final DateTime updatedAt;
}

@immutable
final class QuranRibbonReference {
  const QuranRibbonReference({
    required this.id,
    required this.name,
    required this.colorId,
    required this.pageNumber,
    required this.createdAt,
    required this.updatedAt,
    required this.revision,
    this.ayahKey,
  });

  final String id;
  final String name;
  final String colorId;
  final int pageNumber;
  final AyahKey? ayahKey;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int revision;

  bool get isAyahReference => ayahKey != null;
}

@immutable
final class QuranKhatmah {
  const QuranKhatmah({
    required this.id,
    required this.name,
    required this.startedAt,
    required this.completedPages,
    this.targetDate,
    this.dailyGoalPages,
    this.completedAt,
  });

  final String id;
  final String name;
  final DateTime startedAt;
  final DateTime? targetDate;
  final int? dailyGoalPages;
  final Set<int> completedPages;
  final DateTime? completedAt;

  bool get isComplete => completedAt != null || completedPages.length == 604;
  double get progress => completedPages.length / 604;
  int get remainingPages => 604 - completedPages.length;
  int? get nextPage {
    for (var page = 1; page <= 604; page++) {
      if (!completedPages.contains(page)) return page;
    }
    return null;
  }
}
