import 'package:meta/meta.dart';
import 'package:tasbeh/features/quran/audio/application/quran_playback_request.dart';
import 'package:tasbeh/features/quran/audio/domain/quran_audio_recording.dart';
import 'package:tasbeh/features/quran/audio/domain/quran_download_authorization.dart';

@immutable
final class QuranAudioPreflight {
  QuranAudioPreflight({
    required this.requestId,
    required this.sequence,
    required Map<int, CachedQuranAudioRecording> cachedRecordings,
    required Map<String, int> knownMissingBytes,
    this.reciter = QuranAudioReciter.alafasy,
  }) : cachedRecordings = Map.unmodifiable(cachedRecordings),
       knownMissingBytes = Map.unmodifiable(knownMissingBytes);

  final String requestId;
  final QuranPlaybackSequence sequence;
  final Map<int, CachedQuranAudioRecording> cachedRecordings;
  final Map<String, int> knownMissingBytes;
  final QuranAudioReciter reciter;

  int get ayahCount => sequence.items.length;
  int get cachedCount => cachedRecordings.length;
  int get cachedBytes => cachedRecordings.values.fold(
    0,
    (total, recording) => total + recording.sizeBytes,
  );
  int get missingCount => ayahCount - cachedCount;
  bool get isFullyCached => missingCount == 0;
  bool get hasExactMissingSize =>
      missingCount > 0 && knownMissingBytes.length == missingCount;
  int? get knownNewDownloadBytes {
    if (knownMissingBytes.isEmpty) return isFullyCached ? 0 : null;
    var total = 0;
    for (final bytes in knownMissingBytes.values) {
      total += bytes;
    }
    return total;
  }

  QuranAudioRecording recordingAt(int index) {
    final item = sequence.items[index];
    return QuranAudioRecording(
      ayahKey: item.ayahKey,
      globalAyahNumber: item.globalAyahNumber,
      reciter: reciter,
    );
  }

  QuranDownloadAuthorization authorize() => QuranDownloadAuthorization(
    requestId: requestId,
    start: sequence.items.first.ayahKey,
    end: sequence.items.last.ayahKey,
    knownRecordingBytes: knownMissingBytes,
  );
}
