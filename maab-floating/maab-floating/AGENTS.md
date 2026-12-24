# Floating misbaha (السبحة العائمة) – integration brief for Codex

This is part 3. It needs part 1, `maab-tasbeeh` (bead images, colours, maths). It does not need part 2. Nothing from part 1 is repeated here.

Goal: give the app's **existing** floating misbaha this new look and motion. The overlay service, the permission, the storage and the counting authority stay as they are. **The motion is approved: integrate the code, do not redraw or re-time it.**

## Install

1. Check that these exist from part 1 (fix imports if they were moved): `lib/features/tasbeeh/domain/misbaha_geometry.dart`, `domain/bead_style.dart`, `presentation/painters/misbaha_assets.dart`, `presentation/widgets/tasbeeh_theme.dart`, and `assets/tasbeeh/`.
2. Copy `1-flutter/lib/features/floating_misbaha/` to `lib/features/floating_misbaha/` and `1-flutter/test/features/floating_misbaha/` to `test/features/floating_misbaha/`. No existing file is overwritten.
3. No new packages, assets or fonts.

## Where it goes

We only had the release build, not the source, so read these files first and adapt. Names seen in the build:

| Existing | What to do |
|---|---|
| `tasbeeh/presentation/overlay/floating_tasbeeh_overlay.dart` | Its widget tree is replaced by `FloatingMisbaha` |
| `tasbeeh/presentation/overlay/tasbeeh_overlay_app.dart` | Hosts it, and keeps handling messages and state |
| `tasbeeh/presentation/overlay/overlay_dimensions.dart`, `application/tasbeeh_overlay_layout_controller.dart` | Still resize and move the window; sizes now come from `onWindow` |
| `application/tasbeeh_overlay_messenger.dart`, `tasbeeh_overlay_launcher.dart`, `tasbeeh_controller.dart` | Unchanged |

The old inactivity timer and the old collapse/expand calls must go: the new widget has its own, and two would fight.

```dart
import 'package:tasbeh/features/floating_misbaha/floating_misbaha.dart';

FloatingMisbaha(
  count: state.count,
  target: state.target,              // 0 = no goal
  phrases: phrases,                  // the same list the misbaha page offers
  phrase: phraseIndex,
  dark: isDark,
  style: beadStyle,                  // the bead saved in شكل السبحة
  side: side,                        // existing floatingSide
  scale: settings.sizeScale,
  handleOpacity: settings.collapsedHandleOpacity,
  restAfter: autoHideDelay,          // Duration.zero = never
  vibration: vibration,
  onCount: (n) {},                   // one tap: use the existing increment call
  onReset: (cleared) {},
  onUndo: (restored) {},             // the reset was a mistake: put it back
  onPhrase: (index) {},
  onOpenApp: () {},
  onClose: () {},                    // stop the overlay service
  onWindow: (window) async => shift, // see below
  windowPosition: () async => offset,// see below
)
```

## The three things to get right

**1. The window size (`onWindow`).** The window must be exactly as big as what is drawn, or it blocks touches on the app behind it.

| Mode | Width x height | Anchor |
|---|---|---|
| rest | 40 x 84 | 42 |
| count | 112 x 112 | 56 |
| open | 240 x 294 | 116 |

Values are logical pixels and already include `scale`. When called:

- Resize the window, docked to the same screen edge with no margin.
- Keep the anchor point (measured from the top of the window) at the same height on the screen: `newTop = beadScreenY - window.anchor`.
- `beadScreenY` is where the bead is. Remember it; change it only when the user drags.
- For `open`, clamp `newTop` so the whole window stays on the screen, and return `clampedTop - newTop`. Otherwise return 0.
- Complete the future after the native calls finish. The widget waits for it before growing, and asks to shrink only after its motion ends.

`flutter_overlay_window` mixes dp and px between calls: check the units on a real device.

**2. Dragging (`windowPosition`).** When the system drags the window, the finger never moves *inside* it, so Flutter sees a still finger: a drag would count or open. Pass `windowPosition` (the package's `getOverlayPosition`) and the widget tells them apart. Keep the existing native drag and snap to an edge, and update `side` and `beadScreenY` when the drag ends.

**3. Counting.** The widget shows a tap at once and then calls `onCount`. Keep the existing increment path with its operation ids and queue. Send **one increment per call**; do not overwrite the stored total with `n`. Pass the confirmed count back through `count`; a late confirmation is ignored on screen. After the goal is reached, the next tap calls `onCount(1)`. If the app's counter keeps growing past the goal, pass the count inside the current round.

## Settings screen

`sizeScale`, the handle opacity, the side and the auto-hide delay still work. "حجم المقبض الجانبي", "لون المقبض", "حجم رقم العداد" and the overlay mode no longer change anything, because the handle is now the bead itself. **Ask the owner before removing them.**

## Files

| File | Role |
|---|---|
| `domain/floating_motion.dart` | Every size and duration. Pure Dart |
| `presentation/floating_misbaha_controller.dart` | Modes, counting, undo, idle timer, one `Ticker` that stops when still |
| `presentation/floating_misbaha_painter.dart` | Bead, ring, small misbaha, number |
| `presentation/floating_misbaha_view.dart` | The widget, touch handling, dhikr line, buttons |

## Check

`flutter analyze`, `flutter test test/features/floating_misbaha`, then on a real phone, over another app:

- [ ] Resting: only half a bead; touches right next to it reach the app behind
- [ ] First tap wakes it and does not count; then every tap counts, also 5 taps a second
- [ ] No jump or flicker when the window changes size (watch the bead: it must not move)
- [ ] Long press opens it; lifting the finger does not count
- [ ] Dragging never counts and never opens; it snaps to the edge; works on both edges
- [ ] Opening near the top and the bottom of the screen keeps it whole
- [ ] Goal reached: ring full, light runs round the beads; next tap starts at 1
- [ ] Reset, then the same button undoes it
- [ ] Goals 3, 33, 100 and none; total in the app equals the number of taps
- [ ] Returns to the edge by itself; the total is right after the app was closed
- [ ] Light and dark, every bead style, size setting at both ends
