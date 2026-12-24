import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/quran/data/content_packs/quran_content_pack_lifecycle.dart';

void main() {
  late Directory root;
  late QuranContentPackPaths paths;
  final bytes = [1, 2, 3];
  final hash = sha256.convert(bytes).toString();

  setUp(() async {
    root = await Directory.systemTemp.createTemp('content_pack_test_');
    paths = QuranContentPackPaths(root, 'pack');
  });
  tearDown(() async => root.delete(recursive: true));

  Future<String> install({
    int size = 3,
    String? checksum,
    Future<String> Function(File, Directory)? prepare,
    void Function(QuranContentPackPhase)? onPhase,
  }) => installQuranContentPack(
    paths: paths,
    filename: 'pack',
    spec: QuranContentPackSpec(
      resourceId: 'pack',
      contentType: 'test',
      languageCode: 'ar',
      title: 'test',
      sourceName: 'test',
      sourceVersion: '1',
      downloadUri: Uri.parse('https://example.invalid'),
      downloadSizeBytes: size,
      sourceSha256: checksum ?? hash,
      schemaVersion: 1,
    ),
    onPhase: onPhase,
    download: (file) => file.writeAsBytes(bytes),
    prepare: prepare ?? (file, staging) async => 'ok',
  );

  test('installs and reports stages before activation', () async {
    final phases = <QuranContentPackPhase>[];
    expect(await install(onPhase: phases.add), 'ok');
    expect(phases, QuranContentPackPhase.values);
    expect(await File('${paths.active.path}/pack').readAsBytes(), bytes);
    expect(await paths.staging.exists(), isFalse);
  });

  for (final testCase in [('size', 4, null), ('hash', 3, 'bad')]) {
    test('rejects incorrect ${testCase.$1} and cleans staging', () async {
      await expectLater(
        install(size: testCase.$2, checksum: testCase.$3),
        throwsA(
          isA<QuranContentPackException>().having(
            (e) => e.kind,
            'kind',
            QuranContentPackFailure.identity,
          ),
        ),
      );
      expect(await paths.staging.exists(), isFalse);
    });
  }

  test('preserves preparation and validation causes', () async {
    for (final validation in [false, true]) {
      await expectLater(
        install(
          prepare: (_, _) async {
            if (validation) {
              return validateContentPack(
                () async => throw StateError('bad content'),
              );
            }
            throw StateError('prepare');
          },
        ),
        throwsA(
          isA<QuranContentPackException>()
              .having(
                (e) => e.kind,
                'kind',
                validation
                    ? QuranContentPackFailure.validation
                    : QuranContentPackFailure.preparation,
              )
              .having((e) => e.cause, 'cause', isA<StateError>()),
        ),
      );
      expect(await paths.staging.exists(), isFalse);
    }
  });

  test('recovers backup and deletes all pack directories', () async {
    await paths.backup.create();
    await File('${paths.backup.path}/old').writeAsString('old');
    await paths.recover();
    expect(await File('${paths.active.path}/old').readAsString(), 'old');
    await paths.staging.create();
    await paths.remove();
    expect(await paths.active.exists(), isFalse);
    expect(await paths.staging.exists(), isFalse);
    expect(await paths.backup.exists(), isFalse);
  });

  test('failed staging activation restores previous installation', () async {
    await paths.active.create();
    await File('${paths.active.path}/old').writeAsString('old');
    await expectLater(paths.activate(), throwsA(isA<FileSystemException>()));
    expect(await File('${paths.active.path}/old').readAsString(), 'old');
    expect(await paths.backup.exists(), isFalse);
  });
}
