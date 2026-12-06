import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:tasbeh/features/quran/data/quran_core_database_verifier.dart';
import 'package:tasbeh/features/quran/data/sqflite_quran_repository.dart';
import 'package:tasbeh/features/quran/data/sqflite_quran_search_repository.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'package:tasbeh/features/quran/domain/search/quran_search.dart';

final class QuranCoreArtifact {
  const QuranCoreArtifact({
    required this.assetPath,
    required this.sha256Checksum,
    required this.contentVersion,
  });
  final String assetPath;
  final String sha256Checksum;
  final String contentVersion;
}

abstract interface class QuranCoreInstaller {
  Future<File> install(QuranCoreArtifact artifact);
}

final class QuranCoreAssetInstaller implements QuranCoreInstaller {
  const QuranCoreAssetInstaller({
    required this.assetBundle,
    required this.directory,
  });
  final AssetBundle assetBundle;
  final Directory directory;

  @override
  Future<File> install(QuranCoreArtifact artifact) async {
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(artifact.sha256Checksum)) {
      throw ArgumentError.value(artifact.sha256Checksum, 'sha256Checksum');
    }
    await directory.create(recursive: true);
    final safeVersion = artifact.contentVersion.replaceAll(
      RegExp('[^a-zA-Z0-9._-]'),
      '_',
    );
    final target = File(
      p.join(
        directory.path,
        'quran_core_${safeVersion}_${artifact.sha256Checksum.substring(0, 12)}.db',
      ),
    );
    if (await target.exists() &&
        await _checksum(target) == artifact.sha256Checksum) {
      return target;
    }

    final data = await assetBundle.load(artifact.assetPath);
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    if (sha256.convert(bytes).toString() != artifact.sha256Checksum) {
      throw const FormatException('Bundled Quran Core checksum mismatch');
    }
    final staging = File('${target.path}.staging');
    if (await staging.exists()) await staging.delete();
    await staging.writeAsBytes(bytes, flush: true);
    if (await _checksum(staging) != artifact.sha256Checksum) {
      await staging.delete();
      throw const FormatException('Staged Quran Core checksum mismatch');
    }
    if (await target.exists()) await target.delete();
    return staging.rename(target.path);
  }

  static Future<String> _checksum(File file) => file
      .openRead()
      .transform(sha256)
      .first
      .then((digest) => digest.toString());
}

final class QuranCoreStore {
  QuranCoreStore({required this.installer, DatabaseFactory? databaseFactory})
    : _databaseFactory = databaseFactory ?? databaseFactorySqflitePlugin;

  final QuranCoreInstaller installer;
  final DatabaseFactory _databaseFactory;
  Future<QuranRepository>? _initialization;
  Future<void>? _closing;
  Database? _database;

  QuranSearchRepository get searchRepository {
    final database = _database;
    if (database == null || !database.isOpen) {
      throw StateError('Quran Core is not initialized or is shutting down');
    }
    return SqfliteQuranSearchRepository(database);
  }

  Future<QuranRepository> initialize(QuranCoreArtifact artifact) async {
    final closing = _closing;
    if (closing != null) await closing;
    final pending = _initialization;
    if (pending != null) return pending;

    late final Future<QuranRepository> initialization;
    initialization = _open(artifact).onError((error, stackTrace) {
      if (identical(_initialization, initialization)) {
        _initialization = null;
      }
      if (error == null) {
        throw StateError('Quran Core initialization failed without an error');
      }
      Error.throwWithStackTrace(error, stackTrace);
    });
    _initialization = initialization;
    return initialization;
  }

  Future<QuranRepository> _open(QuranCoreArtifact artifact) async {
    final file = await installer.install(artifact);
    final database = await _databaseFactory.openDatabase(
      file.path,
      options: OpenDatabaseOptions(readOnly: true, singleInstance: true),
    );
    try {
      await QuranCoreDatabaseVerifier.verify(database);
    } catch (_) {
      await database.close();
      rethrow;
    }
    _database = database;
    return SqfliteQuranRepository(database);
  }

  Future<void> close() {
    final active = _closing;
    if (active != null) return active;

    late final Future<void> closing;
    closing = _closeCurrent().whenComplete(() {
      if (identical(_closing, closing)) _closing = null;
    });
    _closing = closing;
    return closing;
  }

  Future<void> _closeCurrent() async {
    final pending = _initialization;
    if (_database == null && pending != null) {
      try {
        await pending;
      } on Object {
        // The initializer reports its own error. Nothing was opened to close.
      }
    }
    final database = _database;
    _database = null;
    if (identical(_initialization, pending)) _initialization = null;
    if (database != null && database.isOpen) await database.close();
  }
}
