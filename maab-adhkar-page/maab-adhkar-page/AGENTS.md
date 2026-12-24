# Adhkar page, custom wird and Hisn al-Muslim – integration brief for Codex

This is part 4. It needs part 1 (`maab-tasbeeh`: bead images, colours, maths) and part 2 (`maab-adhkar`: the reader with beads, the Hafs font). It does not need part 3. Nothing from them is repeated here, except one file of part 2 that changed (step 3).

Goal: replace the first page of the adhkar tab, and the page that creates a custom wird, and add a new page, "حصن المسلم". All three are **one widget**, `AdhkarHorizonPage`, because the inner pages grow out of the first one. **Look and motion are approved: integrate the code, do not redraw or re-time it.**

## Install

1. Check that parts 1 and 2 are in place: `lib/features/tasbeeh/`, `lib/features/adhkar_strand/`, `assets/tasbeeh/`, `assets/fonts/mushaf/`.
2. Copy, from `1-flutter/`: `lib/features/adhkar_horizon/`, `shaders/horizon.frag`, `assets/adhkar_horizon/`, `test/features/adhkar_horizon/`. No existing file is overwritten. The app's own `lib/features/adhkar/` stays.
3. **Replace** `lib/features/adhkar_strand/presentation/widgets/dhikr_text.dart` with the one here. Only change: words typed without diacritics are set in Amiri, because the mushaf font drops the dots of a final ي.
4. In `pubspec.yaml`:

```yaml
flutter:
  assets:
    - assets/adhkar_horizon/
  shaders:
    - shaders/horizon.frag
```

5. No new packages. `Amiri`, the Thmanyah fonts and `Outfit` are already declared in this app. Adding a shader needs a full rebuild, not a hot reload.

## Use

```dart
import 'package:tasbeh/features/adhkar_horizon/adhkar_horizon.dart';

AdhkarHorizonPage(
  dark: Theme.of(context).brightness == Brightness.dark,
  progress: {                                  // today, counted in adhkar
    BasicWird.morning: WirdProgress(total: 27, read: 9),
    BasicWird.evening: WirdProgress(total: 24, done: true),
    // ...
  },
  onStart: (wird) => openReader(wird),         // return the push future
  onListen: (wird) {},                         // headphones; null hides it
  onCustomise: (wird) {},                      // sliders; null hides it

  customs: customWirds,                        // from the existing repository
  onSaveCustom: (wird) {},                     // id == null: create, else update
  onDeleteCustom: (wird) {},
  onStartCustom: (wird) => openCustomReader(wird),
  suggestions: quickSuggestions,               // short names, one tap
  library: library,                            // everything that can be picked

  sections: sections,
  duas: duas,
  favourites: favouriteIds,                    // latest last
  onFavourite: (dua, on) {},                   // persist
  onShare: (dua) {},

  onNavBar: (visible) {},                      // animate the bar out and in
  navBarHeight: 96,                            // bar + its bottom margin
)
```

The page only shows what it is given and reports what the person did. It stores nothing: after `onSaveCustom`, `onDeleteCustom` and `onFavourite`, save and rebuild it with the new lists (a **new list object**, not the same one mutated).

### Where it sits

- It must fill the tab edge to edge: under the status bar and behind the navigation bar. No `SafeArea` or `AppBar` around it; on the scaffold `extendBody: true` and `resizeToAvoidBottomInset: false`. It handles the insets and the keyboard itself.
- It sets the status bar icons itself (they change with the sky in the light theme).
- `onNavBar(false)` comes when an inner page opens. Slide the bar down in about 350 ms, and back on `true`. Do not change the size of the page while doing so.
- System back is handled: open sheet, then unsaved changes, then the inner page, then the app.
- Keep the tab alive or not, both work. In a hidden tab its light stops by itself (`TickerMode`).

### Opening the reader

`WirdScreen` is in part 2. Fade it in so that the words of the page can step aside first:

```dart
Future<void> openCustomReader(CustomWird w) => Navigator.of(context).push(
  PageRouteBuilder<void>(
    transitionDuration: const Duration(milliseconds: 550),
    reverseTransitionDuration: const Duration(milliseconds: 420),
    pageBuilder: (_, _, _) => WirdScreen(
      wird: wirdFromCustom(w, source: adhkarById),
      dark: isDark,
      style: savedBeadStyle,
      onProgress: (step, count) {},
      onFinished: () {},                       // progress: WirdProgress(done: true)
      onDone: () => Navigator.of(context).pop(),
    ),
    transitionsBuilder: (_, a, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: a, curve: const Interval(.25, 1, curve: Curves.easeInOut)),
      child: child,
    ),
  ),
);
```

`source` is the app's normalized adhkar by id. It keeps the mushaf page of a picked ayah and the steps of a compound dhikr. For the basic wirds use `wirdFromJson` as in part 2.

## Existing code to connect

We only had the release build, not the source, so read these first and adapt. Names seen in the build, under `lib/features/adhkar/`:

| Existing | What to do |
|---|---|
| `presentation/screens/adhkar_categories_screen.dart`, `widgets/adhkar_category_grid.dart`, `widgets/adhkar_hub_hero.dart` | The page this replaces |
| `presentation/screens/custom_adhkar_collection_editor_screen.dart` | Replaced by the customise page inside the widget |
| `data/repositories/custom_adhkar_collections_repository.dart` (`adhkar.customCollections.v1`) | **Keep.** Map its entities to `CustomWird` and back. Existing collections must appear in `customs`, with their ids |
| `data/repositories/adhkar_progress_repository.dart` | Source of `progress` |
| `presentation/screens/adhkar_collection_customization_screen.dart` | Open it from `onCustomise` |
| `lib/features/adhkar_audio/` | Open it from `onListen`; pass null if a wird has no audio |
| `presentation/screens/wird_reader_screen.dart`, `dhikr_details_screen.dart` | Keep. **Ask the owner** before removing or hiding any of their functions |

If the old entity has fields that `CustomWird` does not carry, keep them when updating instead of dropping them. Editing a wird returns it with its progress at zero; decide with the owner whether to keep today's progress when only the name changed.

## Data

- **Hisn al-Muslim.** Load it from an asset, for example `assets/data/duas/duas.json`, with `Dua.fromJson`: `{id, section, title, text, source, note?, count?, planet?}`. `ExampleData` holds 13 examples so the page can be tried. **They are placeholders: the owner must supply checked texts and sources before release.** Do not write or complete dua texts yourself.
- `DuaSection.planet` is the colour of a section: `morning`, `evening`, `prayer`, `sleep`, `travel`, `wake`, `rain` or `relief`. "الكل" and "المفضلة" are added by the page.
- The name "حصن المسلم" is a known book. If the owner has no permission, pass `duasTitle: 'أدعية وأذكار'`.
- `library`: build it once with `dhikrLibrary([morning, evening, afterPrayer, sleep], first: suggestions, duas: duas)`; it removes repeats.
- Favourites are new in the app: store a list of ids.
- `severalCustoms: true` adds a "ورد جديد" card after the saved ones. The approved design has one wird, so **ask the owner** before turning it on.

## Map of the code

| File | Role |
|---|---|
| `domain/horizon_motion.dart` | Curves, durations, sizes, the layout of the page. Pure Dart |
| `domain/horizon_scene.dart` | Where everything is at any moment of a transition. Pure Dart |
| `domain/horizon_light.dart` | The lights of the wirds, dark and light |
| `domain/adhkar_page_data.dart` | The data types above |
| `domain/arabic_text.dart` | Search without diacritics or hamza, plurals |
| `data/custom_wird_reader.dart` | `wirdFromCustom`, `dhikrLibrary` |
| `data/example_data.dart` | Examples only |
| `presentation/controllers/horizon_controller.dart` | Which wird or panel is open; one ticker that stops when still |
| `presentation/painters/horizon_painter.dart` | Feeds `horizon.frag`; plain gradients if the shader cannot load |
| `presentation/screens/adhkar_horizon_page.dart` | The page |
| `presentation/screens/wird_editor_panel.dart`, `widgets/picker_sheet.dart` | Customise and pick |
| `presentation/screens/duas_panel.dart`, `widgets/dua_card.dart` | Hisn al-Muslim |

`ANIMATION.md` explains the motion second by second.

If the project's Flutter version reports `package:flutter/material.dart` as deprecated, follow what the rest of the app does; only `TextField` and `Material` are used from it.

## Check

`flutter analyze` and `flutter test test/features/adhkar_horizon`, then on a **real phone in profile mode**, also a weak one:

- [ ] Smooth: walk between the four wirds, open the custom one, scroll up and down. If a weak phone drops frames, lower the breathing in `_breathe` first (42 ms per frame), not the transitions
- [ ] Nothing gets warm or drains when the page is left open; no work at all in another tab
- [ ] The horizon looks like the screens in `3-screens`, without bands, on Impeller and on an old OpenGL phone
- [ ] Scroll to the end: the open wird becomes the header, and its button works
- [ ] First custom wird: customise comes before start; after saving, start and "تعديل" are there
- [ ] Typing with the keyboard open: the field stays visible for the first and for the tenth dhikr; a long dhikr grows the card
- [ ] Counts: tap, hold, and typing a number (Arabic digits too); order by dragging, also past the edge of the screen
- [ ] Back with changes asks to save; delete asks first
- [ ] Wirds saved by the old version are all there and can be read and edited
- [ ] Reading the custom wird with the beads to the end, then "أتممته اليوم"
- [ ] Hisn al-Muslim: sections, search ("سفر", "السفر", "الصباح"), open, count, copy, share, favourite; favourites survive a restart
- [ ] Opening from the search field of the card brings the keyboard
- [ ] Android back at every level
- [ ] Light and dark, status bar icons readable on every sky; "remove animations" on; TalkBack reads every button
