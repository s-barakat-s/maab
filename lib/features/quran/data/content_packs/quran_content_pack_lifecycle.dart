import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

enum QuranContentPackPhase { downloading, verifying, preparing, installing }

enum QuranContentPackFailure {
  download,
  identity,
  preparation,
  validation,
  storage,
}

/// Static identity and provenance; installation and progress are separate.
final class QuranContentPackSpec {
  const QuranContentPackSpec({
    required this.resourceId,
    required this.contentType,
    required this.languageCode,
    required this.title,
    required this.sourceName,
    required this.sourceVersion,
    required this.downloadUri,
    required this.downloadSizeBytes,
    required this.sourceSha256,
    required this.schemaVersion,
    this.sourceUri,
    this.license,
    this.attribution,
    this.numberingSystem,
    this.minAppVersion,
    this.revoked,
  });
  final String resourceId,
      contentType,
      languageCode,
      title,
      sourceName,
      sourceVersion;
  final Uri downloadUri;
  final int downloadSizeBytes, schemaVersion;
  final String sourceSha256;
  final Uri? sourceUri;
  final String? license, attribution, numberingSystem, minAppVersion;
  final bool? revoked;
}

Future<T> validateContentPack<T>(Future<T> Function() validate) async {
  try {
    return await validate();
  } catch (error, stack) {
    throw QuranContentPackException(
      QuranContentPackFailure.validation,
      error,
      stack,
    );
  }
}

final class QuranContentPackException implements Exception {
  const QuranContentPackException(this.kind, this.cause, this.stackTrace);
  final QuranContentPackFailure kind;
  final Object cause;
  final StackTrace stackTrace;
}

final class QuranContentPackPaths {
  QuranContentPackPaths(Directory root, String id)
    : active = Directory(
        p.join(root.path, id.replaceAll(RegExp('[^a-zA-Z0-9_-]'), '_')),
      ),
      staging = Directory(
        p.join(
          root.path,
          '.${id.replaceAll(RegExp('[^a-zA-Z0-9_-]'), '_')}.staging',
        ),
      ),
      backup = Directory(
        p.join(
          root.path,
          '.${id.replaceAll(RegExp('[^a-zA-Z0-9_-]'), '_')}.backup',
        ),
      );
  final Directory active;
  final Directory staging;
  final Directory backup;

  Future<void> recover() async {
    if (!await active.exists() && await backup.exists()) {
      await backup.rename(active.path);
    } else if (await active.exists() && await backup.exists()) {
      await backup.delete(recursive: true);
    }
  }

  Future<void> activate() async {
    if (await backup.exists()) await backup.delete(recursive: true);
    if (await active.exists()) await active.rename(backup.path);
    try {
      await staging.rename(active.path);
    } catch (_) {
      if (!await active.exists() && await backup.exists()) {
        await backup.rename(active.path);
      }
      rethrow;
    }
    if (await backup.exists()) await backup.delete(recursive: true);
  }

  Future<void> remove() async {
    for (final dir in [staging, backup, active]) {
      if (await dir.exists()) await dir.delete(recursive: true);
    }
  }
}

Future<String> contentPackChecksum(File file) async =>
    (await file.openRead().transform(sha256).first).toString();

/// Coordinates filesystem lifecycle; callers retain content-specific validation.
Future<T> installQuranContentPack<T>({
  required QuranContentPackPaths paths,
  required String filename,
  required QuranContentPackSpec spec,
  required Future<void> Function(File) download,
  required Future<T> Function(File, Directory) prepare,
  void Function(QuranContentPackPhase)? onPhase,
}) async {
  var failure = QuranContentPackFailure.storage;
  try {
    await paths.recover();
    if (await paths.staging.exists()) {
      await paths.staging.delete(recursive: true);
    }
    await paths.staging.create(recursive: true);
    final file = File(p.join(paths.staging.path, filename));
    failure = QuranContentPackFailure.download;
    onPhase?.call(QuranContentPackPhase.downloading);
    await download(file);
    failure = QuranContentPackFailure.identity;
    onPhase?.call(QuranContentPackPhase.verifying);
    if (await file.length() != spec.downloadSizeBytes ||
        await contentPackChecksum(file) != spec.sourceSha256) {
      throw const FormatException('Content pack size or SHA-256 mismatch');
    }
    failure = QuranContentPackFailure.preparation;
    onPhase?.call(QuranContentPackPhase.preparing);
    final result = await prepare(file, paths.staging);
    failure = QuranContentPackFailure.storage;
    onPhase?.call(QuranContentPackPhase.installing);
    await paths.activate();
    return result;
  } on QuranContentPackException {
    rethrow;
  } catch (error, stack) {
    throw QuranContentPackException(failure, error, stack);
  } finally {
    if (await paths.staging.exists()) {
      await paths.staging.delete(recursive: true);
    }
    await paths.recover();
  }
}
