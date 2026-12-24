# Floating Misbaha integration

The actual overlay entry point remains main.dart -> TasbeehOverlayApp. Its state host now mounts the supplied FloatingMisbaha directly. The old capsule/handle widget remains on disk but is no longer instantiated by the overlay host. The old host inactivity timer and collapse/expand UI paths were removed so the supplied controller is the only animation and idle authority.

## Original implementation

The five Dart files under lib/features/floating_misbaha were copied from maab-floating. Original sizes, geometry, easing, durations, painter, buttons and gesture handling were retained. The view gained an optional onDragEnd callback so native edge snapping can update the existing side preference. Shared Part 1 PNGs, maths, theme and widgets are reused. No assets, fonts, dependencies or parallel activity counters were introduced.

The shared TasbeehTheme currently uses Maab's existing IBM Plex Sans Arabic number font, plus the Thmanyah families. This pre-existing shared-theme choice was retained. The standalone Tasbeeh presentation was not changed.

## Window and service

The patched plugin's updateOverlayLayout accepts physical pixels, while getOverlayPosition returns logical coordinates. FloatingWindowLayout performs that conversion explicitly. All new windows use topLeft gravity and physical edge coordinates, which also match the plugin's existing native auto-snap calculation.

Rest/count/open sizes come from FloatingWindow. The bead's screen anchor is retained across resizing. Opening is clamped vertically and returns its clamp shift to the original animation. Drag completion reads the snapped native position, updates the anchor and persists the selected edge. No transparent full-screen overlay is used.

The rendered scale is bounded by the available display size so a 240 x 294 open panel remains fully visible even when the saved size setting is 2.2 on a narrow phone. The saved value is preserved.

The Android overlay plugin gained openMainApp using the application's existing launch intent. Permission handling, foreground service and native drag/snap remain in use.

## Counting and persistence

Every onCount call submits exactly one existing idempotent increment operation. The widget's displayed number is never written as the lifetime total. A cumulative session is mapped into its optional visual goal round. Without a saved goal, continuous sessions use unlimited counting.

Reset, restore-reset and phrase selection extend the existing operation processor and serialized recording queue. Session reset/restore leave lifetime totals, daily activity records and Daily Wird accounting unchanged. Late accepted increment states use the existing sequence/revision guards. The supplied widget retains its optimistic display acknowledgement behavior.

Saved bead style uses the existing appearance repository, including lapis -> sapphire mapping. Its reload method refreshes the existing preferences across Flutter engines. Custom phrases use the existing phrase repository. Size, side, handle opacity, vibration and auto-hide delay remain connected.

All old settings remain present. Legacy handle color/geometry, counter size and overlay-mode appearance controls do not change the new bead-based design. Nothing was deleted from the settings screen.

## Changed/created source files

Created:
- lib/features/floating_misbaha/domain/floating_motion.dart
- lib/features/floating_misbaha/floating_misbaha.dart
- lib/features/floating_misbaha/presentation/floating_misbaha_controller.dart
- lib/features/floating_misbaha/presentation/floating_misbaha_painter.dart
- lib/features/floating_misbaha/presentation/floating_misbaha_view.dart
- lib/features/tasbeeh/presentation/overlay/floating_window_layout.dart
- test/features/floating_misbaha/floating_motion_test.dart
- test/features/floating_misbaha/floating_integration_test.dart

Modified:
- lib/features/tasbeeh/presentation/overlay/tasbeeh_overlay_app.dart
- lib/features/tasbeeh/application/tasbeeh_overlay_launcher.dart
- lib/features/tasbeeh/application/tasbeeh_overlay_messenger.dart
- lib/features/tasbeeh/application/tasbeeh_recording_service.dart
- lib/features/tasbeeh/application/tasbeeh_controller.dart
- lib/features/tasbeeh/data/repositories/tasbeeh_appearance_repository.dart
- packages/flutter_overlay_window/android/src/main/java/flutter/overlay/window/flutter_overlay_window/FlutterOverlayWindowPlugin.java

## Verification

- Read the supplied start document, AGENTS.md and ANIMATION.md, and inspected both supplied MP4 references.
- Formatting completed.
- Targeted Dart analysis passed with no issues.
- 32 focused tests passed across floating_misbaha, overlay synchronization, activity recording and state ownership.
- Tests cover goals 0/3/33/100, rapid taps, late acknowledgements within the supplied controller's acknowledgement buffer, reset/restore deduplication, phrase selection, native pixel conversion, both edges, scale limits, opening clamps, first-tap wake, long press and native-drag suppression.
- The actual TasbeehOverlayApp host is tested to mount FloatingMisbaha and request the correct native window size.
- The patched Android overlay plugin compiled successfully using :flutter_overlay_window:compileDebugJavaWithJavac --offline. No full application build or app/emulator launch was performed.
- Six PNGs in this directory capture the actual Flutter widget at rest/count/open, light and dark. They are widget-test captures, not screenshots of the Android service over another app.
- Physical-phone overlay checks for click-through bounds, native drag, edge snapping and resize flicker remain unverified.

## Runtime visibility correction

The user reproduced an active service with no visible overlay. Android window inspection showed a 0 x 0 application-overlay window, and Flutter logs confirmed updateOverlayLayout requests with width=0 and height=0.

The cause was using View.display.size in a secondary Flutter engine, where Android can provide a zero-sized Flutter Display. Both startup and subsequent resizing now use a native getOverlayDisplayMetrics call backed by WindowManager DisplayMetrics. The host caches these real screen dimensions and density for scale, docking, clamping and dragging. Invalid native metrics are rejected instead of creating a zero-sized window.

A regression test explicitly sets the Flutter display size to zero while returning native 1080 x 2400 / 2.625 metrics. The overlay host requests 105 x 221 physical pixels and mounts the original FloatingMisbaha. All 13 floating tests passed, and targeted analysis is clean.

One corrected debug APK was built and installed on the existing emulator with app data preserved. The floating service was started through the settings screen and the native window was observed at nonzero sizes. runtime-fixed-open.png captures the actual open overlay visible over the app's settings. This is an Android emulator capture, not a widget-test image. Physical-phone verification remains outstanding.
