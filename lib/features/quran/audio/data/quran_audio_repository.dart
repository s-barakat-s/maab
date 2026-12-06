import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:tasbeh/features/quran/audio/domain/quran_download_authorization.dart';
import 'package:tasbeh/features/quran/audio/domain/quran_audio_recording.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';

typedef QuranAudioRootProvider = Future<Directory> Function();
typedef QuranAudioSourceUriResolver =
    Uri Function(QuranAudioRecording recording);

abstract interface class QuranAudioDownloadClient {
  Future<int?> probeSize(
    Uri uri, {
    required Duration timeout,
    String? diagnosticRequestId,
  });

  Future<void> download(
    Uri uri,
    File destination, {
    required Duration timeout,
    required int maximumBytes,
    required String recordingIdentity,
    required QuranDownloadAuthorization authorization,
  });
}

@immutable
final class QuranAudioMetadataResponse {
  const QuranAudioMetadataResponse({
    required this.statusCode,
    this.contentLength,
    this.location,
  });

  final int statusCode;
  final String? contentLength;
  final String? location;
}

abstract interface class QuranAudioMetadataTransport {
  Future<QuranAudioMetadataResponse> head(Uri uri, {required Duration timeout});
}

final class DartIoQuranAudioMetadataTransport
    implements QuranAudioMetadataTransport {
  const DartIoQuranAudioMetadataTransport();

  @override
  Future<QuranAudioMetadataResponse> head(
    Uri uri, {
    required Duration timeout,
  }) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.openUrl('HEAD', uri).timeout(timeout);
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptHeader, 'audio/mpeg');
      // Dart advertises gzip automatically. This provider then returns a
      // content-encoded HEAD response without Content-Length, so metadata
      // probing must explicitly request the stored representation.
      request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      final response = await request.close().timeout(timeout);
      final result = QuranAudioMetadataResponse(
        statusCode: response.statusCode,
        contentLength: response.headers.value(HttpHeaders.contentLengthHeader),
        location: response.headers.value(HttpHeaders.locationHeader),
      );
      await response.drain<void>().timeout(timeout);
      return result;
    } finally {
      client.close(force: true);
    }
  }
}

final class HttpQuranAudioDownloadClient implements QuranAudioDownloadClient {
  const HttpQuranAudioDownloadClient({
    QuranAudioMetadataTransport metadataTransport =
        const DartIoQuranAudioMetadataTransport(),
  }) : _metadataTransport = metadataTransport,
       _trustedHost = 'cdn.islamic.network',
       _trustedScheme = 'https';

  @visibleForTesting
  const HttpQuranAudioDownloadClient.test({
    required String trustedHost,
    QuranAudioMetadataTransport metadataTransport =
        const DartIoQuranAudioMetadataTransport(),
  }) : _metadataTransport = metadataTransport,
       _trustedHost = trustedHost,
       _trustedScheme = 'http';

  static const _maximumRedirects = 3;
  final QuranAudioMetadataTransport _metadataTransport;
  final String _trustedHost;
  final String _trustedScheme;

  @override
  Future<int?> probeSize(
    Uri uri, {
    required Duration timeout,
    String? diagnosticRequestId,
  }) async {
    try {
      var current = uri;
      for (var redirects = 0; redirects <= _maximumRedirects; redirects++) {
        _verifyTrustedUri(current);
        final response = await _metadataTransport.head(
          current,
          timeout: timeout,
        );
        if (_isRedirect(response.statusCode)) {
          final location = response.location;
          _debugMetadata(
            diagnosticRequestId,
            current,
            status: response.statusCode,
            outcome: location == null
                ? 'redirect_without_location'
                : 'redirect',
          );
          if (location == null || redirects == _maximumRedirects) return null;
          current = current.resolve(location);
          continue;
        }
        final rawLength = response.contentLength?.trim();
        final length =
            rawLength == null || !RegExp(r'^\d+$').hasMatch(rawLength)
            ? null
            : int.tryParse(rawLength);
        final valid =
            response.statusCode == HttpStatus.ok &&
            length != null &&
            length > 0;
        _debugMetadata(
          diagnosticRequestId,
          current,
          status: response.statusCode,
          bytes: valid ? length : null,
          outcome: response.statusCode != HttpStatus.ok
              ? 'http_status'
              : length == null
              ? 'missing_or_invalid_content_length'
              : length <= 0
              ? 'invalid_content_length'
              : 'sized',
        );
        return valid ? length : null;
      }
      return null;
    } on Object catch (error) {
      _debugMetadata(
        diagnosticRequestId,
        uri,
        outcome: _metadataFailureCategory(error),
      );
      return null;
    }
  }

