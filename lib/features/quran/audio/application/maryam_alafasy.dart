import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:tasbeh/features/quran/audio/application/quran_playback_request.dart';
import 'package:tasbeh/features/quran/audio/domain/quran_audio_recording.dart';

/// Task 14 prototype: Surah Maryam (19) as ONE surah file with ayah timings.
///
/// Source pair (audited 15 Dec 2026, see SOURCE_TIMING_AUDIT.md): the
/// MP3Quran `mishary-alafasy/r1` file and the ayah timings of the same
/// recitation code. The file and its timings must never be mixed with
/// another provider's file (e.g. QUL), whose edition differs.
///
/// Rights: MP3Quran's site explicitly permits copying material and using
/// its links, which covers this prototype. Written confirmation from
/// MP3Quran is still required before any commercial or bundled-offline
/// public release. Attribution is shown in the downloads UI.
abstract final class MaryamAlafasyPrototype {
  static const surahNumber = 19;
  static const ayahCount = 98;
  static const recitationCode = 'mishary-alafasy/r1';
  static const providerName = 'MP3Quran';
  static const totalBytes = 20530713;
  static const expectedEtag = '"0c364036b57f8ed7945f790701dc36f2"';
  static const fileDuration = Duration(milliseconds: 1283000);
  static final fileUri = Uri.https(
    'cdn.mp3quran.net',
    '/audio/mishary-alafasy/r1/019.mp3',
  );

  /// Whether [request] can be served by the single Maryam surah file:
  /// the whole requested range lies inside Surah Maryam.
  static bool supportsRequest(QuranPlaybackRequest request) {
    if (request.start.surahNumber != surahNumber) return false;
    return switch (request.type) {
      QuranPlaybackRequestType.singleAyah ||
      QuranPlaybackRequestType.fullSurah ||
      QuranPlaybackRequestType.fromAyahToSurahEnd => true,
      QuranPlaybackRequestType.selectedRange ||
      QuranPlaybackRequestType.customRange =>
        request.end?.surahNumber == surahNumber,
      QuranPlaybackRequestType.currentPage =>
        request.pageAyahs.isNotEmpty &&
            request.pageAyahs.every((ayah) => ayah.surahNumber == surahNumber),
      QuranPlaybackRequestType.currentJuz ||
      QuranPlaybackRequestType.currentRubElHizb ||
      QuranPlaybackRequestType.quranFromHere => false,
    };
  }

  static bool supportsReciter(QuranAudioReciter reciter) =>
      reciter.editionId == QuranAudioReciter.alafasy.editionId;

  /// Timing of canonical [ayahNumber] (1..98).
  static MaryamAyahTiming timingForAyah(int ayahNumber) =>
      maryamAlafasyTimings[ayahNumber];

  /// The ayah being recited at [position], or null before the basmala
  /// (the untimed introduction). Ayah 0 is the basmala. Short gaps between
  /// ayahs keep the previous ayah so the highlight does not flicker.
  static int? ayahAtPosition(Duration position) {
    final ms = position.inMilliseconds;
    if (ms < maryamAlafasyTimings.first.startMs) return null;
    var low = 0;
    var high = maryamAlafasyTimings.length - 1;
    while (low < high) {
      final middle = (low + high + 1) ~/ 2;
      if (maryamAlafasyTimings[middle].startMs <= ms) {
        low = middle;
      } else {
        high = middle - 1;
      }
    }
    return maryamAlafasyTimings[low].ayah;
  }
}

@immutable
final class MaryamAyahTiming {
  const MaryamAyahTiming(this.ayah, this.startMs, this.endMs);

  /// 0 is the basmala; 1..98 are the canonical ayahs of Maryam.
  final int ayah;
  final int startMs;
  final int endMs;

  Duration get start => Duration(milliseconds: startMs);
  Duration get end => Duration(milliseconds: endMs);
}

