# Adhkar Strand runtime visual audit

## Observed result

The existing Android emulator initially displayed the legacy Focus reader. Its cream background, large text, static decorative beads, audio button and lack of the top bead strand identified `_FocusReaderView` inside `WirdReaderScreen`.

Tapping the title opened `_FocusOptions`. Selecting سبحة الأذكار returned `_FocusAction.strand`, invoked `_openStrand`, and pushed `Scaffold > SafeArea > SizedBox.expand > adhkar_strand.WirdScreen` through MaterialPageRoute. The actual Android screen then displayed the supplied green background, top wird strand, original reading arc, dynamic bead artwork and original navigation. The route failure was not reproduced on that exact path.

The previous integration deliberately retained the old Focus reader as the default and added Claude's reader as a separate option. It did not replace the default Focus reader. This explains the old design observed before selecting the option. A once-only dhikr in the supplied reader intentionally shows string without reading beads. This was also verified on the running screen.

## Source comparison

- Main composition, top strand, reading arc, original text layout, status, navigation, picker and completion branches remain installed.
- `domain/strand_motion.dart` retains the original geometry, timing and easing. Its import resolves the existing Part 1 implementation. Other differences are formatting.
- `presentation/painters/strand_painter.dart` retains the supplied rendering. Differences are formatting and braces for lint compliance.
- `presentation/controllers/wird_controller.dart` retains the supplied ticker and timelines. The added countForStep hook restores persisted partial counts on navigation.
- `presentation/screens/wird_screen.dart` retains the supplied composition. Added countForStep/onRestart hooks connect saved progress and explicit repeat to Maab.
- DhikrText, MushafFonts, Mushaf passages and bead picker retain the supplied implementations. No replacement animation engine or missing original UI branch was found.
- The older reader's static decorative beads belong to its own Focus view. They are not used by StrandPainter.

## Runtime assets and freshness

The installed base.apk SHA-256 matched build/app/outputs/flutter-apk/app-debug.apk exactly:

`d9e6cd89fbbb65069d136e8f298a6ca6af2c0f6e6ee91670e73d62469f9f3c3d`

The installed APK contains all 14 original bead/imam PNGs, UthmanicHafs1Ver18.ttf and Amiri-Regular.ttf, each matching the workspace bytes. The running reader displayed those beads and Hafs text. No missing-asset/font exception appeared in the inspected recent log window. The supplied automatic QCF4 detection remains in place, with the included Hafs fallback used. No restart, rebuild or emulator launch was required to display the original route.

## Captures

- runtime-before-focus.png shows the legacy Focus reader before choosing the strand option.
- runtime-strand-three.png is an actual Android emulator screenshot of the supplied three-repeat reader.
- runtime-strand-picker.png shows the supplied picker open on the emulator.
- runtime-reference-comparison.png places Claude's 01_three_times_light.png at left and the actual Android capture at right. Both panels preserve aspect ratio.

The comparison is intentionally not pixel-identical. Claude's reference is morning, amber, one repetition consumed, printed-Mushaf font and a 390x844 design image. The running screen is evening, onyx, zero consumed, included Hafs fallback and a taller Android viewport with system bars. These are state/font/device differences, not omitted components.

## Changes and limits

No Dart, asset, font, animation, standalone Tasbeeh or navigation code was changed during this audit. Only this report and four PNG evidence files were created. Navigation was used without consuming repetitions, and the initial reading step was restored afterward.

Reading and picker states were observed on the existing Android emulator. Completion composition and timelines were compared in source, but full-Wird completion was not exercised on the running app to avoid changing recorded activity. No physical-device verification was performed.

Changing which screen Focus opens by default remains a product/navigation decision. This audit leaves the existing functionality intact and does not silently replace it.
