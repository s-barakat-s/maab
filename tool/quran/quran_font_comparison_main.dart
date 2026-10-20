import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tasbeh/features/quran/application/mushaf/dev_research_qpc_v4_runtime.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/presentation/qpc_v4_reflow_renderer.dart';
import 'package:tasbeh/features/quran/presentation/research/qpc_v4_reflow_proof.dart';

const _selectedAyahs = <AyahKey>[AyahKey(1, 7), AyahKey(2, 255)];
const _researchFontRoot = 'quran_research/single_font_comparison/fonts';
const _kfgqpcFamily = 'MaabResearchKfgqpcHafs';
const _amiriQuranFamily = 'MaabResearchAmiriQuran';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kReleaseMode) {
    throw StateError('The temporary Quran font comparison is debug-only.');
  }
  await Future.wait<void>([
    QpcV4ReflowProofFonts.load(),
    _loadComparisonFonts(),
  ]);
  final unicodeAyahs = await _loadUnicodeAyahs();
  runApp(QuranFontComparisonApp(unicodeAyahs: unicodeAyahs));
}

Future<void> _loadComparisonFonts() => Future.wait<void>([
  _loadFont(
    _kfgqpcFamily,
    '$_researchFontRoot/uthmanic_hafs_v20.ttf',
  ),
  _loadFont(_amiriQuranFamily, '$_researchFontRoot/AmiriQuran.ttf'),
]);

Future<void> _loadFont(String family, String path) async {
  final loader = FontLoader(family)
    ..addFont(rootBundle.load(path));
  await loader.load();
}

Future<Map<AyahKey, String>> _loadUnicodeAyahs() async {
  final runtime = await DevResearchQpcV4Runtime.open();
  try {
    final found = <AyahKey, String>{};
    for (final key in _selectedAyahs) {
      final ayah = await runtime.repository.getAyah(key);
      if (ayah == null) {
        throw StateError('Comparison Ayah ${key.serialize()} is unavailable.');
      }
      found[key] = ayah.textUthmani;
    }
    return Map.unmodifiable(found);
  } finally {
    await runtime.close();
  }
}

final class QuranFontComparisonApp extends StatelessWidget {
  const QuranFontComparisonApp({required this.unicodeAyahs, super.key});

  final Map<AyahKey, String> unicodeAyahs;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF315D4C)),
      scaffoldBackgroundColor: const Color(0xFFF4F1E9),
      fontFamily: 'IBMPlexSansArabic',
      useMaterial3: true,
    ),
    home: QuranFontComparisonPage(unicodeAyahs: unicodeAyahs),
  );
}

final class QuranFontComparisonPage extends StatelessWidget {
  const QuranFontComparisonPage({required this.unicodeAyahs, super.key});