/// MP3Quran `mishary-alafasy/r1` ayah timings for Surah Maryam, fetched
/// 15 Dec 2026 from
/// https://api.mp3quran.net/v4/recitations/mishary-alafasy/r1/surahs/19/ayah-timings
/// (`complete=true`, 99 entries). Embedded so downloaded playback keeps
/// its highlight fully offline.
const maryamAlafasyTimings = <MaryamAyahTiming>[
  MaryamAyahTiming(0, 7273, 13625),
  MaryamAyahTiming(1, 14050, 27320),
  MaryamAyahTiming(2, 27820, 33000),
  MaryamAyahTiming(3, 33500, 39940),
  MaryamAyahTiming(4, 40450, 56624),
  MaryamAyahTiming(5, 57180, 73464),
  MaryamAyahTiming(6, 73464, 80784),
  MaryamAyahTiming(7, 81320, 95670),
  MaryamAyahTiming(8, 96130, 109820),
  MaryamAyahTiming(9, 110340, 122623),
  MaryamAyahTiming(10, 122623, 137063),
  MaryamAyahTiming(11, 137610, 151414),
  MaryamAyahTiming(12, 151860, 161262),
  MaryamAyahTiming(13, 161262, 169222),
  MaryamAyahTiming(14, 169670, 177703),
  MaryamAyahTiming(15, 178070, 186934),
  MaryamAyahTiming(16, 187430, 197718),
  MaryamAyahTiming(17, 197993, 218822),
  MaryamAyahTiming(18, 219280, 231320),
  MaryamAyahTiming(19, 231790, 242358),
  MaryamAyahTiming(20, 242760, 254640),
  MaryamAyahTiming(21, 255030, 284341),
  MaryamAyahTiming(22, 284930, 292181),
  MaryamAyahTiming(23, 292680, 314774),
  MaryamAyahTiming(24, 315081, 326900),
  MaryamAyahTiming(25, 327400, 338838),
  MaryamAyahTiming(26, 339390, 371926),
  MaryamAyahTiming(27, 372260, 383860),
  MaryamAyahTiming(28, 384290, 397460),
  MaryamAyahTiming(29, 397900, 409960),
  MaryamAyahTiming(30, 410390, 419939),
  MaryamAyahTiming(31, 420410, 433699),
  MaryamAyahTiming(32, 433699, 442419),
  MaryamAyahTiming(33, 442820, 451830),
  MaryamAyahTiming(34, 452290, 462430),
  MaryamAyahTiming(35, 462790, 484259),
  MaryamAyahTiming(36, 484510, 498499),
  MaryamAyahTiming(37, 498670, 516419),
  MaryamAyahTiming(38, 516560, 530218),
  MaryamAyahTiming(39, 530380, 543658),
  MaryamAyahTiming(40, 543990, 554658),
  MaryamAyahTiming(41, 555030, 566017),
  MaryamAyahTiming(42, 566510, 580417),
  MaryamAyahTiming(43, 580417, 599737),
  MaryamAyahTiming(44, 600090, 613990),
  MaryamAyahTiming(45, 614390, 630737),
  MaryamAyahTiming(46, 631050, 650137),
  MaryamAyahTiming(47, 650137, 662110),
  MaryamAyahTiming(48, 662550, 681296),
  MaryamAyahTiming(49, 681670, 701536),
  MaryamAyahTiming(50, 701536, 712056),
  MaryamAyahTiming(51, 712460, 725136),
  MaryamAyahTiming(52, 725500, 734856),
  MaryamAyahTiming(53, 735190, 744455),
  MaryamAyahTiming(54, 744455, 758415),
  MaryamAyahTiming(55, 758840, 769895),
  MaryamAyahTiming(56, 770250, 780974),
  MaryamAyahTiming(57, 781340, 785495),
  MaryamAyahTiming(58, 785860, 829630),
  MaryamAyahTiming(59, 830220, 842214),
  MaryamAyahTiming(60, 842214, 858374),
  MaryamAyahTiming(61, 858374, 873374),
  MaryamAyahTiming(62, 873770, 886253),
  MaryamAyahTiming(63, 886540, 896413),
  MaryamAyahTiming(64, 896860, 912813),
  MaryamAyahTiming(65, 913130, 926710),
  MaryamAyahTiming(66, 927220, 936012),
  MaryamAyahTiming(67, 936012, 947572),
  MaryamAyahTiming(68, 947572, 966012),
  MaryamAyahTiming(69, 966550, 979172),
  MaryamAyahTiming(70, 979172, 987371),
  MaryamAyahTiming(71, 987371, 998932),
  MaryamAyahTiming(72, 999390, 1008332),
  MaryamAyahTiming(73, 1008690, 1032812),
  MaryamAyahTiming(74, 1033140, 1043491),
  MaryamAyahTiming(75, 1043491, 1076291),
  MaryamAyahTiming(76, 1076291, 1093390),
  MaryamAyahTiming(77, 1093930, 1104691),
  MaryamAyahTiming(78, 1105180, 1112690),
  MaryamAyahTiming(79, 1112690, 1121490),
  MaryamAyahTiming(80, 1121490, 1127210),
  MaryamAyahTiming(81, 1127210, 1136010),
  MaryamAyahTiming(82, 1136010, 1145090),
  MaryamAyahTiming(83, 1145090, 1156370),
  MaryamAyahTiming(84, 1156750, 1164049),
  MaryamAyahTiming(85, 1164430, 1170889),
  MaryamAyahTiming(86, 1170889, 1177129),
  MaryamAyahTiming(87, 1177450, 1187129),
  MaryamAyahTiming(88, 1187129, 1191809),
  MaryamAyahTiming(89, 1191809, 1195209),
  MaryamAyahTiming(90, 1195570, 1206769),
  MaryamAyahTiming(91, 1206970, 1212049),
  MaryamAyahTiming(92, 1212049, 1219728),
  MaryamAyahTiming(93, 1219728, 1231449),
  MaryamAyahTiming(94, 1231449, 1235809),
  MaryamAyahTiming(95, 1236140, 1242500),
  MaryamAyahTiming(96, 1243010, 1253849),
  MaryamAyahTiming(97, 1253849, 1266569),
  MaryamAyahTiming(98, 1266920, 1280726),
];

