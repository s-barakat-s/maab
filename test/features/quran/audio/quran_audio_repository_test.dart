import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/quran/audio/data/quran_audio_repository.dart';
import 'package:tasbeh/features/quran/audio/domain/quran_audio_recording.dart';
import 'package:tasbeh/features/quran/audio/domain/quran_download_authorization.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';

void main() {
  late Directory temporary;
  late _FakeDownloader downloader;
  late QuranAudioRepository repository;

  const recording = QuranAudioRecording(
    ayahKey: AyahKey(2, 255),
    globalAyahNumber: 262,
  );

  setUp(() async {
    temporary = await Directory.systemTemp.createTemp('maab_quran_audio_');
    downloader = _FakeDownloader();
    repository = QuranAudioRepository(
      rootProvider: () async => temporary,
      downloader: downloader,
    );
  });

  tearDown(() async {
    if (await temporary.exists()) await temporary.delete(recursive: true);
  });

  test('source identity fixes provider edition bitrate and canonical Ayah', () {
    expect(recording.identity, 'islamic_network:ar.alafasy:128:2:255:262');
    expect(
      recording.sourceUri.toString(),
      'https://cdn.islamic.network/quran/audio/128/ar.alafasy/262.mp3',
    );
    expect(recording.globalAyahNumber, 262);
  });

  test(
    'production metadata parser aggregates seven exact HEAD lengths',
    () async {
      final transport = _FakeMetadataTransport([
        for (final bytes in const [
          146830,
          89988,
          74523,
          74941,
          107960,
          89988,
          212450,
        ])
          QuranAudioMetadataResponse(
            statusCode: HttpStatus.ok,
            contentLength: '$bytes',
          ),
      ]);
      final client = HttpQuranAudioDownloadClient(metadataTransport: transport);
      final sizes = await Future.wait([
        for (var global = 1; global <= 7; global++)
          client.probeSize(
            Uri.https(
              'cdn.islamic.network',
              '/quran/audio/128/ar.alafasy/$global.mp3',
            ),
            timeout: const Duration(seconds: 1),
            diagnosticRequestId: 'test-seven',
          ),
      ]);

      expect(sizes, everyElement(isNotNull));
      expect(
        sizes.whereType<int>().fold(0, (sum, bytes) => sum + bytes),
        796680,
      );
      expect(transport.uris, hasLength(7));
    },
  );

  test(
    'Dart IO metadata transport requests the identity representation',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final received = Completer<HttpHeaders>();
      server.listen((request) async {
        received.complete(request.headers);
        request.response.statusCode = HttpStatus.ok;
        request.response.headers.set(HttpHeaders.contentLengthHeader, '146830');
        await request.response.close();
      });

      final response = await const DartIoQuranAudioMetadataTransport().head(
        Uri.http('${server.address.host}:${server.port}', '/1.mp3'),
        timeout: const Duration(seconds: 1),
      );

      expect(
        (await received.future).value(HttpHeaders.acceptEncodingHeader),
        'identity',
      );
      expect(response.statusCode, HttpStatus.ok);
      expect(response.contentLength, '146830');
    },
  );

  test('production metadata parser follows trusted redirects', () async {
    final transport = _FakeMetadataTransport(const [
      QuranAudioMetadataResponse(
        statusCode: HttpStatus.temporaryRedirect,
        location: '/quran/audio/128/ar.alafasy/final.mp3',
      ),
      QuranAudioMetadataResponse(
        statusCode: HttpStatus.ok,
        contentLength: '146830',
      ),
    ]);
    final client = HttpQuranAudioDownloadClient(metadataTransport: transport);

    final size = await client.probeSize(
      Uri.https('cdn.islamic.network', '/quran/audio/128/ar.alafasy/1.mp3'),
      timeout: const Duration(seconds: 1),
      diagnosticRequestId: 'test-redirect',
    );

    expect(size, 146830);
    expect(transport.uris.last.path, endsWith('/final.mp3'));
  });

  test(
    'missing length, timeout, and network failure remain safe unknowns',
    () async {
      for (final outcome in <Object>[
        const QuranAudioMetadataResponse(statusCode: HttpStatus.ok),
        TimeoutException('metadata timeout'),
        const SocketException('offline'),
      ]) {
        final client = HttpQuranAudioDownloadClient(
          metadataTransport: _FakeMetadataTransport([outcome]),
        );
        expect(
          await client.probeSize(
            recording.sourceUri,
            timeout: const Duration(milliseconds: 10),
            diagnosticRequestId: 'test-unknown',
          ),
          isNull,
        );
      }
    },
  );

  for (final status in [HttpStatus.ok, HttpStatus.partialContent]) {
    test(
      'production HTTP $status downloads and validates a complete MP3',
      () async {
        final fixture = await _AudioHttpFixture.start(
          statusCode: status,
          bytes: _validMp3,
          contentRange: status == HttpStatus.partialContent
              ? 'bytes 0-${_validMp3.length - 1}/${_validMp3.length}'
              : null,
        );
        addTearDown(fixture.close);
        final localRepository = QuranAudioRepository(
          rootProvider: () async => temporary,
          sourceUriResolver: (_) => fixture.uri,
          downloader: HttpQuranAudioDownloadClient.test(
            trustedHost: fixture.server.address.host,
          ),
        );

        final cached = await localRepository.resolve(
          recording,
          authorization: _authorization(),
        );

        expect(cached.sizeBytes, _validMp3.length);
        expect(await File.fromUri(cached.fileUri).readAsBytes(), _validMp3);
        final headers = await fixture.receivedHeaders.future;
        expect(headers.value(HttpHeaders.acceptEncodingHeader), 'identity');
        expect(headers.value(HttpHeaders.rangeHeader), isNotNull);
      },
    );
  }

  test('failed HEAD does not block a later authorized valid GET', () async {
    final fixture = await _AudioHttpFixture.start(
      statusCode: HttpStatus.ok,
      bytes: _validMp3,
    );
    addTearDown(fixture.close);
    final httpClient = HttpQuranAudioDownloadClient.test(
      trustedHost: fixture.server.address.host,
      metadataTransport: _FakeMetadataTransport(const [
        QuranAudioMetadataResponse(statusCode: HttpStatus.ok),
      ]),
    );
    final localRepository = QuranAudioRepository(
      rootProvider: () async => temporary,
      sourceUriResolver: (_) => fixture.uri,
      downloader: httpClient,
    );

    expect(await localRepository.probeSize(recording), isNull);
    expect(
      await localRepository.resolve(recording, authorization: _authorization()),
      isA<CachedQuranAudioRecording>(),
    );
  });

  test('unknown-length full response is rejected as incomplete', () async {
    final fixture = await _AudioHttpFixture.start(
      statusCode: HttpStatus.ok,
      bytes: _validMp3,
      includeContentLength: false,
    );
    addTearDown(fixture.close);
    final localRepository = QuranAudioRepository(
      rootProvider: () async => temporary,
      sourceUriResolver: (_) => fixture.uri,
      downloader: HttpQuranAudioDownloadClient.test(
        trustedHost: fixture.server.address.host,
      ),
    );

    await expectLater(
      localRepository.resolve(recording, authorization: _authorization()),
      throwsA(
        isA<QuranAudioException>().having(
          (error) => error.kind,
          'kind',
          QuranAudioFailureKind.incomplete,
        ),
      ),
    );
    expect(await localRepository.openCached(recording), isNull);
  });

  test('partial 206 response cannot be promoted as a complete MP3', () async {
    final partial = _validMp3.sublist(0, 1024);
    final fixture = await _AudioHttpFixture.start(
      statusCode: HttpStatus.partialContent,
      bytes: partial,
      contentRange: 'bytes 0-1023/${_validMp3.length}',
    );
    addTearDown(fixture.close);
    final localRepository = QuranAudioRepository(
      rootProvider: () async => temporary,
      sourceUriResolver: (_) => fixture.uri,
      downloader: HttpQuranAudioDownloadClient.test(
        trustedHost: fixture.server.address.host,
      ),
    );

    await expectLater(
      localRepository.resolve(recording, authorization: _authorization()),
      throwsA(
        isA<QuranAudioException>().having(
          (error) => error.kind,
          'kind',
          QuranAudioFailureKind.incomplete,
        ),
      ),
    );
    expect(await localRepository.openCached(recording), isNull);
  });

  test(
    'missing recording downloads once and persists verified metadata',
    () async {
      final cached = await repository.resolve(
        recording,
        authorization: _authorization(),
      );

      expect(downloader.calls, 1);
      expect(await File.fromUri(cached.fileUri).exists(), isTrue);
      expect(cached.sizeBytes, _validMp3.length);
      expect(
        File.fromUri(cached.fileUri).path,
        contains(
          '${Platform.pathSeparator}islamic_network${Platform.pathSeparator}'
          'ar.alafasy${Platform.pathSeparator}128${Platform.pathSeparator}'
          '2_255_262${Platform.pathSeparator}active${Platform.pathSeparator}',
        ),
      );
      final metadataFile = File(
        '${File.fromUri(cached.fileUri).parent.path}${Platform.pathSeparator}'
        'metadata.json',
      );
      final metadata = jsonDecode(await metadataFile.readAsString());
      expect(metadata['provider_id'], QuranAudioRecording.providerId);
      expect(metadata['edition_id'], QuranAudioRecording.editionId);
      expect(metadata['terms_url'], QuranAudioRecording.termsUri.toString());
      expect(metadata['checksum_scope'], 'local_cache_integrity_only');
      expect(metadata['sha256'], cached.sha256);
    },
  );

  test('verified cache hit works offline and skips network', () async {
    final first = await repository.resolve(
      recording,
      authorization: _authorization(),
    );
    final offline = QuranAudioRepository(
      rootProvider: () async => temporary,
      downloader: _FakeDownloader(error: const SocketException('offline')),
    );

    final cached = await offline.resolve(
      recording,
      authorization: _authorization(),
    );

    expect(cached.sha256, first.sha256);
    expect(File.fromUri(cached.fileUri).path, File.fromUri(first.fileUri).path);
  });

  test(
    'offline cache miss reports unavailable and creates no active file',
    () async {
      repository = QuranAudioRepository(
        rootProvider: () async => temporary,
        downloader: _FakeDownloader(error: const SocketException('offline')),
      );

      await expectLater(
        repository.resolve(recording, authorization: _authorization()),
        throwsA(
          isA<QuranAudioException>().having(
            (error) => error.kind,
            'kind',
            QuranAudioFailureKind.unavailable,
          ),
        ),
      );
      expect(await repository.openCached(recording), isNull);
    },
  );

  test('invalid response is rejected without a playable cache entry', () async {
    downloader.bytes =
        utf8.encode('<html>upstream error</html>') + List<int>.filled(1024, 0);

    await expectLater(
      repository.resolve(recording, authorization: _authorization()),
      throwsA(
        isA<QuranAudioException>().having(
          (error) => error.kind,
          'kind',
          QuranAudioFailureKind.invalidResponse,
        ),
      ),
    );
    expect(await repository.openCached(recording), isNull);
  });

  test('concurrent requests for one recording share one download', () async {
    downloader.gate = Completer<void>();

    final authorization = _authorization();
    final first = repository.resolve(recording, authorization: authorization);
    final second = repository.resolve(recording, authorization: authorization);
    for (var attempt = 0; attempt < 20 && downloader.calls == 0; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(downloader.calls, 1);
    downloader.gate!.complete();

    expect(await second, same(await first));
    expect(downloader.calls, 1);
  });

  test(
    'different consent requests still share one recording download',
    () async {
      downloader.gate = Completer<void>();
      final first = repository.resolve(
        recording,
        authorization: _authorization(requestId: 'first'),
      );
      final second = repository.resolve(
        recording,
        authorization: _authorization(requestId: 'second'),
      );
      for (var attempt = 0; attempt < 20 && downloader.calls == 0; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(downloader.calls, 1);
      downloader.gate!.complete();
      expect((await first).sha256, (await second).sha256);
      expect(downloader.calls, 1);
    },
  );

  test('inventory counts only verified files and exact bytes', () async {
    const second = QuranAudioRecording(
      ayahKey: AyahKey(2, 256),
      globalAyahNumber: 263,
    );
    await repository.resolve(recording, authorization: _authorization());
    await repository.resolve(second, authorization: _authorization());
    var inventory = await repository.listVerifiedCached();
    expect(inventory, hasLength(2));
    expect(
      inventory.fold<int>(0, (sum, item) => sum + item.sizeBytes),
      _validMp3.length * 2,
    );

    await File.fromUri(inventory.first.fileUri).writeAsBytes(<int>[
      0x49,
      0x44,
      0x33,
      ...List<int>.filled(600, 1),
    ], flush: true);
    inventory = await repository.listVerifiedCached();
    expect(inventory, hasLength(1));
    expect(inventory.single.recording.ayahKey, second.ayahKey);
  });

  test('Surah removal is scoped and active playback is protected', () async {
    const otherSurah = QuranAudioRecording(
      ayahKey: AyahKey(1, 1),
      globalAyahNumber: 1,
    );
    await repository.resolve(recording, authorization: _authorization());
    await repository.resolve(otherSurah, authorization: _authorization());

    await expectLater(
      repository.removeSurahCache(2, protectedAyahs: {const AyahKey(2, 255)}),
      throwsA(isA<QuranAudioCacheBusyException>()),
    );
    expect(await repository.openCached(recording), isNotNull);

    await repository.removeSurahCache(2);
    expect(await repository.openCached(recording), isNull);
    expect(await repository.openCached(otherSurah), isNotNull);
    await repository.clearCache();
    expect(await repository.openCached(otherSurah), isNull);
  });

  test('failed refresh cannot replace an existing verified cache', () async {
    final valid = await repository.resolve(
      recording,
      authorization: _authorization(),
    );
    final audio = File.fromUri(valid.fileUri);
    final original = await audio.readAsBytes();
    final failing = QuranAudioRepository(
      rootProvider: () async => temporary,
      downloader: _FakeDownloader(error: const SocketException('offline')),
    );

    final cached = await failing.resolve(
      recording,
      authorization: _authorization(),
    );

    expect(await File.fromUri(cached.fileUri).readAsBytes(), original);
  });
}

final _validMp3 = <int>[0x49, 0x44, 0x33, ...List<int>.filled(2045, 0)];

QuranDownloadAuthorization _authorization({
  String requestId = 'repository-test',
}) => QuranDownloadAuthorization(
  requestId: requestId,
  start: const AyahKey(2, 255),
  end: const AyahKey(2, 255),
);

final class _FakeDownloader implements QuranAudioDownloadClient {
  _FakeDownloader({this.error});

  final Object? error;
  List<int> bytes = _validMp3;
  Completer<void>? gate;
  int calls = 0;

  @override
  Future<int?> probeSize(
    Uri uri, {
    required Duration timeout,
    String? diagnosticRequestId,
  }) async => bytes.length;

  @override
  Future<void> download(
    Uri uri,
    File destination, {
    required Duration timeout,
    required int maximumBytes,
    required String recordingIdentity,
    required QuranDownloadAuthorization authorization,
  }) async {
    calls++;
    await gate?.future;
    if (error case final value?) throw value;
    final lease = authorization.authorizeRecording(
      recordingIdentity: recordingIdentity,
      maximumRecordingBytes: maximumBytes,
    );
    try {
      lease.recordTransferred(bytes.length);
      await destination.writeAsBytes(bytes, flush: true);
    } finally {
      lease.close();
    }
  }
}

final class _FakeMetadataTransport implements QuranAudioMetadataTransport {
  _FakeMetadataTransport(this.outcomes);

  final List<Object> outcomes;
  final List<Uri> uris = [];
  var _index = 0;

  @override
  Future<QuranAudioMetadataResponse> head(
    Uri uri, {
    required Duration timeout,
  }) async {
    uris.add(uri);
    final outcome = outcomes[_index++];
    if (outcome is QuranAudioMetadataResponse) return outcome;
    throw outcome;
  }
}

final class _AudioHttpFixture {
  _AudioHttpFixture._(this.server, this.receivedHeaders);

  final HttpServer server;
  final Completer<HttpHeaders> receivedHeaders;

  Uri get uri =>
      Uri.http('${server.address.host}:${server.port}', '/audio.mp3');

  static Future<_AudioHttpFixture> start({
    required int statusCode,
    required List<int> bytes,
    String? contentRange,
    bool includeContentLength = true,
  }) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final headers = Completer<HttpHeaders>();
    server.listen((request) async {
      if (!headers.isCompleted) headers.complete(request.headers);
      request.response.statusCode = statusCode;
      request.response.headers.contentType = ContentType('audio', 'mpeg');
      if (includeContentLength) {
        request.response.contentLength = bytes.length;
      } else {
        request.response.headers.chunkedTransferEncoding = true;
      }
      if (contentRange != null) {
        request.response.headers.set(
          HttpHeaders.contentRangeHeader,
          contentRange,
        );
      }
      request.response.add(bytes);
      await request.response.close();
    });
    return _AudioHttpFixture._(server, headers);
  }

  Future<void> close() => server.close(force: true);
}
