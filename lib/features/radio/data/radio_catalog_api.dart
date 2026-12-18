import 'dart:convert';
import 'dart:io' hide BytesBuilder;
import 'dart:typed_data';

/// Thrown when a catalog refresh request cannot be completed.
class RadioCatalogApiException implements Exception {
  const RadioCatalogApiException(this.reason);

  final String reason;

  @override
  String toString() => 'RadioCatalogApiException: $reason';
}

/// The outcome of one bounded catalog request.
class RadioCatalogApiResponse {
  const RadioCatalogApiResponse({
    required this.statusCode,
    this.body,
    this.etag,
  });

  /// The HTTP status of the response.
  final int statusCode;

  /// The raw JSON body. Null for HTTP 304 responses.
  final String? body;

  /// The provider ETag reported with the response, when present.
  final String? etag;

  bool get isNotModified => statusCode == HttpStatus.notModified;
}

/// Bounded `dart:io` GET client for the fixed approved MP3Quran V4 radios
/// endpoint.
///
/// The client sends no authentication, follows no redirects, never retries
/// automatically, and enforces both a total request deadline (including
/// body reading) and a maximum response size. TLS certificate verification
/// stays at the platform default.
class RadioCatalogApi {
  const RadioCatalogApi({
    this.deadline = const Duration(seconds: 15),
    this.maximumResponseBytes = 1024 * 1024,
  });

  /// The single approved production endpoint.
  static final Uri approvedEndpoint = Uri(
    scheme: 'https',
    host: 'api.mp3quran.net',
    path: '/v4/radios',
    queryParameters: {'all': 'true', 'locale': 'ar'},
  );

  /// Total request deadline, including body reading.
  final Duration deadline;

  /// Maximum accepted response size in bytes.
  final int maximumResponseBytes;

  /// Fetches the catalog with GET.
  ///
  /// When [ifNoneMatch] is non-empty it is sent as `If-None-Match`; an
  /// unchanged provider cache answers HTTP 304 and this method returns a
  /// response without a body. Any status other than 200 or 304 throws
  /// [RadioCatalogApiException].
  Future<RadioCatalogApiResponse> fetch({String? ifNoneMatch}) async {
    final stopwatch = Stopwatch()..start();
    final client = HttpClient()..connectionTimeout = deadline;
    try {
      final request = await client
          .getUrl(approvedEndpoint)
          .timeout(_remaining(stopwatch));
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final savedEtag = ifNoneMatch?.trim() ?? '';
      if (savedEtag.isNotEmpty) {
        request.headers.set(HttpHeaders.ifNoneMatchHeader, savedEtag);
      }
      final response = await request
          .close()
          .timeout(_remaining(stopwatch));
      final status = response.statusCode;
      if (status == HttpStatus.notModified) {
        await response.drain<void>().timeout(_remaining(stopwatch));
        return RadioCatalogApiResponse(
          statusCode: status,
          etag: response.headers.value(HttpHeaders.etagHeader),
        );
      }
      if (status != HttpStatus.ok) {
        await response.drain<void>().timeout(_remaining(stopwatch));
        throw RadioCatalogApiException(
          'Catalog refresh failed with HTTP $status.',
        );
      }
      final body = await _readBody(response).timeout(_remaining(stopwatch));
      return RadioCatalogApiResponse(
        statusCode: status,
        body: body,
        etag: response.headers.value(HttpHeaders.etagHeader),
      );
    } on Object catch (error) {
      if (error is RadioCatalogApiException) rethrow;
      throw RadioCatalogApiException('Catalog request failed: $error');
    } finally {
      client.close(force: true);
    }
  }

  Duration _remaining(Stopwatch stopwatch) {
    final remaining = deadline - stopwatch.elapsed;
    if (remaining.isNegative || remaining == Duration.zero) {
      throw const RadioCatalogApiException(
        'Catalog request deadline was exhausted.',
      );
    }
    return remaining;
  }

  Future<String> _readBody(HttpClientResponse response) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response) {
      builder.add(chunk);
      if (builder.length > maximumResponseBytes) {
        throw RadioCatalogApiException(
          'Catalog response exceeds the $maximumResponseBytes byte limit.',
        );
      }
    }
    return utf8.decode(builder.takeBytes());
  }
}