enum MaryamDownloadState {
  notDownloaded,
  downloading,
  paused,
  downloaded,
  error,
}

/// Download store for the single Maryam surah file: HTTP Range
/// pause/resume, size check against the audited edition, locally computed
/// SHA-256 stored in a sidecar and re-verified before offline playback,
/// and deletion. Kept apart from the per-ayah cache so neither store can
/// corrupt the other.
final class MaryamAlafasyStore extends ChangeNotifier {
  MaryamAlafasyStore({Future<Directory> Function()? rootProvider})
    : _rootProvider = rootProvider ?? _defaultRoot;

  static Future<Directory> _defaultRoot() async => Directory(
    p.join(
      (await getApplicationSupportDirectory()).path,
      'quran_audio',
      'maryam_alafasy_mp3quran',
    ),
  );

  final Future<Directory> Function() _rootProvider;

  MaryamDownloadState _state = MaryamDownloadState.notDownloaded;
  int _receivedBytes = 0;
  String? _sha256;
  String? _errorMessage;
  bool _refreshed = false;
  bool _verifiedThisSession = false;
  HttpClient? _client;
  StreamSubscription<List<int>>? _subscription;
  Completer<bool>? _downloadCompleter;
  Completer<void>? _responseDone;
  bool _pauseRequested = false;

  MaryamDownloadState get state => _state;
  int get receivedBytes => _receivedBytes;
  int get totalBytes => MaryamAlafasyPrototype.totalBytes;
  double get progress =>
      totalBytes == 0 ? 0 : (_receivedBytes / totalBytes).clamp(0, 1);
  bool get isDownloaded => _state == MaryamDownloadState.downloaded;
  bool get isDownloading => _state == MaryamDownloadState.downloading;
  bool get hasPartial =>
      _state == MaryamDownloadState.paused && _receivedBytes > 0;
  String? get sha256Hex => _sha256;
  String? get errorMessage => _errorMessage;

  Future<File> _file() async =>
      File(p.join((await _rootProvider()).path, '019.mp3'));
  Future<File> _partFile() async =>
      File(p.join((await _rootProvider()).path, '019.mp3.part'));
  Future<File> _sidecarFile() async =>
      File(p.join((await _rootProvider()).path, '019.json'));

