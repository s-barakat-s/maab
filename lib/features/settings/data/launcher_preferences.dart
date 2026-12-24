import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

typedef LauncherFolder = ({String name, List<String> apps});

class LauncherPreferences {
  const LauncherPreferences({
    this.folders = const [],
    this.alphabetical = false,
    this.hintDismissed = false,
  });

  static const _key = 'maab_personal_launcher_v1';
  final List<LauncherFolder> folders;
  final bool alphabetical;
  final bool hintDismissed;

  static Future<LauncherPreferences> load() async {
    final storage = await SharedPreferences.getInstance();
    final raw = storage.get(_key);
    if (raw is! String) return const LauncherPreferences();
    try {
      final data = jsonDecode(raw);
      if (data is! Map) return const LauncherPreferences();
      return LauncherPreferences(
        folders: [
          if (data['folders'] case final List folders)
            for (final folder in folders)
              if (folder case {
                'name': final String name,
                'apps': final List apps,
              })
                (name: name, apps: apps.whereType<String>().toSet().toList()),
        ],
        alphabetical: data['alphabetical'] == true,
        hintDismissed: data['hintDismissed'] == true,
      );
    } on FormatException {
      return const LauncherPreferences();
    }
  }

  Future<void> save() async {
    final storage = await SharedPreferences.getInstance();
    await storage.setString(
      _key,
      jsonEncode({
        'folders': [
          for (final folder in folders)
            {'name': folder.name, 'apps': folder.apps},
        ],
        'alphabetical': alphabetical,
        'hintDismissed': hintDismissed,
      }),
    );
  }
}
