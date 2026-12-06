import 'package:flutter/foundation.dart';
import 'package:tasbeh/features/quran/audio/application/quran_repeat_state.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';

/// The narrowly scoped Quran playback state consumed by Mushaf renderers.
///
/// This is intentionally independent from position/countdown updates so a
/// visible page repaints only when its Ayah or presentation phase changes.
@immutable
final class QuranLiveHighlight {
  const QuranLiveHighlight({
    required this.ayahKey,
    required this.memorizationPhase,
    required this.paused,
  });

  final AyahKey ayahKey;
  final QuranMemorizationPhase memorizationPhase;
  final bool paused;

  bool get isUserResponse =>
      memorizationPhase == QuranMemorizationPhase.userResponse;

  @override
  bool operator ==(Object other) =>
      other is QuranLiveHighlight &&
      other.ayahKey == ayahKey &&
      other.memorizationPhase == memorizationPhase &&
      other.paused == paused;

  @override
  int get hashCode => Object.hash(ayahKey, memorizationPhase, paused);
}

abstract interface class QuranLiveHighlightSource {
  ValueListenable<QuranLiveHighlight?> get liveHighlightListenable;
}
