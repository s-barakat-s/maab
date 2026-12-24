import 'package:tasbeh/features/adhkar/domain/entities/adhkar.dart';
import 'package:tasbeh/features/adhkar/presentation/controllers/wird_reader_controller.dart';
import '../domain/wird.dart';
import 'wird_from_json.dart';

/// Uses the app's already-normalized, customized and cycle-expanded entities.
/// No second progress store or completion record is created.
class MaabWirdSession {
  MaabWirdSession(this.reader) : wird = fromCategory(reader.category);

  final WirdReaderController reader;
  final Wird wird;
  Future<void> _pending = Future.value();

  static Wird fromCategory(AdhkarCategory category) {
    var slot = -1;
    String? previous;
    final rounds = <String, int>{};
    for (final item in category.items) {
      if (item.entryType == DhikrEntryType.compositeStep) {
        final round = int.tryParse(item.id.split('-cycle-').last) ?? 1;
        final parent = item.parentId ?? item.id;
        if (round > (rounds[parent] ?? 1)) rounds[parent] = round;
      }
    }
    final steps = <WirdStep>[];
    for (final item in category.items) {
      final group = item.parentId ?? item.id;
      if (group != previous) {
        slot++;
        previous = group;
      }
      steps.add(
        wirdStep(
          id: item.id,
          text: item.text,
          count: item.repeatCount,
          slot: slot,
          round: item.entryType == DhikrEntryType.compositeStep
              ? int.tryParse(item.id.split('-cycle-').last) ?? 1
              : 1,
          rounds: rounds[item.parentId] ?? 1,
          surah: item.isQuran == true ? item.surah : null,
          ayahFrom: item.ayahFrom,
          ayahTo: item.ayahTo,
        ),
      );
    }
    return Wird(category.title, steps);
  }

  int get initialStep => reader.isComplete ? 0 : reader.index;
  int get initialCount =>
      reader.isComplete ? 0 : reader.current.repeatCount - reader.remaining;
  Future<void> get flushed => _pending;
  int countForStep(int step) {
    final entry = wird.steps[step];
    return reader.isItemCompleted(entry.id)
        ? 0
        : entry.count - reader.remainingFor(entry.id);
  }

  Future<void> restart() async {
    await flushed;
    await reader.restart();
  }

  void onProgress(int step, int count) {
    final entry = wird.steps[step];
    _pending = _pending.then((_) async {
      if (reader.isItemCompleted(entry.id)) return;
      final consumed = entry.count - reader.remainingFor(entry.id);
      for (var n = consumed; n < count; n++) {
        await reader.decrementItem(entry.id);
      }
      if (!reader.isItemCompleted(entry.id)) await reader.selectItem(entry.id);
    });
  }

  /// Completion was recorded by the last repetition through the existing
  /// reader's Daily Wird path. Wait for it instead of recording it twice.
  Future<void> onFinished() => flushed;
}
