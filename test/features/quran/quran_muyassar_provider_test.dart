import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/quran/application/tafsir/quran_tafsir_provider.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';

final class _ResourceBundle extends CachingAssetBundle {
  _ResourceBundle({this.corrupt = false});
  final bool corrupt;
  @override
  Future<ByteData> load(String key) async {
    final name = key.split('/').last;
    final bytes = await File(
      'quran_resources/quranenc_arabic_moyassar/$name',
    ).readAsBytes();
    if (corrupt && name.endsWith('_tafsir.json')) bytes[bytes.length - 1] ^= 1;
    return ByteData.sublistView(bytes);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('bundled Muyassar verifies and resolves a known ayah', () async {
    final raw =
        jsonDecode(
              await File(
                'quran_resources/quranenc_arabic_moyassar/quranenc_arabic_moyassar_tafsir.json',
              ).readAsString(),
            )
            as Map<String, dynamic>;
    final expected =
        ((raw['ayahs'] as Map<String, dynamic>)['1:1']
            as Map<String, dynamic>)['translation'];
    final provider = QuranEncMuyassarTafsirProvider(
      assetBundle: _ResourceBundle(),
    );
    final entries = await provider.getEntries([const AyahKey(1, 1)]);
    expect(entries!.single.translation, expected);
    expect((await provider.getSourceInfo()).translationKey, 'arabic_moyassar');
  });

  test('bundled Muyassar rejects an altered artifact checksum', () async {
    final provider = QuranEncMuyassarTafsirProvider(
      assetBundle: _ResourceBundle(corrupt: true),
    );
    await expectLater(
      provider.getEntries([const AyahKey(1, 1)]),
      throwsA(isA<FormatException>()),
    );
  });
}
