# Adhkar strand integration

The approved reader opens from the existing focus reader's options under سبحة الأذكار. This additional entry preserves the existing reading, list, audio and details flows. Back returns to the existing reader, including virtue, sources, instructions and custom collections.

## Created files

- assets/fonts/mushaf/UthmanicHafs1Ver18.ttf
- lib/features/adhkar_strand/adhkar_strand.dart
- lib/features/adhkar_strand/data/maab_wird_session.dart
- lib/features/adhkar_strand/data/mushaf_fonts.dart
- lib/features/adhkar_strand/data/mushaf_passages.dart
- lib/features/adhkar_strand/data/wird_from_json.dart
- lib/features/adhkar_strand/domain/mushaf_passage.dart
- lib/features/adhkar_strand/domain/strand_motion.dart
- lib/features/adhkar_strand/domain/wird.dart
- lib/features/adhkar_strand/presentation/controllers/wird_controller.dart
- lib/features/adhkar_strand/presentation/painters/strand_painter.dart
- lib/features/adhkar_strand/presentation/screens/wird_screen.dart
- lib/features/adhkar_strand/presentation/widgets/bead_picker_sheet.dart
- lib/features/adhkar_strand/presentation/widgets/dhikr_text.dart
- test/features/adhkar_strand/adhkar_strand_test.dart
- test/features/adhkar_strand/maab_wird_session_test.dart

## Modified existing files

- lib/features/adhkar/presentation/screens/wird_reader_screen.dart
- lib/features/adhkar/presentation/widgets/reader/focus_reader_view.dart
- pubspec.yaml

## Integration

MaabWirdSession uses the app's resolved normalized entities through the supplied wirdStep adapter. Canonical JSON equivalence is tested against wirdFromJson for morning, evening, after-prayer and sleep. Custom ordering, repetition overrides and added items use the resolved category. Cycle-qualified IDs preserve the existing persistence keys. Consecutive compound parts share one slot.

Progress callbacks are serialized into WirdReaderController. Replayed callbacks consume only repetitions beyond persisted progress. Count-zero navigation callbacks update the reading cursor without resetting counts. Existing completion recording updates Daily Wird through that controller. onFinished waits for those writes. Restart uses the existing reader restart.

The supplied WirdController and WirdScreen gained optional countForStep and onRestart integration hooks. These restore partially read items when navigating and reset the existing saved session when explicitly repeating a completed Wird. Motion timings and easing were retained. Other installed source differences are formatting and braces required by the app's lint rules.

Part 1 assets and shared widgets are reused. No dependencies, duplicate beads or alternative painters were added.

## Fonts

The exact supplied UthmanicHafs1Ver18.ttf is registered only as an asset under assets/fonts/mushaf/. The supplied MushafFonts loader registers UthmanicHafs dynamically. DhikrText retains Amiri punctuation fallback, already declared by the app.

Optional QCF4_Hafs_04_W.ttf and QCF4_Hafs_47_W.ttf were neither downloaded nor copied. Automatic detection remains intact. The included Hafs font is the fallback.

## Verification

- Reviewed all three supplied MP4 references with Video Understanding.
- Formatting completed.
- All 10 tests in test/features/adhkar_strand passed.
- All 6 existing adhkar_focus_phase1 tests passed.
- Targeted analysis of installed source and tests passed.
- Full flutter analyze was executed and failed. It includes the uninstalled maab-adhkar reference copy, whose Part 1 relative imports do not resolve there, and unrelated existing Quran test errors at test/features/quran/quran_text_mode_test.dart:181. Five lint infos in the installed package were then corrected. Those unrelated files were not changed.
- No physical mobile device was connected. Only an emulator and desktop/web targets were available. Real-device profile verification was not performed.

## Remaining items

The text issues documented by the package for seen-ar-morning-007, seen-ar-evening-008 and seen-ar-evening-026 remain unchanged pending trusted-source verification. The supplied adapter's Ayat al-Kursi ID handling is retained and tested through canonical equivalence.

QCF4 installation requires the owner's applicable permission. The included fallback works without that decision. No reader features were removed.
