import 'package:meta/meta.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';

@immutable
final class QuranDownloadAuthorizationSnapshot {
  const QuranDownloadAuthorizationSnapshot({
    required this.requestId,
    required this.start,
    required this.end,
    required this.transferredBytes,
    required this.activeTransfers,
    required this.cancelled,
  });

  final String requestId;
  final AyahKey start;
  final AyahKey end;
  final int transferredBytes;
  final int activeTransfers;
  final bool cancelled;
}

/// Explicit consent to download missing recordings for one immutable range.
///
/// This is deliberately not a byte budget. Individual downloads remain bound
/// by the repository's per-recording safety ceiling.
final class QuranDownloadAuthorization {
  QuranDownloadAuthorization({
    required this.requestId,
    required this.start,
    required this.end,
    Map<String, int> knownRecordingBytes = const {},
  }) : _knownRecordingBytes = Map.unmodifiable(knownRecordingBytes);

  final String requestId;
  final AyahKey start;
  final AyahKey end;
  final Map<String, int> _knownRecordingBytes;
  int _transferredBytes = 0;
  int _activeTransfers = 0;
  bool _cancelled = false;

  QuranDownloadAuthorizationSnapshot get snapshot =>
      QuranDownloadAuthorizationSnapshot(
        requestId: requestId,
        start: start,
        end: end,
        transferredBytes: _transferredBytes,
        activeTransfers: _activeTransfers,
        cancelled: _cancelled,
      );

  int? knownBytesFor(String recordingIdentity) =>
      _knownRecordingBytes[recordingIdentity];

  QuranDownloadLease authorizeRecording({
    required String recordingIdentity,
    required int maximumRecordingBytes,
  }) {
    if (_cancelled) throw const QuranDownloadAuthorizationException.cancelled();
    final known = knownBytesFor(recordingIdentity);
    if (known != null && (known <= 0 || known > maximumRecordingBytes)) {
      throw const QuranDownloadAuthorizationException.oversized();
    }
    _activeTransfers++;
    return QuranDownloadLease._(this, maximumRecordingBytes);
  }

  void cancel() => _cancelled = true;

  void _record(int bytes) {
    if (_cancelled) throw const QuranDownloadAuthorizationException.cancelled();
    _transferredBytes += bytes;
  }

  void _closeTransfer() => _activeTransfers--;
}

final class QuranDownloadLease {
  QuranDownloadLease._(this._authorization, this.maximumBytes);

  final QuranDownloadAuthorization _authorization;
  final int maximumBytes;
  int _transferredBytes = 0;
  bool _closed = false;

  int get remainingBytes => maximumBytes - _transferredBytes;

  void recordTransferred(int bytes) {
    if (_closed || bytes < 0 || bytes > remainingBytes) {
      throw const QuranDownloadAuthorizationException.oversized();
    }
    _authorization._record(bytes);
    _transferredBytes += bytes;
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _authorization._closeTransfer();
  }
}

final class QuranDownloadAuthorizationException implements Exception {
  const QuranDownloadAuthorizationException._({
    required this.cancelled,
    required this.oversized,
  });
  const QuranDownloadAuthorizationException.cancelled()
    : this._(cancelled: true, oversized: false);
  const QuranDownloadAuthorizationException.oversized()
    : this._(cancelled: false, oversized: true);

  final bool cancelled;
  final bool oversized;

  String get userMessage => cancelled
      ? 'أُلغي تنزيل التلاوة.'
      : 'حجم تسجيل الآية غير متوقع. لم يبدأ الاستماع.';
}
