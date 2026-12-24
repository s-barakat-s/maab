import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Loads the two calligraphy fonts from assets/fonts/mushaf/.
///
/// `UthmanicHafs1Ver18.ttf` ships with this package. The two printed-mushaf
/// files are optional: see AGENTS.md. Without them the ayat are drawn with the
/// Hafs font instead, so nothing ever breaks or shows empty boxes.
abstract final class MushafFonts {
  static const String hafs = 'UthmanicHafs';
  static const String _folder = 'assets/fonts/mushaf';

  static final Set<String> _loaded = {};
  static Future<void>? _loading;

  static bool has(String family) => _loaded.contains(family);

  static Future<void> load() => _loading ??= Future.wait([
    _add(hafs, 'UthmanicHafs1Ver18.ttf'),
    _add('QCF4_Hafs_04', 'QCF4_Hafs_04_W.ttf'),
    _add('QCF4_Hafs_47', 'QCF4_Hafs_47_W.ttf'),
  ]);

  static Future<void> _add(String family, String file) async {
    final ByteData data;
    try {
      data = await rootBundle.load('$_folder/$file');
    } catch (_) {
      if (family == hafs) debugPrint('MushafFonts: $_folder/$file is missing');
      return;
    }
    await (FontLoader(family)..addFont(Future.value(data))).load();
    _loaded.add(family);
  }
}
