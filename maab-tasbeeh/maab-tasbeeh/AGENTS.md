# Misbaha (السبحة) – integration brief for Codex

Goal: put the finished misbaha screen into this Flutter app. **The design and motion are approved. Integrate the code in `1-flutter/`; do not redraw, restyle or re-time it.**

## Install

1. Copy `1-flutter/lib/features/tasbeeh/` to `lib/features/tasbeeh/`. If a `tasbeeh` feature already exists, keep its data/repository code and replace only its presentation; ask before deleting anything.
2. Copy `1-flutter/assets/tasbeeh/` to `assets/tasbeeh/` and `1-flutter/test/features/tasbeeh/` to `test/features/tasbeeh/`.
3. In `pubspec.yaml`, under `flutter: assets:`, add `- assets/tasbeeh/`.
4. Fonts: the code uses the families `ThmanyahSans` (500, 700), `ThmanyahSerifDisplay` (700) and `Outfit` (500, 600). They are already declared in this app. Do not add them again.
5. No new packages are needed. The code imports only Flutter itself. The test file assumes the package name `tasbeh`.
6. Open the screen:

```dart
import 'package:tasbeh/features/tasbeeh/tasbeeh.dart';

TasbeehScreen(
  dark: Theme.of(context).brightness == Brightness.dark,
  adhkar: myAdhkar,              // List<String>; defaults to a built-in list
  initialDhikr: savedDhikrIndex,
  initialCount: savedCount,
  initialTarget: savedTarget,    // 33, 99 or 100
  initialStyle: savedStyle,      // BeadStyle.values.byName(name)
  initialVibration: savedVibration,
  onOpenStats: openTasbeehStats,
  onCount: (dhikr, count) {},    // after every bead, and with 0 on reset
  onCompleted: (dhikr, target) {}, // once per finished round
  onDhikrChanged: (index) {},
  onStyleSaved: (style, target) {}, // persist style.name and target
  onVibrationChanged: (on) {},
)
```

System back closes the bead sheet first, then leaves the page as usual. `onBack` is only for the arrow button; without it the arrow calls `Navigator.maybePop`.

7. Persist through the callbacks using the app's existing storage (`shared_preferences`/`sqflite`). `initial*` values are read once, when the screen is created, so load them before opening it.
8. Run `flutter analyze`, `flutter test test/features/tasbeeh`, then the checklist below on a real device in profile mode.

## Map of the code

| File | Role |
|---|---|
| `domain/misbaha_geometry.dart` | All positions and all timings. Pure Dart. `Misbaha.solve()` returns one frame; `RevealTimeline` is the completion animation |
| `domain/bead_style.dart` | Six bead materials: label, glow colour, ambient colour, asset names |
| `presentation/controllers/tasbeeh_controller.dart` | Count, phases, one `Ticker`, gestures, haptics |
| `presentation/painters/misbaha_painter.dart` | Draws a frame: string, shadows, beads, light wave, imam |
| `presentation/painters/misbaha_assets.dart` | Decodes the PNGs once and caches them |
| `presentation/widgets/*` | Dhikr wheel, bead sheet, icons, colours and text styles |
| `presentation/screens/tasbeeh_screen.dart` | Composes the page on a 390-wide design space and scales it to the device |

`ANIMATION.md` explains the motion second by second.

## Behaviour that must stay true

- The dhikr and the bead material are independent.
- Beads move right to left. Counted beads are left of the gap, remaining ones right.
- Changing the dhikr, or saving a different bead count, resets the count to 0.
- Tapping is never blocked by the previous bead's animation; quick taps all count.
- Taps are ignored while the bead sheet is open and after the last bead.
- With "remove animations" on, the screen jumps straight to its final states.

## Checklist

- [ ] 0 → 33 by tapping, and by dragging a bead to the left
- [ ] A short drag returns the bead and does not count
- [ ] After bead 33 the whole misbaha appears, then تقبّل الله منك, then the buttons
- [ ] الذكر التالي and مرة أخرى both start from 0
- [ ] شكل السبحة: preview changes live; back restores the old bead; حفظ keeps it
- [ ] 99 and 100 beads complete correctly
- [ ] Light and dark; a small phone (360 x 640) and a tall one
- [ ] Values survive closing and reopening the app

## Not needed unless asked

`4-lottie/` is a fallback of the completion moment only, for 33 beads. The Flutter code already contains that animation.