  static String _metadataFailureCategory(Object error) => switch (error) {
    TimeoutException() => 'timeout',
    SocketException() => 'network',
    HandshakeException() => 'tls',
    HttpException() => 'http_exception',
    ArgumentError() => 'untrusted_uri',
    _ => 'unexpected',
  };

  static void _debugMetadata(
    String? requestId,
    Uri uri, {
    int? status,
    int? bytes,
    required String outcome,
  }) {
    if (!kDebugMode) return;
    debugPrint(
      jsonEncode({
        'event': 'quran_audio_metadata_head',
        'request_id': requestId ?? 'unassigned',
        'resource': uri.pathSegments.lastOrNull ?? 'unknown',
        'status': status,
        'content_length': bytes,
        'outcome': outcome,
      }),
    );
  }

  @override
  Future<void> download(
    Uri uri,
    File destination, {
    required Duration timeout,
    required int maximumBytes,
    required String recordingIdentity,
    required QuranDownloadAuthorization authorization,
  }) async {
    final before = authorization.snapshot;
    final lease = authorization.authorizeRecording(
      recordingIdentity: recordingIdentity,
      maximumRecordingBytes: maximumBytes,
    );
    _debugDownload(
      authorization.requestId,
      recordingIdentity,
      'authorized',
      fields: {
        'range_start': before.start.serialize(),
        'range_end': before.end.serialize(),
        'transferred_bytes': before.transferredBytes,
        'lease_bytes': lease.maximumBytes,
      },
    );
    final client = HttpClient()..connectionTimeout = timeout;
    IOSink? sink;
    try {
      await destination.parent.create(recursive: true);
      var current = uri;
      HttpClientResponse? response;
      for (var redirects = 0; redirects <= _maximumRedirects; redirects++) {
        _verifyTrustedUri(current);
        final request = await client.getUrl(current).timeout(timeout);
        request.followRedirects = false;
        request.headers.set(HttpHeaders.acceptHeader, 'audio/mpeg');
        // Range semantics apply to the stored MP3 bytes. Automatic gzip makes
        // this provider ignore Range and return a chunked 200 response, which
        // cannot be proven complete before cache promotion.
        request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
        request.headers.set(
          HttpHeaders.rangeHeader,
          'bytes=0-${lease.maximumBytes - 1}',
        );
        _debugDownload(
          authorization.requestId,
          recordingIdentity,
          'request',
          fields: {'method': 'GET', 'range_end': lease.maximumBytes - 1},
        );
        response = await request.close().timeout(timeout);
        if (!_isRedirect(response.statusCode)) break;
        final location = response.headers.value(HttpHeaders.locationHeader);
        if (location == null || redirects == _maximumRedirects) {
          throw HttpException('Unexpected Quran audio redirect', uri: current);
        }
        current = current.resolve(location);
        _verifyTrustedUri(current);
        response = null;
      }
      if (response == null ||
          (response.statusCode != HttpStatus.ok &&
              response.statusCode != HttpStatus.partialContent)) {
        throw HttpException(
          'Quran audio returned HTTP ${response?.statusCode}',
          uri: current,
        );
      }
      final contentType = response.headers.contentType?.mimeType.toLowerCase();
      final contentRange = response.headers.value(
        HttpHeaders.contentRangeHeader,
      );
      _debugDownload(
        authorization.requestId,
        recordingIdentity,
        'response',
        fields: {
          'status': response.statusCode,
          'content_length': response.contentLength,
          'content_range': contentRange,
        },
      );
      if (contentType != null &&
          (contentType.contains('html') ||
              contentType.contains('json') ||
              contentType.startsWith('text/'))) {
        throw const FormatException('Quran audio response is not MP3 content');
      }
      final expectedBytes = _expectedCompletePayloadBytes(
        statusCode: response.statusCode,
        contentLength: response.contentLength,
        contentRange: contentRange,
        maximumAuthorizedBytes: lease.maximumBytes,
      );
      sink = destination.openWrite(mode: FileMode.writeOnly);
      var received = 0;
      final stopwatch = Stopwatch()..start();
      await for (final chunk in response.timeout(timeout)) {
        received += chunk.length;
        if (chunk.length > lease.remainingBytes) {
          throw const QuranDownloadAuthorizationException.oversized();
        }
        if (received > maximumBytes || stopwatch.elapsed > timeout) {
          throw const FormatException('Quran audio download limit exceeded');
        }
        lease.recordTransferred(chunk.length);
        sink.add(chunk);
      }
      await sink.flush();
      await sink.close();
      sink = null;
      if (received != expectedBytes) {
        throw _IncompleteQuranAudioException(
          'Expected $expectedBytes bytes but received $received',
        );
      }
      _debugDownload(
        authorization.requestId,
        recordingIdentity,
        'complete',
        fields: {'received_bytes': received, 'expected_bytes': expectedBytes},
      );
    } on Object catch (error, stackTrace) {
      _debugDownload(
        authorization.requestId,
        recordingIdentity,
        'failed',
        fields: {'category': _downloadFailureCategory(error)},
        error: error,
        stackTrace: stackTrace,
      );
      rethrow;
    } finally {
      await sink?.close();
      client.close(force: true);
      lease.close();
    }
  }

