import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tasbeh/features/quran/application/mushaf/qpc_v4_reflow_source.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/presentation/qpc_v4_reflow_renderer.dart';
import 'package:tasbeh/features/quran/presentation/research/qpc_v4_reflow_proof.dart';

const singleFontProofFamily = 'MaabSingleFontProofAmiri';
const _sourcePath =
    'quran_resources/qpc_research_core/quran_core_source.json';

const _proofKeys = <AyahKey>[
  AyahKey(1, 4),
  AyahKey(1, 7),
  AyahKey(2, 255),
];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await loadSingleFontProofFonts();
  final ayahs = await loadSingleFontProofAyahs();
  runApp(SingleFontQuranProofApp(ayahs: ayahs));
}

Future<void> loadSingleFontProofFonts() => Future.wait([
  _loadFont(
    singleFontProofFamily,
    'assets/fonts/Amiri/Amiri-Regular.ttf',
  ),
  _loadFont(
    qpcV4PageFontFamily(1),
    'quran_resources/qpc_v4_reflow/fonts/p1.ttf',
  ),
  _loadFont(
    qpcV4PageFontFamily(42),
    'quran_resources/qpc_v4_reflow/fonts/p42.ttf',
  ),
]);

Future<void> _loadFont(String family, String path) async {
  final bytes = await File(path).readAsBytes();
  final loader = FontLoader(family)
    ..addFont(Future.value(ByteData.sublistView(bytes)));
  await loader.load();
}

Future<List<SingleFontProofAyah>> loadSingleFontProofAyahs() async {
  final decoded = jsonDecode(await File(_sourcePath).readAsString());
  if (decoded is! Map<String, dynamic> || decoded['ayahs'] is! List<dynamic>) {
    throw const FormatException('Quran Core research source is invalid.');
  }
  final wanted = _proofKeys.toSet();
  final found = <AyahKey, SingleFontProofAyah>{};
  for (final value in decoded['ayahs'] as List<dynamic>) {
    if (value is! Map<String, dynamic>) continue;
    final surah = value['surah_number'];
    final ayah = value['ayah_number'];
    final text = value['text_uthmani'];
    if (surah is! int || ayah is! int || text is! String) continue;
    final key = AyahKey(surah, ayah);
    if (wanted.contains(key)) {
      found[key] = SingleFontProofAyah(key: key, unicodeText: text);
    }
  }
  if (found.length != _proofKeys.length) {
    throw StateError('One or more comparison Ayahs are unavailable.');
  }
  return List.unmodifiable([for (final key in _proofKeys) found[key]!]);
}

@immutable
final class SingleFontProofAyah {
  const SingleFontProofAyah({required this.key, required this.unicodeText});

  final AyahKey key;
  final String unicodeText;
}

final class SingleFontQuranProofApp extends StatelessWidget {
  const SingleFontQuranProofApp({required this.ayahs, super.key});

  final List<SingleFontProofAyah> ayahs;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF315D4C)),
      scaffoldBackgroundColor: const Color(0xFFF5F1E8),
      fontFamily: singleFontProofFamily,
      useMaterial3: true,
    ),
    home: Scaffold(
      appBar: AppBar(title: const Text('Single-font Quran proof')),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: ayahs.length,
          separatorBuilder: (_, _) => const SizedBox(height: 16),
          itemBuilder: (context, index) => SingleFontComparisonCard(
            ayah: ayahs[index],
            key: ValueKey(ayahs[index].key.serialize()),
          ),
        ),
      ),
    ),
  );
}

final class SingleFontComparisonCard extends StatelessWidget {
  const SingleFontComparisonCard({required this.ayah, super.key});

  final SingleFontProofAyah ayah;

  @override
  Widget build(BuildContext context) {
    final qpcAyah = qpcV4ReflowProofAyahs.singleWhere(
      (candidate) => candidate.key == ayah.key,
    );
    return RepaintBoundary(
      key: ValueKey('capture-${ayah.key.serialize()}'),
      child: Card(
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                ayah.key.serialize(),
                textDirection: TextDirection.ltr,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 14),
              const _ProofLabel('Amiri Regular · Quran Core Unicode'),
              const SizedBox(height: 8),
              _SingleFontAyahText(ayah: ayah),
              const SizedBox(height: 18),
              const _ProofLabel('Existing QPC V4 page-glyph renderer'),
              const SizedBox(height: 8),
              _ProofSurface(
                child: QpcV4ReflowAyahView(
                  ayah: qpcAyah,
                  style: const QpcV4ReflowStyle(
                    fontSize: 28,
                    wordGap: 4,
                    lineGap: 1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final class _SingleFontAyahText extends StatelessWidget {
  const _SingleFontAyahText({required this.ayah});

  final SingleFontProofAyah ayah;

  @override
  Widget build(BuildContext context) => _ProofSurface(
    child: Text(
      '${ayah.unicodeText}\u00A0\u06DD${_arabicIndic(ayah.key.ayahNumber)}',
      textAlign: TextAlign.center,
      textDirection: TextDirection.rtl,
      softWrap: true,
      style: const TextStyle(
        fontFamily: singleFontProofFamily,
        fontSize: 30,
        height: 1.65,
        color: Color(0xFF202820),
      ),
    ),
  );
}

final class _ProofSurface extends StatelessWidget {
  const _ProofSurface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xFFFFFCF5),
      border: Border.all(color: const Color(0xFFD9D1C2)),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Padding(padding: const EdgeInsets.all(12), child: child),
  );
}

final class _ProofLabel extends StatelessWidget {
  const _ProofLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textDirection: TextDirection.ltr,
    style: Theme.of(context).textTheme.labelLarge,
  );
}

String _arabicIndic(int value) => value.toString().replaceAllMapped(
  RegExp(r'\d'),
  (match) => String.fromCharCode(0x0660 + int.parse(match.group(0)!)),
);
