import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/quran/audio/domain/quran_download_authorization.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';

void main() {
  QuranDownloadAuthorization authorization({
    Map<String, int> knownRecordingBytes = const {},
  }) => QuranDownloadAuthorization(
    requestId: 'request-a',
    start: const AyahKey(1, 1),
    end: const AyahKey(1, 3),
    knownRecordingBytes: knownRecordingBytes,
  );

  test('range consent tracks bytes without an aggregate session cap', () {
    final value = authorization();
    for (var index = 0; index < 4; index++) {
      final lease = value.authorizeRecording(
        recordingIdentity: 'recording-$index',
        maximumRecordingBytes: 100,
      );
      lease.recordTransferred(100);
      lease.close();
    }

    expect(value.snapshot.transferredBytes, 400);
    expect(value.snapshot.activeTransfers, 0);
  });

  test('three parallel transfers retain independent per-file ceilings', () {
    final value = authorization();
    final leases = [
      for (var index = 0; index < 3; index++)
        value.authorizeRecording(
          recordingIdentity: 'recording-$index',
          maximumRecordingBytes: 80,
        ),
    ];
    expect(leases.map((lease) => lease.maximumBytes), everyElement(80));
    expect(value.snapshot.activeTransfers, 3);
    for (final lease in leases) {
      lease.close();
    }
    expect(value.snapshot.activeTransfers, 0);
  });

  test('known oversized recording is rejected by the per-file guard', () {
    final value = authorization(knownRecordingBytes: const {'known': 101});
    expect(
      () => value.authorizeRecording(
        recordingIdentity: 'known',
        maximumRecordingBytes: 100,
      ),
      throwsA(
        isA<QuranDownloadAuthorizationException>().having(
          (error) => error.oversized,
          'oversized',
          isTrue,
        ),
      ),
    );
  });

  test('cancellation prevents every new transfer', () {
    final value = authorization()..cancel();
    expect(value.snapshot.cancelled, isTrue);
    expect(
      () => value.authorizeRecording(
        recordingIdentity: 'after-cancel',
        maximumRecordingBytes: 20,
      ),
      throwsA(
        isA<QuranDownloadAuthorizationException>().having(
          (error) => error.cancelled,
          'cancelled',
          isTrue,
        ),
      ),
    );
  });
}