  /// Reads the on-disk state once (and again after external changes).
  /// A complete file is only reported downloaded when its size matches
  /// the audited edition and its SHA-256 matches the sidecar written at
  /// download time.
  Future<void> refresh({bool force = false}) async {
    if (_refreshed && !force) return;
    if (isDownloading) return;
    _refreshed = true;
    try {
      final file = await _file();
      if (await file.exists() &&
          await file.length() == MaryamAlafasyPrototype.totalBytes) {
        final expected = await _readSidecarSha256();
        final actual = await _hashFile(file);
        if (expected != null && expected == actual) {
          _state = MaryamDownloadState.downloaded;
          _receivedBytes = MaryamAlafasyPrototype.totalBytes;
          _sha256 = actual;
          _verifiedThisSession = true;
          _errorMessage = null;
          notifyListeners();
          return;
        }
        // Size matches but integrity cannot be proven: do not trust it.
        _state = MaryamDownloadState.error;
        _receivedBytes = MaryamAlafasyPrototype.totalBytes;
        _sha256 = actual;
        _errorMessage =
            'تعذر التحقق من سلامة ملف سورة مريم المحفوظ. احذفه ونزّله مجددًا.';
        notifyListeners();
        return;
      }
      final part = await _partFile();
      if (await part.exists()) {
        final length = await part.length();
        if (length > 0 && length < MaryamAlafasyPrototype.totalBytes) {
          _state = MaryamDownloadState.paused;
          _receivedBytes = length;
          notifyListeners();
          return;
        }
      }
      _state = MaryamDownloadState.notDownloaded;
      _receivedBytes = 0;
      notifyListeners();
    } on Object {
      _state = MaryamDownloadState.error;
      _errorMessage = 'تعذر فحص ملف سورة مريم المحفوظ.';
      notifyListeners();
    }
  }

  /// The verified local file for offline playback, or null when the file
  /// is not downloaded (or fails verification).
  Future<Uri?> verifiedLocalFileUri() async {
    await refresh();
    if (!isDownloaded) return null;
    if (!_verifiedThisSession) {
      final file = await _file();
      final actual = await _hashFile(file);
      if (actual != _sha256) {
        _state = MaryamDownloadState.error;
        _errorMessage =
            'تعذر التحقق من سلامة ملف سورة مريم المحفوظ. احذفه ونزّله مجددًا.';
        notifyListeners();
        return null;
      }
      _verifiedThisSession = true;
    }
    return (await _file()).uri;
  }

  /// Starts or resumes the download. Resolves true only when the complete
  /// file is downloaded, size-checked, hashed and promoted; false when
  /// paused or failed (see [state] / [errorMessage]).
  Future<bool> download() async {
    if (isDownloading) return _downloadCompleter?.future ?? false;
    await refresh();
    if (isDownloaded) return true;
    _pauseRequested = false;
    _errorMessage = null;
    _state = MaryamDownloadState.downloading;
    notifyListeners();
    final completer = Completer<bool>();
    _downloadCompleter = completer;
    unawaited(_runDownload(completer));
    return completer.future;
  }

