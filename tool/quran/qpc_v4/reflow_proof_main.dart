import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:tasbeh/features/quran/application/mushaf/qpc_v4_reflow_source.dart';
import 'package:tasbeh/features/quran/presentation/qpc_v4_reflow_renderer.dart';
import 'package:tasbeh/features/quran/presentation/research/qpc_v4_reflow_proof.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await QpcV4ReflowProofFonts.load();
  final exported = await renderQpcV4AyahToImage(
    ayah: qpcV4ReflowProofAyahs[2],
    logicalWidth: 320,
  );
  runApp(QpcV4ReflowProofApp(exportedImage: exported));
}

class QpcV4ReflowProofApp extends StatelessWidget {
  const QpcV4ReflowProofApp({required this.exportedImage, super.key});

  final ui.Image exportedImage;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF315D4C)),
        scaffoldBackgroundColor: const Color(0xFFF6F1E7),
        useMaterial3: true,
      ),
      home: Scaffold(
        appBar: AppBar(title: const Text('QPC V4 reflow proof')),
        body: Directionality(
          textDirection: TextDirection.rtl,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const _ProofNotice(),
              const SizedBox(height: 16),
              for (final ayah in qpcV4ReflowProofAyahs) ...[
                _AyahProofCard(ayah: ayah),
                const SizedBox(height: 16),
              ],
              _ExportProofCard(image: exportedImage),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProofNotice extends StatelessWidget {
  const _ProofNotice();

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Theme.of(context).colorScheme.secondaryContainer,
      child: const Padding(
        padding: EdgeInsets.all(14),
        child: Text(
          'بحث تقني فقط — خطا الصفحة ١ والصفحة ٤٢، بلا صور أو نص Unicode بديل.',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

class _AyahProofCard extends StatelessWidget {
  const _AyahProofCard({required this.ayah});

  final QpcV4GlyphAyah ayah;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${ayah.key.serialize()} · source page ${ayah.words.first.pageNumber}',
              textDirection: TextDirection.ltr,
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 12),
            const Text('عرض 280dp', textAlign: TextAlign.right),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.center,
              child: Container(
                width: 280,
                padding: const EdgeInsets.all(10),
                decoration: _proofDecoration(context),
                child: QpcV4ReflowAyahView(ayah: ayah),
              ),
            ),
            const SizedBox(height: 16),
            const Text('العرض المتاح', textAlign: TextAlign.right),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: _proofDecoration(context),
              child: QpcV4ReflowAyahView(ayah: ayah),
            ),
          ],
        ),
      ),
    );
  }

  BoxDecoration _proofDecoration(BuildContext context) => BoxDecoration(
    color: const Color(0xFFFFFCF5),
    border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
    borderRadius: BorderRadius.circular(10),
  );
}

class _ExportProofCard extends StatelessWidget {
  const _ExportProofCard({required this.image});

  final ui.Image image;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Offscreen Canvas export · 1:7 · ${image.width}×${image.height}px',
              textDirection: TextDirection.ltr,
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 12),
            RawImage(image: image, fit: BoxFit.contain),
          ],
        ),
      ),
    );
  }
}
