# MAAB — Tasbeeh Video-First Animation Integration

The existing Phase 1 Tasbeeh / Adhkar implementation has functional state management, but its bead visuals and motion are not sufficiently faithful to the designer's animation.

**THIS IS A VIDEO-FIDELITY AND INTEGRATION TASK, NOT A NEW COUNTER IMPLEMENTATION.**

## Reference priority (non-negotiable)

1. **PRIMARY SOURCE OF TRUTH — `docs/design/tasbeeh_adhkar/09_tasbeeh_animation_reference.mp4`**: the exact intended choreography, bead motion, tassel movement, transitions, proportions, pacing, and completion sequence.
2. **VISUAL REFERENCE — `01`–`08` screenshots in the same folder**: full-screen layout, Arabic typography, controls, light/dark colors, styles and Adhkar integration.
3. **SECONDARY IMPLEMENTATION STARTER — `10_tasbeeh_animation_prototype.dart`**: working Flutter/CustomPainter geometry and drawing ideas. This prototype **is not 100% correct**. Reuse only what helps match the VIDEO; fix, rewrite, or replace its geometry and animation where necessary. Never elevate the Dart prototype above the video.
4. Existing Flutter app controllers, persisted state, recording/overlay/accounting rules: authority for functional behavior.

**Do not simply paste the prototype into the main app, and do not invent a new animation from scratch while ignoring it.** Inspect both the video and Dart source, then adapt the proven techniques to reproduce the VIDEO more faithfully.

## What the video actually shows (review it directly)

- Initially: a wide, oversized *partial* bead strand, clipped at both side edges, with glass-like emerald beads, a delicate golden connecting line, and a distinct gold-tassel/terminal moving with the strand. The selected Arabic dhikr is above; a large count is clearly **below the bead arc**.
- During counting (sample 30 → 31 → 32 → 33): each increment translates the beads along their common curved path. The terminal travels naturally. The tap is accepted instantly; motion remains fluid.
- **Only upon meeting an actual goal**: the bead arc expands/repositions, more of the strand comes into view, and it resolves continuously into a centered full circular misbaha. This is a continuous geometric transformation, not a crossfade between two static drawings. The gold terminal/tassel settles at the bottom.
- The original counter and selection controls fade away appropriately. The completed circle remains visible; then “تقبّل الله منك”, the completed repetitions and dhikr appear in the circle; then “الذكر التالي” and “مرة أخرى” appear below. Keep the cinematic order and relative rhythm of these events close to the video.
- Match scale and framing: initial beads are not a tiny centered arch; the closed circle fits the viewport with balanced padding and a visibly suspended tassel; bead size, spacing, shine, shadows and line delicacy should be guided by the video.

**Important:** The reference video illustrates 33 repetitions, but that is only its sample scenario. Do NOT hardcode 33 as either bead count or goal.

## Business rules already agreed

- User chooses **bead appearance AND bead count together** (33 / 99 / 100) in the existing appearance picker. These describe the visual strand.
- **Goal is separate and optional**, configured by the user or imposed by a specific Adhkar item/step from its canonical repetition requirement.
- **No goal:** infinite continuous session count. The gold terminal passes on each completed physical bead cycle (e.g., 33, 66, 99 with 33 beads) and counting proceeds 34, 35, 36… without the big completion animation, celebration, stop, or reset.
- **Goal exists:** at the actual goal count, play the video's full arc-to-circle completion animation. For example, 33 beads + goal 100 → the terminal passes at 33/66/99; full completion at 100. If goal and bead cycle coincide, completion choreography takes priority.
- In Adhkar Focus, use the **existing** `WirdReaderController` and each item's actual remaining repetitions (including sequence/composite semantics). Do not create a second Adhkar counter. Trigger item/step completion at the correct existing event, without prematurely completing the whole category.
- Tap anywhere on the non-interactive main Tasbeeh screen counts exactly once; controls do not count. Avoid drag/canceled-gesture double counts. Rapid taps must update authoritative numbers immediately, while visual animation can gracefully catch up.
- Respect existing global light/dark theme, Arabic text and RTL. Preserve session/daily/lifetime accounting, statistics, custom dhikr, reset/Undo rules, overlay synchronization, Daily Wird, audio, persistence and navigation.

## Implementation approach

1. Inspect the video and the existing adapted Phase 1 widgets. Identify why the current rendering fails to resemble the video, especially geometry, relative positioning, bead scale, tassel trajectory and completion timing.
2. Extract/adapt the `CustomPainter` math, bead gradients/gloss/shadows, connecting line and tassel from `10_tasbeeh_animation_prototype.dart` into a **reusable presentation component**. Correct prototype inaccuracies against the video; do not copy its standalone `main`, local `_count`, `_target = 33`, hardcoded text/layout, or screen-level gesture ownership.
3. Implement an animation timeline with distinct states: normal strand motion → (when goal reached) zoom/reflow to full circle → completion message → action buttons. All stages should coordinate on one authoritative controller state, without resetting recording state.
4. Refine the existing main Tasbeeh layout to match the screenshots: top navigation/stats, clear selected dhikr with previews, large bead arc, large count **below** arc, minimal instructions, and reference-like bottom controls. Preserve secondary actions via existing menus; never delete features to match the visuals.
5. Integrate the reusable visualization into the existing Adhkar Focus presentation only where safe; maintain its existing progress, Undo, playback and other reader modes. Do not redesign unrelated screens.
6. Support reduced motion, responsive viewport dimensions, and lifecycle disposal. Avoid broad rebuilds of expensive UI on every animation tick; keep painter invalidations scoped where feasible.

## Visual acceptance — more important than a green unit-test report

Judge against the VIDEO, not against the old Phase 1 rendering or the imperfect Dart prototype:

- Correct physical-looking curved strand and believable bead/tassel movement with every increment.
- Similar bead proportions, soft reflections, line and shadow treatment.
- Continuous arc → full-circle transformation with the correct center, scale and tassel alignment.
- Correct sequence and timing of counter fade, “تقبّل الله منك”, and completion buttons.
- No-goal counting never triggers the full transition, even when the bead cycle ends.
- Main Tasbeeh and Adhkar Focus remain connected to the preexisting logic with no duplicated state.

Designer-owned glass/tassel assets are still pending. Use the best existing painter-based visual approximation now; isolate materials so the final assets can be swapped later. **Missing assets are not a reason to settle for the current incorrect composition/motion.**

## Efficient verification

- Inspect only relevant files and the provided video.
- Make one focused implementation pass. Avoid broad refactors and repeated emulator/build cycles.
- Run targeted analysis and focused tests for counting, optional goals, visual cycles, controller ownership, and Adhkar progression.
- If visual capture is practical, perform **one** controlled device/emulator run and compare a normal-count frame, an in-transition frame and a completion frame with the video. Fix clearly visible mismatches; do not claim pixel-perfect success without such verification.
- Clearly report unverified device behavior or remaining missing-asset limitations. Keep the final summary short.

**Success = faithful motion from the designer VIDEO + safe reuse of Maab's actual Tasbeeh and Adhkar systems.**
