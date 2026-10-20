import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/application/mushaf/dev_research_qpc_v4_runtime.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/presentation/tafsir_details_screen.dart';

void main() => runApp(const _TafsirReflowPreviewApp());

class _TafsirReflowPreviewApp extends StatefulWidget {
  const _TafsirReflowPreviewApp();

  @override
  State<_TafsirReflowPreviewApp> createState() =>
      _TafsirReflowPreviewAppState();
}

class _TafsirReflowPreviewAppState extends State<_TafsirReflowPreviewApp> {
  late final Future<DevResearchQpcV4Runtime> _runtime =
      DevResearchQpcV4Runtime.open();
  DevResearchQpcV4Runtime? _openedRuntime;
  var _selected = const AyahKey(1, 4);

  @override
  void dispose() {
    final runtime = _openedRuntime;
    if (runtime != null) unawaited(runtime.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    home: FutureBuilder<DevResearchQpcV4Runtime>(
      future: _runtime,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return Scaffold(
            body: Center(
              child: snapshot.hasError
                  ? Text('Preview failed: ${snapshot.error}')
                  : const CircularProgressIndicator(),
            ),
          );
        }
        final runtime = snapshot.requireData;
        _openedRuntime = runtime;
        return Scaffold(
          body: Column(
            children: [
              SafeArea(
                bottom: false,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    children: [
                      for (final key in const [
                        AyahKey(1, 4),
                        AyahKey(1, 6),
                        AyahKey(1, 7),
                        AyahKey(2, 255),
                      ])
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: ChoiceChip(
                            selected: _selected == key,
                            label: Text(key.serialize()),
                            onSelected: (_) => setState(() => _selected = key),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: TafsirDetailsScreen(
                  key: ValueKey(_selected),
                  initialAyah: _selected,
                  repository: runtime.repository,
                  tafsirProvider: runtime.tafsirProvider,
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}
