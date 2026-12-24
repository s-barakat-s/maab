# Adhkar beads (سبحة الأذكار) – integration brief for Codex

This is part 2. It builds on part 1, `maab-tasbeeh` (the misbaha page), and reuses its images, colours and maths. **Integrate part 1 first.** Nothing from part 1 is repeated here.

Goal: read a wird dhikr by dhikr with beads, inside this Flutter app. **The motion is approved. Integrate the code; do not redraw or re-time it.**

## Before you start

Check that these exist from part 1. If they were moved or renamed, fix the imports in the new files instead of copying part 1 again.

- `lib/features/tasbeeh/domain/misbaha_geometry.dart` and `bead_style.dart`
- `lib/features/tasbeeh/presentation/painters/misbaha_assets.dart`
- `lib/features/tasbeeh/presentation/widgets/tasbeeh_theme.dart`, `tasbeeh_icons.dart`, `bead_style_sheet.dart`
- `assets/tasbeeh/` (14 PNG files)

## Install

1. Copy `1-flutter/lib/features/adhkar_strand/` to `lib/features/adhkar_strand/`. It is a separate folder on purpose: the app already has `lib/features/adhkar/`, and no existing file is overwritten.
2. Copy `1-flutter/assets/fonts/mushaf/` to `assets/fonts/mushaf/`, and `1-flutter/test/features/adhkar_strand/` to `test/features/adhkar_strand/`.
3. In `pubspec.yaml`, under `flutter: assets:`, add `- assets/fonts/mushaf/`. Do **not** add these fonts under `fonts:`; the code loads them itself. `Amiri`, the Thmanyah fonts and `Outfit` are already declared in this app.
4. No new packages.

### Printed-mushaf font (ask the owner first)

The approved design draws the ayat with the printed Madinah mushaf font (QCF4). It is **not** in this folder: its terms do not allow redistribution or commercial use without permission from the King Fahd Quran Complex. Ask the app owner whether to use it. If yes, download these two files into `assets/fonts/mushaf/`, keeping their names:

- https://raw.githubusercontent.com/MohamadHajjRabee/quran-qcf4/main/fonts/QCF4_Hafs_04_W.ttf
- https://raw.githubusercontent.com/MohamadHajjRabee/quran-qcf4/main/fonts/QCF4_Hafs_47_W.ttf

Nothing else changes: the code finds them. Without them it draws the same ayat with the included `UthmanicHafs1Ver18.ttf`, which its licence allows to be used and distributed free of charge, unmodified.

## Open the reader

```dart
import 'package:tasbeh/features/adhkar_strand/adhkar_strand.dart';

final wird = wirdFromJson('أذكار الصباح', decodedNormalizedJson);

WirdScreen(
  wird: wird,
  dark: Theme.of(context).brightness == Brightness.dark,
  style: savedBeadStyle,        // the same value the misbaha page saves
  initialStep: savedStep,       // index in wird.steps
  initialCount: savedCount,
  vibration: savedVibration,
  onProgress: (step, count) {}, // wird.steps[step].id is the app's own id
  onFinished: () {},            // the whole wird is done: record it here
  onStyleSaved: (style) {},     // persist style.name, shared with the misbaha
  onDone: () => Navigator.of(context).pop(),
)
```

- `wirdFromJson` reads `assets/data/adhkar/normalized/*.json` as they are now. If the app already holds entities, build the list with `wirdStep(...)` instead and give `slot` one number per dhikr.
- `onProgress` fires after every repetition, and once with count 0 when the next step opens. A dhikr is complete when `count == wird.steps[step].count`; a compound one when `wird.endsSlot(step)` is also true.
- `initial*` values and `wird` are read once, when the screen is created. Use a new `key` to open another wird.
- Custom wirds: build the steps with `wirdStep(...)`. At least one step is required.
- System back closes the bead sheet first, then leaves the page.

## Keep the app's existing features

The app already has a reader (`wird_reader_screen.dart`) with audio, details, list mode and customised collections. This screen covers reading with beads only. Wire it in as the way a wird opens for focused reading, keep the existing files, and **ask before removing or hiding** audio, details, virtue, source or instruction text. The layout around the beads will be designed in a later part.

## Map of the code

| File | Role |
|---|---|
| `domain/strand_motion.dart` | Every position and timing. Pure Dart |
| `domain/wird.dart`, `domain/mushaf_passage.dart` | Data the screen reads |
| `data/wird_from_json.dart` | From the app's JSON to a `Wird` |
| `data/mushaf_passages.dart` | The ayat used in the four wirds, in both fonts |
| `data/mushaf_fonts.dart` | Loads the fonts, falls back safely |
| `presentation/controllers/wird_controller.dart` | Counting, gestures, one `Ticker`, haptics |
| `presentation/painters/strand_painter.dart` | Draws the beads, the wird strand and the final misbaha |
| `presentation/widgets/dhikr_text.dart` | Fits the text; long texts scroll |
| `presentation/widgets/bead_picker_sheet.dart` | Bead choice |
| `presentation/screens/wird_screen.dart` | The page |

`ANIMATION.md` explains the motion second by second.

## Check

Run `flutter analyze` and `flutter test test/features/adhkar_strand`, then on a real device in profile mode:

- [ ] 3 taps on a 3-times dhikr: beads gather, one bead flies up and lights its place, the next dhikr arrives
- [ ] Dragging a bead left counts it; a short drag does not
- [ ] A once-only dhikr shows the string alone, lower, with more room for the text
- [ ] After prayer: 33 + 33 + 33 + 1 fill one place on the top strand
- [ ] Sleep: the three suras run three times (المرة 1 من 3) and fill one place
- [ ] Last dhikr: the top strand closes into a misbaha with تقبّل الله منك
- [ ] Bead sheet: live preview, back restores, حفظ keeps, and the misbaha page shows the same bead
- [ ] Leaving in the middle and coming back resumes at the same dhikr and count
- [ ] Ayat al-Kursi and the end of al-Baqara are complete and readable on a small phone
- [ ] Light and dark; "remove animations" on

## Text problems found in the app's data

Not changed here. Have them corrected against a trusted source.

- `seen-ar-morning-007`: الْملْكُ is written twice without the damma on the first meem.
- `seen-ar-evening-008` and `seen-ar-evening-026`: many words have no diacritics.
- `hisn-after_prayer-c338a73d735a7670` and `hisn-sleep-c338a73d735a7670` are Ayat al-Kursi but `quran.isQuran` is false. `wird_from_json.dart` handles both by id.
