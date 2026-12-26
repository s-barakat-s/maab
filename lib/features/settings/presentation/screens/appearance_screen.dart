import 'package:flutter/material.dart';
import 'package:tasbeh/features/settings/data/repositories/app_preferences_repository.dart';
import 'package:tasbeh/features/settings/presentation/appearance/appearance_model.dart';
import 'package:tasbeh/features/settings/presentation/appearance/appearance_view.dart';

/// Connects [AppearanceView] to the saved preferences.
class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({super.key});

  // ============================================================
  // TEMP V1: MULTI-THEME DISABLED
  // Alternative visual themes are excluded from the first release, so V1 shows
  // light and dark only. The colours, "as the device" and "follows the prayer"
  // are built and tested in AppearanceView. To bring them back: store them in
  // AppPreferences, pass them in [AppearanceChoice], and use
  // AppearanceOptions.full.
  // ============================================================
  static const _options = AppearanceOptions.v1;

  @override
  Widget build(BuildContext context) {
    final preferences = AppPreferencesRepository.instance;
    return Material(
      type: MaterialType.transparency,
      child: ValueListenableBuilder(
        valueListenable: preferences.appearanceChanges,
        builder: (context, _, _) => AppearanceView(
          options: _options,
          choice: AppearanceChoice(
            mode: preferences.value.isDarkMode
                ? AppearanceMode.dark
                : AppearanceMode.light,
          ),
          onChanged: (choice) =>
              preferences.setDarkMode(choice.mode == AppearanceMode.dark),
        ),
      ),
    );
  }
}