  static int _expectedCompletePayloadBytes({
    required int statusCode,
    required int contentLength,
    required String? contentRange,
    required int maximumAuthorizedBytes,
  }) {
    if (statusCode == HttpStatus.ok) {
      if (contentLength <= 0) {
        throw const _IncompleteQuranAudioException(
          'Full response has no trustworthy Content-Length',
        );
      }
      if (contentLength > maximumAuthorizedBytes) {
        throw const QuranDownloadAuthorizationException.oversized();
      }
      return contentLength;
    }
    final match = contentRange == null
        ? null
        : RegExp(r'^bytes (\d+)-(\d+)/(\d+)$').firstMatch(contentRange);
    if (match == null) {
      throw const _IncompleteQuranAudioException(
        'Partial response has no valid Content-Range',
      );
    }
    final start = int.parse(match.group(1)!);
    final end = int.parse(match.group(2)!);
    final total = int.parse(match.group(3)!);
    final rangeLength = end - start + 1;
    if (start != 0 || end < start || end + 1 != total) {
      throw const _IncompleteQuranAudioException(
        'Partial response does not contain the complete recording',
      );
    }
    if (contentLength != rangeLength || total != rangeLength) {
      throw const _IncompleteQuranAudioException(
        'Partial response byte counts are inconsistent',
      );
    }
    if (total > maximumAuthorizedBytes) {
      throw const QuranDownloadAuthorizationException.oversized();
    }
    return total;
  }

  static String _downloadFailureCategory(Object error) => switch (error) {
    QuranDownloadAuthorizationException(cancelled: true) => 'cancelled',
    QuranDownloadAuthorizationException() => 'recording_oversized',
    _IncompleteQuranAudioException() => 'incomplete',
    TimeoutException() => 'timeout',
    SocketException() => 'network',
    HandshakeException() => 'tls',
    HttpException() => 'http',
    FormatException() => 'invalid_response',
    _ => 'unexpected',
  };

