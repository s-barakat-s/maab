# Maab Tasbeeh + Adhkar — Phase 1 visual references

These are concept screenshots and one designer animation demonstration, NOT production assets.

01,03: Main Tasbeeh counter, dark/light.
02,06: Bead appearance and count selection sheet, dark/light.
04,05: Completion presentation, dark/light.
07,08: Morning Adhkar reader concept, light/dark.
09: Tasbeeh bead animation reference.

## Confirmed product decisions
- Count one tasbeeh per single tap on any noninteractive area; buttons and all interactive controls must never increment.
- A goal is OPTIONAL. Without an active goal, counting continues without forced completion.
- With an active goal, goal completion can show the designed completion state.
- Light/dark appearance follows the existing Maab app theme.
- Maintain existing persisted counters, user settings, existing Tasbeeh floating overlay cross-engine synchronization, Adhkar progress, Daily Wird linkage, audio and verified religious data.

## Scope for Phase 1
Implement native Flutter UI and real state wiring only; use clean placeholders for premium glass beads/rope/tassel if source assets are not yet available. Do not approximate or fake the complex bead-motion animation now. Prepare a replaceable rendering/motion interface and integrate assets in Phase 2.
The main Home's first three sections, tab shell and other features are out of scope.