  final Map<AyahKey, String> unicodeAyahs;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(title: const Text('مقارنة مؤقتة لخطوط القرآن')),
      body: CustomScrollView(
        slivers: [
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 18, 20, 6),
              child: Text(
                'صفحة بحث داخلية فقط. يُعرض النص العثماني نفسه وبالعرض نفسه في جميع البطاقات.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
            sliver: SliverList.list(
              children: [
                for (final key in _selectedAyahs) ...[
                  _AyahComparisonSection(
                    ayahKey: key,
                    unicodeText: unicodeAyahs[key]!,
                  ),
                  if (key != _selectedAyahs.last)
                    const SizedBox(height: 32),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

final class _AyahComparisonSection extends StatelessWidget {
  const _AyahComparisonSection({
    required this.ayahKey,
    required this.unicodeText,
  });

  final AyahKey ayahKey;
  final String unicodeText;

  @override
  Widget build(BuildContext context) {
    final qpcAyah = qpcV4ReflowProofAyahs.singleWhere(
      (candidate) => candidate.key == ayahKey,
    );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _headingFor(ayahKey),
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 14),
            _RendererCard(
              title: 'QPC V4 Reflow',
              metadata:
                  'QPC V4 page fonts · 159.25 MiB / 604 fonts · current QPC renderer · 28 px',
              child: QpcV4ReflowAyahView(
                ayah: qpcAyah,
                style: const QpcV4ReflowStyle(
                  fontSize: 28,
                  wordGap: 4,
                  lineGap: 1,
                ),
              ),
            ),
            const SizedBox(height: 12),
            _RendererCard(
              title: 'KFGQPC Uthmanic Script HAFS Regular',
              metadata:
                  'KFGQPC · Version 2.0 / archive update 13.0 · 795,444 bytes · single-font Unicode · 30 px',
              child: _SingleFontAyahText(
                ayahKey: ayahKey,
                unicodeText: unicodeText,
                fontFamily: _kfgqpcFamily,
              ),
            ),
            const SizedBox(height: 12),
            const _UnavailableRendererCard(
              title: 'UthmanicHafs13',
              metadata:
                  'Alias/release label · not a distinct font · intentionally not duplicated',
              reason:
                  'الحزمة الرسمية ذات التحديث 13.0 تحتوي خط KFGQPC نفسه بإصدار داخلي 2.0، وليست مرشحًا رابعًا مستقلاً.',
            ),
            const SizedBox(height: 12),
            _RendererCard(
              title: 'Amiri Quran',
              metadata:
                  'Alif Type · Version 1.003 · 167,976 bytes · single-font Unicode · 30 px · U+065E absent',
              child: _SingleFontAyahText(
                ayahKey: ayahKey,
                unicodeText: unicodeText,
                fontFamily: _amiriQuranFamily,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final class _SingleFontAyahText extends StatelessWidget {
  const _SingleFontAyahText({
    required this.ayahKey,
    required this.unicodeText,
    required this.fontFamily,
  });

  final AyahKey ayahKey;
  final String unicodeText;
  final String fontFamily;

  @override
  Widget build(BuildContext context) => Text(
    '$unicodeText\u00A0\u06DD${_arabicIndic(ayahKey.ayahNumber)}',
    textAlign: TextAlign.center,
    textDirection: TextDirection.rtl,
    softWrap: true,
    style: TextStyle(
      fontFamily: fontFamily,
      fontSize: 30,
      height: 1.55,
      color: const Color(0xFF202820),
    ),
  );
}

final class _RendererCard extends StatelessWidget {
  const _RendererCard({
    required this.title,
    required this.metadata,
    required this.child,
  });

  final String title;
  final String metadata;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            textDirection: TextDirection.ltr,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            metadata,
            textDirection: TextDirection.ltr,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          _PreviewBox(child: child),
        ],
      ),
    ),
  );
}

final class _UnavailableRendererCard extends StatelessWidget {
  const _UnavailableRendererCard({
    required this.title,
    required this.metadata,
    required this.reason,
  });

  final String title;
  final String metadata;
  final String reason;

  @override
  Widget build(BuildContext context) => _RendererCard(
    title: title,
    metadata: metadata,
    child: Semantics(
      label: '$title غير متاح كخط مستقل',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Column(
          children: [
            Icon(
              Icons.font_download_off_outlined,
              size: 30,
              color: Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(height: 10),
            Text(
              'ليس خطًا مستقلاً',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(reason, textAlign: TextAlign.center),
          ],
        ),
      ),
    ),
  );
}

final class _PreviewBox extends StatelessWidget {
  const _PreviewBox({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xFFFFFCF5),
      border: Border.all(color: const Color(0xFFD2CABD)),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Padding(padding: const EdgeInsets.all(12), child: child),
  );
}

String _headingFor(AyahKey key) => switch ((
  key.surahNumber,
  key.ayahNumber,
)) {
  (1, 7) => 'الفاتحة — الآية ٧',
  (2, 255) => 'البقرة — الآية ٢٥٥',
  _ => key.serialize(),
};

String _arabicIndic(int value) => value.toString().replaceAllMapped(
  RegExp(r'\d'),
  (match) => String.fromCharCode(0x0660 + int.parse(match.group(0)!)),
);