  static void _debugDownload(
    String requestId,
    String recordingIdentity,
    String stage, {
    Map<String, Object?> fields = const {},
    Object? error,
    StackTrace? stackTrace,
  }) {
    if (!kDebugMode) return;
    debugPrint(
      jsonEncode({
        'event': 'quran_audio_download',
        'request_id': requestId,
        'recording': recordingIdentity,
        'stage': stage,
        ...fields,
      }),
    );
    if (error != null) {
      debugPrint('quran_audio_download_error: ${error.runtimeType}');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  void _verifyTrustedUri(Uri uri) {
    if (uri.scheme != _trustedScheme || uri.host != _trustedHost) {
      throw ArgumentError.value(uri, 'uri', 'Untrusted Quran audio source');
    }
  }

  static bool _isRedirect(int status) =>
      status == HttpStatus.movedPermanently ||
      status == HttpStatus.found ||
      status == HttpStatus.seeOther ||
      status == HttpStatus.temporaryRedirect ||
      status == HttpStatus.permanentRedirect;
}

final class _IncompleteQuranAudioException implements Exception {
  const _IncompleteQuranAudioException(this.message);
  final String message;
}

enum QuranAudioFailureKind {
  unavailable,
  request,
  incomplete,
  invalidResponse,
  storage,
}

final class QuranAudioException implements Exception {
  const QuranAudioException(this.kind, this.message, [this.cause]);

  final QuranAudioFailureKind kind;
  final String message;
  final Object? cause;

  String get userMessage => switch (kind) {
    QuranAudioFailureKind.unavailable =>
      'التلاوة غير متاحة دون اتصال. اتصل بالإنترنت وحاول مرة أخرى.',
    QuranAudioFailureKind.request =>
      'تعذر طلب ملف التلاوة من الخادم. حاول مرة أخرى.',
    QuranAudioFailureKind.incomplete =>
      'لم يكتمل تنزيل ملف التلاوة. حاول مرة أخرى.',
    QuranAudioFailureKind.invalidResponse =>
      'تعذر التحقق من ملف التلاوة. حاول مرة أخرى لاحقًا.',
    QuranAudioFailureKind.storage =>
      'تعذر حفظ التلاوة على الجهاز. تحقق من مساحة التخزين.',
  };

  @override
  String toString() => 'QuranAudioException($kind, $message)';
}

final class QuranAudioRepository {
  QuranAudioRepository({
    QuranAudioRootProvider? rootProvider,
    QuranAudioSourceUriResolver? sourceUriResolver,
    QuranAudioDownloadClient downloader = const HttpQuranAudioDownloadClient(),
    this.downloadTimeout = const Duration(seconds: 30),
    this.maximumBytes = 16 * 1024 * 1024,
    this.minimumBytes = 512,
  }) : _rootProvider = rootProvider ?? _defaultRoot,
       _sourceUriResolver = sourceUriResolver ?? _defaultSourceUri,
       _downloader = downloader;

  final QuranAudioRootProvider _rootProvider;
  final QuranAudioSourceUriResolver _sourceUriResolver;
  final QuranAudioDownloadClient _downloader;
  final Duration downloadTimeout;
  final int maximumBytes;
  final int minimumBytes;
  final Map<String, Future<CachedQuranAudioRecording>> _pending = {};

  static Future<Directory> _defaultRoot() async => Directory(
    p.join((await getApplicationSupportDirectory()).path, 'quran_audio'),
  );

  static Uri _defaultSourceUri(QuranAudioRecording recording) =>
      recording.sourceUri;

  Future<int?> probeSize(
    QuranAudioRecording recording, {
    String? diagnosticRequestId,
  }) => _downloader.probeSize(
    _sourceUriResolver(recording),
    timeout: downloadTimeout,
    diagnosticRequestId: diagnosticRequestId,
  );

  Future<CachedQuranAudioRecording> resolve(
    QuranAudioRecording recording, {
    required QuranDownloadAuthorization authorization,
  }) {
    // One recording has one filesystem destination. Sharing the operation by
    // canonical identity prevents two independently-authorized callers from
    // racing to download and promote the same MP3.
    final operationKey = recording.identity;
    final pending = _pending[operationKey];
    if (pending != null) return pending;
    late final Future<CachedQuranAudioRecording> operation;
    operation = _resolve(recording, authorization).whenComplete(() {
      if (identical(_pending[operationKey], operation)) {
        _pending.remove(operationKey);
      }
    });
    _pending[operationKey] = operation;
    return operation;
  }

  Future<CachedQuranAudioRecording> _resolve(
    QuranAudioRecording recording,
    QuranDownloadAuthorization authorization,
  ) async {
    final resourceRoot = await _resourceRoot(recording);
    final active = Directory(p.join(resourceRoot.path, 'active'));
    final cached = await _readVerified(active, recording);
    if (cached != null) {
      _debugRepository(authorization.requestId, recording, 'cache_hit');
      return cached;
    }
    _debugRepository(authorization.requestId, recording, 'cache_miss');

    await resourceRoot.create(recursive: true);
    await _removeStagingDirectories(resourceRoot);
    final suffix = DateTime.now().microsecondsSinceEpoch;
    final staging = Directory(p.join(resourceRoot.path, '.staging-$suffix'));
    final audio = File(p.join(staging.path, 'audio.mp3'));
    try {
      await staging.create(recursive: true);
      await _downloader.download(
        _sourceUriResolver(recording),
        audio,
        timeout: downloadTimeout,
        maximumBytes: maximumBytes,
        recordingIdentity: recording.identity,
        authorization: authorization,
      );
      _debugRepository(
        authorization.requestId,
        recording,
        'downloaded',
        fields: {'staging_bytes': await audio.length()},
      );
      final verification = await _verifyAudio(audio);
      _debugRepository(
        authorization.requestId,
        recording,
        'validated',
        fields: {'size_bytes': verification.sizeBytes},
      );
      final metadata = _QuranAudioCacheMetadata(
        recording: recording,
        sha256: verification.sha256,
        sizeBytes: verification.sizeBytes,
        verifiedAtUtc: DateTime.now().toUtc(),
      );
      await File(
        p.join(staging.path, 'metadata.json'),
      ).writeAsString(jsonEncode(metadata.toJson()), flush: true);
      await _promote(staging, active);
      _debugRepository(authorization.requestId, recording, 'cache_promoted');
      return CachedQuranAudioRecording(
        recording: recording,
        fileUri: File(p.join(active.path, 'audio.mp3')).uri,
        sha256: verification.sha256,
        sizeBytes: verification.sizeBytes,
      );
    } on QuranAudioException {
      rethrow;
    } on QuranDownloadAuthorizationException {
      rethrow;
    } on _IncompleteQuranAudioException catch (error) {
      throw QuranAudioException(
        QuranAudioFailureKind.incomplete,
        'Quran audio download was incomplete',
        error,
      );
    } on FileSystemException catch (error) {
      throw QuranAudioException(
        QuranAudioFailureKind.storage,
        'Unable to persist Quran audio',
        error,
      );
    } on FormatException catch (error) {
      throw QuranAudioException(
        QuranAudioFailureKind.invalidResponse,
        'Downloaded Quran audio failed validation',
        error,
      );
    } on SocketException catch (error) {
      throw QuranAudioException(
        QuranAudioFailureKind.unavailable,
        'Quran audio network is unavailable',
        error,
      );
    } on TimeoutException catch (error) {
      throw QuranAudioException(
        QuranAudioFailureKind.request,
        'Quran audio request timed out',
        error,
      );
    } on HandshakeException catch (error) {
      throw QuranAudioException(
        QuranAudioFailureKind.request,
        'Quran audio TLS request failed',
        error,
      );
    } on HttpException catch (error) {
      throw QuranAudioException(
        QuranAudioFailureKind.request,
        'Quran audio HTTP request failed',
        error,
      );
    } on Object catch (error) {
      throw QuranAudioException(
        QuranAudioFailureKind.unavailable,
        'Unable to download Quran audio',
        error,
      );
    } finally {
      if (await staging.exists()) await staging.delete(recursive: true);
    }
  }

  static void _debugRepository(
    String requestId,
    QuranAudioRecording recording,
    String stage, {
    Map<String, Object?> fields = const {},
  }) {
    if (!kDebugMode) return;
    debugPrint(
      jsonEncode({
        'event': 'quran_audio_cache',
        'request_id': requestId,
        'ayah': recording.ayahKey.serialize(),
        'stage': stage,
        ...fields,
      }),
    );
  }

  Future<CachedQuranAudioRecording?> openCached(
    QuranAudioRecording recording,
  ) async {
    final root = await _resourceRoot(recording);
    return _readVerified(Directory(p.join(root.path, 'active')), recording);
  }

  Future<List<CachedQuranAudioRecording>> listVerifiedCached({
    QuranAudioReciter reciter = QuranAudioReciter.alafasy,
  }) async {
    final root = await _editionRoot(reciter);
    if (!await root.exists()) return const [];
    final cached = <CachedQuranAudioRecording>[];
    await for (final entity in root.list(followLinks: false)) {
      if (entity is! Directory) continue;
      final match = RegExp(
        r'^(\d+)_(\d+)_(\d+)$',
      ).firstMatch(p.basename(entity.path));
      if (match == null || !p.isWithin(root.path, entity.path)) continue;
      try {
        final surahNumber = int.parse(match.group(1)!);
        final ayahNumber = int.parse(match.group(2)!);
        final globalAyahNumber = int.parse(match.group(3)!);
        if (surahNumber < 1 ||
            surahNumber > 114 ||
            ayahNumber < 1 ||
            globalAyahNumber < 1 ||
            globalAyahNumber > 6236) {
          continue;
        }
        final recording = QuranAudioRecording(
          ayahKey: AyahKey(surahNumber, ayahNumber),
          globalAyahNumber: globalAyahNumber,
          reciter: reciter,
        );
        final verified = await _readVerified(
          Directory(p.join(entity.path, 'active')),
          recording,
        );
        if (verified != null) cached.add(verified);
      } on Object {
        // A malformed or stale cache directory is not a verified recording.
        // Leave it untouched and keep inventory loading resilient.
      }
    }
    cached.sort(
      (left, right) =>
          left.recording.ayahKey.compareTo(right.recording.ayahKey),
    );
    return List.unmodifiable(cached);
  }

  Future<void> removeSurahCache(
    int surahNumber, {
    Set<AyahKey> protectedAyahs = const {},
    QuranAudioReciter reciter = QuranAudioReciter.alafasy,
  }) async {
    if (surahNumber < 1 || surahNumber > 114) {
      throw ArgumentError.value(surahNumber, 'surahNumber');
    }
    if (protectedAyahs.any((key) => key.surahNumber == surahNumber) ||
        _pending.keys.any(
          (identity) => _identityIsInSurah(identity, surahNumber),
        )) {
      throw const QuranAudioCacheBusyException();
    }
    final root = await _editionRoot(reciter);
    if (!await root.exists()) return;
    await for (final entity in root.list(followLinks: false)) {
      if (entity is Directory &&
          p.isWithin(root.path, entity.path) &&
          p.basename(entity.path).startsWith('${surahNumber}_')) {
        await entity.delete(recursive: true);
      }
    }
  }

  Future<void> clearCache({
    Set<AyahKey> protectedAyahs = const {},
    QuranAudioReciter reciter = QuranAudioReciter.alafasy,
  }) async {
    if (protectedAyahs.isNotEmpty || _pending.isNotEmpty) {
      throw const QuranAudioCacheBusyException();
    }
    final root = await _editionRoot(reciter);
    if (await root.exists()) await root.delete(recursive: true);
  }

  bool _identityIsInSurah(String identity, int surahNumber) =>
      identity.contains(':$surahNumber:');

  Future<Directory> _editionRoot(QuranAudioReciter reciter) async {
    final root = await _rootProvider();
    return Directory(
      p.join(
        root.path,
        QuranAudioReciter.providerId,
        reciter.editionId,
        '${QuranAudioReciter.bitrateKbps}',
      ),
    );
  }

  Future<Directory> _resourceRoot(QuranAudioRecording recording) async {
    final root = await _rootProvider();
    return Directory(
      p.join(
        root.path,
        QuranAudioReciter.providerId,
        recording.reciter.editionId,
        '${QuranAudioReciter.bitrateKbps}',
        '${recording.ayahKey.surahNumber}_${recording.ayahKey.ayahNumber}_'
            '${recording.globalAyahNumber}',
      ),
    );
  }

  Future<CachedQuranAudioRecording?> _readVerified(
    Directory active,
    QuranAudioRecording recording,
  ) async {
    final audio = File(p.join(active.path, 'audio.mp3'));
    final metadataFile = File(p.join(active.path, 'metadata.json'));
    if (!await audio.exists() || !await metadataFile.exists()) return null;
    try {
      final metadata = _QuranAudioCacheMetadata.fromJson(
        jsonDecode(await metadataFile.readAsString()) as Map<String, dynamic>,
      );
      if (!metadata.matches(recording)) return null;
      final verification = await _verifyAudio(audio);
      if (verification.sizeBytes != metadata.sizeBytes ||
          verification.sha256 != metadata.sha256) {
        return null;
      }
      return CachedQuranAudioRecording(
        recording: recording,
        fileUri: audio.uri,
        sha256: verification.sha256,
        sizeBytes: verification.sizeBytes,
      );
    } on Object {
      return null;
    }
  }

  Future<_AudioVerification> _verifyAudio(File file) async {
    final size = await file.length();
    if (size < minimumBytes || size > maximumBytes) {
      throw const FormatException('Implausible Quran MP3 size');
    }
    final prefix = await file
        .openRead(0, 3)
        .fold<List<int>>(<int>[], (bytes, chunk) => bytes..addAll(chunk));
    final hasId3 =
        prefix.length >= 3 &&
        prefix[0] == 0x49 &&
        prefix[1] == 0x44 &&
        prefix[2] == 0x33;
    final hasFrameSync =
        prefix.length >= 2 && prefix[0] == 0xff && (prefix[1] & 0xe0) == 0xe0;
    if (!hasId3 && !hasFrameSync) {
      throw const FormatException('Quran audio is not plausible MP3 data');
    }
    final checksum = await sha256.bind(file.openRead()).first;
    return _AudioVerification(checksum.toString(), size);
  }

  Future<void> _promote(Directory staging, Directory active) async {
    final backup = Directory('${active.path}.backup');
    if (await backup.exists()) await backup.delete(recursive: true);
    var backedUp = false;
    try {
      if (await active.exists()) {
        await active.rename(backup.path);
        backedUp = true;
      }
      await staging.rename(active.path);
      if (backedUp && await backup.exists()) {
        await backup.delete(recursive: true);
      }
    } catch (_) {
      if (!await active.exists() && backedUp && await backup.exists()) {
        await backup.rename(active.path);
      }
      rethrow;
    }
  }

  Future<void> _removeStagingDirectories(Directory root) async {
    if (!await root.exists()) return;
    await for (final entity in root.list()) {
      if (entity is Directory &&
          p.basename(entity.path).startsWith('.staging-')) {
        await entity.delete(recursive: true);
      }
    }
  }
}

final class QuranAudioCacheBusyException implements Exception {
  const QuranAudioCacheBusyException();

  String get userMessage =>
      'لا يمكن حذف التلاوة المستخدمة أو الجاري تنزيلها الآن.';
}

final class _AudioVerification {
  const _AudioVerification(this.sha256, this.sizeBytes);

  final String sha256;
  final int sizeBytes;
}

final class _QuranAudioCacheMetadata {
  const _QuranAudioCacheMetadata({
    required this.recording,
    required this.sha256,
    required this.sizeBytes,
    required this.verifiedAtUtc,
  });

  final QuranAudioRecording recording;
  final String sha256;
  final int sizeBytes;
  final DateTime verifiedAtUtc;

  Map<String, Object> toJson() => {
    'schema_version': 1,
    'provider_id': QuranAudioRecording.providerId,
    'provider_name': QuranAudioRecording.providerName,
    'edition_id': recording.reciter.editionId,
    'reciter_name_arabic': recording.reciter.nameArabic,
    'bitrate_kbps': QuranAudioRecording.bitrateKbps,
    'surah_number': recording.ayahKey.surahNumber,
    'ayah_number': recording.ayahKey.ayahNumber,
    'global_ayah_number': recording.globalAyahNumber,
    'source_url': recording.sourceUri.toString(),
    'terms_url': QuranAudioRecording.termsUri.toString(),
    'sha256': sha256,
    'checksum_scope': 'local_cache_integrity_only',
    'size_bytes': sizeBytes,
    'verified_at_utc': verifiedAtUtc.toIso8601String(),
  };

  factory _QuranAudioCacheMetadata.fromJson(Map<String, dynamic> json) {
    if (json['schema_version'] != 1) {
      throw const FormatException('Unsupported Quran audio metadata schema');
    }
    if (json['provider_id'] != QuranAudioRecording.providerId ||
        json['provider_name'] != QuranAudioRecording.providerName ||
        json['bitrate_kbps'] != QuranAudioRecording.bitrateKbps ||
        json['terms_url'] != QuranAudioRecording.termsUri.toString() ||
        json['checksum_scope'] != 'local_cache_integrity_only') {
      throw const FormatException('Quran audio cache identity mismatch');
    }
    final reciter = QuranAudioReciter.fromEditionId(
      json['edition_id'] as String?,
    );
    if (reciter.editionId != json['edition_id']) {
      throw const FormatException('Unknown Quran audio reciter');
    }
    final recording = QuranAudioRecording(
      ayahKey: AyahKey(json['surah_number'] as int, json['ayah_number'] as int),
      globalAyahNumber: json['global_ayah_number'] as int,
      reciter: reciter,
    );
    if (json['source_url'] != recording.sourceUri.toString()) {
      throw const FormatException('Quran audio source URL mismatch');
    }
    final checksum = json['sha256'] as String;
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(checksum)) {
      throw const FormatException('Invalid Quran audio checksum');
    }
    return _QuranAudioCacheMetadata(
      recording: recording,
      sha256: checksum,
      sizeBytes: json['size_bytes'] as int,
      verifiedAtUtc: DateTime.parse(json['verified_at_utc'] as String).toUtc(),
    );
  }

  bool matches(QuranAudioRecording value) =>
      recording.identity == value.identity &&
      recording.sourceUri.toString() == value.sourceUri.toString();
}