  Future<void> _runDownload(Completer<bool> completer) async {
    IOSink? sink;
    try {
      final root = await _rootProvider();
      await root.create(recursive: true);
      final part = await _partFile();
      var existing = await part.exists() ? await part.length() : 0;
      if (existing >= MaryamAlafasyPrototype.totalBytes) {
        await part.delete();
        existing = 0;
      }
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 30);
      _client = client;
      final request = await client.getUrl(MaryamAlafasyPrototype.fileUri);
      if (existing > 0) {
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=$existing-');
      }
      final response = await request.close();
      final resumed =
          existing > 0 && response.statusCode == HttpStatus.partialContent;
      if (response.statusCode != HttpStatus.ok && !resumed) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      if (!resumed) existing = 0;
      _receivedBytes = existing;
      sink = part.openWrite(mode: resumed ? FileMode.append : FileMode.write);
      var lastNotified = existing;
      final done = Completer<void>();
      _responseDone = done;
      _subscription = response.listen(
        (chunk) {
          sink?.add(chunk);
          _receivedBytes += chunk.length;
          if (_receivedBytes - lastNotified >= 262144) {
            lastNotified = _receivedBytes;
            notifyListeners();
          }
        },
        onError: done.completeError,
        onDone: done.complete,
        cancelOnError: true,
      );
      await done.future;
      await sink.flush();
      await sink.close();
      sink = null;
      if (_pauseRequested) {
        _state = MaryamDownloadState.paused;
        notifyListeners();
        completer.complete(false);
        return;
      }
      final length = await part.length();
      if (length != MaryamAlafasyPrototype.totalBytes) {
        _state = MaryamDownloadState.paused;
        _receivedBytes = length;
        _errorMessage = 'توقف التنزيل قبل اكتماله. يمكنك الاستئناف.';
        notifyListeners();
        completer.complete(false);
        return;
      }
      final digest = await _hashFile(part);
      final file = await _file();
      if (await file.exists()) await file.delete();
      await part.rename(file.path);
      await (await _sidecarFile()).writeAsString(
        jsonEncode({
          'provider': MaryamAlafasyPrototype.providerName,
          'recitation': MaryamAlafasyPrototype.recitationCode,
          'surah': MaryamAlafasyPrototype.surahNumber,
          'bytes': MaryamAlafasyPrototype.totalBytes,
          'etag': MaryamAlafasyPrototype.expectedEtag,
          'sha256': digest,
          'source': MaryamAlafasyPrototype.fileUri.toString(),
        }),
      );
      _sha256 = digest;
      _verifiedThisSession = true;
      _receivedBytes = MaryamAlafasyPrototype.totalBytes;
      _state = MaryamDownloadState.downloaded;
      notifyListeners();
      completer.complete(true);
    } on Object {
      await sink?.close();
      if (_pauseRequested) {
        final part = await _partFile();
        _receivedBytes = await part.exists() ? await part.length() : 0;
        _state = _receivedBytes > 0
            ? MaryamDownloadState.paused
            : MaryamDownloadState.notDownloaded;
      } else {
        _state = MaryamDownloadState.error;
        _errorMessage = 'تعذر تنزيل سورة مريم. تحقق من الاتصال وحاول مجددًا.';
      }
      notifyListeners();
      if (!completer.isCompleted) completer.complete(false);
    } finally {
      _subscription = null;
      _responseDone = null;
      _client?.close(force: true);
      _client = null;
      if (identical(_downloadCompleter, completer)) {
        _downloadCompleter = null;
      }
    }
  }

  /// Pauses an active download, keeping the partial file for Range resume.
  Future<void> pause() async {
    if (!isDownloading) return;
    _pauseRequested = true;
    await _subscription?.cancel();
    final done = _responseDone;
    if (done != null && !done.isCompleted) {
      done.completeError(const _MaryamDownloadPaused());
    }
    _client?.close(force: true);
    // The download future settles the paused state from the part file.
    await _downloadCompleter?.future;
  }

  /// Deletes the downloaded file, any partial download and the sidecar.
  Future<void> delete() async {
    if (isDownloading) await pause();
    for (final file in [
      await _file(),
      await _partFile(),
      await _sidecarFile(),
    ]) {
      if (await file.exists()) await file.delete();
    }
    _state = MaryamDownloadState.notDownloaded;
    _receivedBytes = 0;
    _sha256 = null;
    _errorMessage = null;
    _verifiedThisSession = false;
    _refreshed = true;
    notifyListeners();
  }

  Future<String?> _readSidecarSha256() async {
    try {
      final sidecar = await _sidecarFile();
      if (!await sidecar.exists()) return null;
      final decoded = jsonDecode(await sidecar.readAsString());
      if (decoded is Map && decoded['sha256'] is String) {
        return decoded['sha256'] as String;
      }
    } on Object {
      return null;
    }
    return null;
  }

  Future<String> _hashFile(File file) async =>
      (await sha256.bind(file.openRead()).first).toString();
}

final class _MaryamDownloadPaused implements Exception {
  const _MaryamDownloadPaused();
}
