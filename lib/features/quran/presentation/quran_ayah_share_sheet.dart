import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/application/translation/quran_translation_controller.dart';
import 'package:tasbeh/features/quran/domain/translations/quran_translation_catalog.dart';
import 'package:tasbeh/features/quran/presentation/quran_ayah_share_image.dart';
import 'package:tasbeh/features/quran/presentation/quran_translation_download_sheet.dart';

/// Reads the chosen range from installed repositories. This path never
/// invokes a translation controller's install or download methods.
Future<List<QuranAyahShareTranslation>> loadInstalledShareTranslations(
  QuranAyahShareSelection selection,
  QuranTranslationController english,
) async {
  final preferences = await SharedPreferences.getInstance();
  final selected = preferences.getString(quranTranslationSelectionKey);
  final catalog = [english.spec, ...additionalQuranTranslations];
  final choices = <QuranAyahShareTranslation>[];
  for (final spec in [
    ...catalog.where((spec) => spec.key == selected),
    ...catalog.where((spec) => spec.key != selected),
  ]) {
    try {
      final installed = await english.store.openInstalled(spec);
      if (installed == null) continue;
      try {
        final verses = <String>[];
        for (final ayah in selection.ayahs) {
          final entry = await installed.repository.getEntry(ayah.key);
          if (entry == null ||
              entry.key != ayah.key ||
              entry.translation.isEmpty) {
            break;
          }
          verses.add(entry.translation);
        }
        if (verses.length == selection.ayahs.length) {
          choices.add(QuranAyahShareTranslation(spec, verses));
        }
      } finally {
        await installed.repository.close();
      }
    } on Exception {
      // A corrupt or outdated translation is not offered for sharing.
    }
  }
  return choices;
}

class QuranAyahShareSheet extends StatefulWidget {
  const QuranAyahShareSheet({
    required this.selection,
    required this.loadTranslations,
    super.key,
  });

  final QuranAyahShareSelection selection;
  final Future<List<QuranAyahShareTranslation>> Function() loadTranslations;

  @override
  State<QuranAyahShareSheet> createState() => _QuranAyahShareSheetState();
}

class _QuranAyahShareSheetState extends State<QuranAyahShareSheet> {
  static final _exportColors = AppTheme.light().extension<AppColors>()!;

  late Future<Uint8List?> _preview;
  late Future<List<QuranAyahShareTranslation>> _choices;
  var _initialized = false;
  var _showBrand = true;
  var _showTranslation = false;
  var _sharing = false;
  QuranAyahShareTranslation? _selected;

  Future<Uint8List?> _render() => renderQuranAyahShareImage(
    selection: widget.selection,
    colors: _exportColors,
    translation: _showTranslation ? _selected : null,
    showBrand: _showBrand,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _preview = _render();
    _choices = _availableTranslations();
  }

  Future<List<QuranAyahShareTranslation>> _availableTranslations() async {
    try {
      if (await _preview == null) return [];
      return await widget.loadTranslations();
    } on Exception {
      return [];
    }
  }

  void _update(VoidCallback change) {
    setState(() {
      change();
      _preview = _render();
    });
  }

  Future<void> _share(Uint8List bytes) async {
    setState(() => _sharing = true);
    try {
      await const MethodChannel(
        'maab/share',
      ).invokeMethod<void>('shareAyahImage', {'png': bytes});
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذرت مشاركة الصورة. حاول مرة أخرى.')),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('مشاركة كصورة', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          FutureBuilder<Uint8List?>(
            future: _preview,
            builder: (context, snapshot) {
              final bytes = snapshot.data;
              if (snapshot.connectionState != ConnectionState.done) {
                return const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (bytes == null) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    snapshot.hasError
                        ? 'تعذر إنشاء الصورة.'
                        : 'حدد عددًا أقل من الآيات لإنشاء صورة واضحة.',
                  ),
                );
              }
              return Image.memory(
                bytes,
                width: double.infinity,
                fit: BoxFit.fitWidth,
                semanticLabel:
                    'معاينة صورة الآيات · ${widget.selection.reference}',
              );
            },
          ),
          FutureBuilder<List<QuranAyahShareTranslation>>(
            future: _choices,
            builder: (context, snapshot) {
              final choices = snapshot.data ?? const [];
              if (choices.isEmpty) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('إظهار الترجمة'),
                    value: _showTranslation,
                    onChanged: _sharing
                        ? null
                        : (value) => _update(() {
                            _showTranslation = value;
                            _selected ??= choices.first;
                          }),
                  ),
                  if (_showTranslation)
                    DropdownButton<QuranAyahShareTranslation>(
                      value: _selected,
                      isExpanded: true,
                      items: [
                        for (final choice in choices)
                          DropdownMenuItem(
                            value: choice,
                            child: Text(choice.spec.displayLabel),
                          ),
                      ],
                      onChanged: _sharing
                          ? null
                          : (choice) => _update(() => _selected = choice),
                    ),
                ],
              );
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('إظهار اسم مآب'),
            value: _showBrand,
            onChanged: _sharing
                ? null
                : (value) => _update(() => _showBrand = value),
          ),
          FutureBuilder<Uint8List?>(
            future: _preview,
            builder: (context, snapshot) => FilledButton.icon(
              onPressed:
                  !_sharing &&
                      snapshot.connectionState == ConnectionState.done &&
                      snapshot.data != null
                  ? () => _share(snapshot.data!)
                  : null,
              icon: const Icon(Icons.share_outlined),
              label: const Text('مشاركة الصورة'),
            ),
          ),
        ],
      ),
    ),
  );
}
