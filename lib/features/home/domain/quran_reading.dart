import 'package:tasbeh/features/quran/data/annotations/quran_annotation_store.dart';
import 'package:tasbeh/features/quran/domain/personal/quran_personal_models.dart';

/// Last Quran reading position shown on the Home "Continue Quran" card.
abstract final class QuranReadingSource {
  static Future<QuranReadingPosition?> load() async {
    final store = QuranAnnotationStore();
    try {
      return await store.loadReadingPosition();
    } finally {
      await store.close();
    }
  }
}
