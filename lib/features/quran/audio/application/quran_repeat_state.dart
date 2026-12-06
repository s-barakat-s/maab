import 'package:meta/meta.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';

enum QuranMemorizationPhase { listening, userResponse }

@Deprecated('Use independent Ayah/range additional-repeat values.')
enum QuranRepeatMode { none, eachAyah, activeRange }

const quranQuickAdditionalRepeats = <int>[0, 1, 2, 3];
const quranMaximumAdditionalRepeats = 99;
@Deprecated('Use additional-repeat values; these are legacy total counts.')
const quranRepeatCounts = <int>[1, 3, 5, 10];

@immutable
final class QuranRepeatState {
  const QuranRepeatState({
    int? ayahAdditionalRepeats,
    int? rangeAdditionalRepeats,
    int? currentAyahIteration,
    int currentRangeCycle = 1,
    this.currentAyah,
    this.currentRangeIndex = 0,
    this.repeatAfterMe = false,
    this.customAyahAdditionalRepeats,
    this.customRangeAdditionalRepeats,
    this.phase = QuranMemorizationPhase.listening,
    this.responseDuration = Duration.zero,
    this.remainingResponseTime = Duration.zero,
    @Deprecated('Use independent repeat values.') QuranRepeatMode? mode,
    @Deprecated('Use additional-repeat values.') int? totalPlayCount,
    @Deprecated('Use currentAyahIteration/currentRangeCycle.')
    int? currentIteration,
  }) : ayahAdditionalRepeats =
           ayahAdditionalRepeats ??
           (mode == QuranRepeatMode.eachAyah ? (totalPlayCount ?? 1) - 1 : 0),
       rangeAdditionalRepeats =
           rangeAdditionalRepeats ??
           (mode == QuranRepeatMode.activeRange
               ? (totalPlayCount ?? 1) - 1
               : 0),
       currentAyahIteration =
           currentAyahIteration ??
           (mode == QuranRepeatMode.eachAyah ? currentIteration ?? 1 : 1),
       currentRangeCycle = mode == QuranRepeatMode.activeRange
           ? currentIteration ?? currentRangeCycle
           : currentRangeCycle;

  final int ayahAdditionalRepeats;
  final int rangeAdditionalRepeats;
  final int currentAyahIteration;
  final int currentRangeCycle;
  final AyahKey? currentAyah;
  final int currentRangeIndex;
  final bool repeatAfterMe;
  final int? customAyahAdditionalRepeats;
  final int? customRangeAdditionalRepeats;
  final QuranMemorizationPhase phase;
  final Duration responseDuration;
  final Duration remainingResponseTime;

  int get ayahTotalPlays => ayahAdditionalRepeats + 1;
  int get rangeTotalCycles => rangeAdditionalRepeats + 1;
  bool get hasRepetition =>
      ayahAdditionalRepeats > 0 || rangeAdditionalRepeats > 0;
  bool get isResponding => phase == QuranMemorizationPhase.userResponse;

  @Deprecated('Read independent repeat values.')
  QuranRepeatMode get mode => ayahAdditionalRepeats > 0
      ? QuranRepeatMode.eachAyah
      : rangeAdditionalRepeats > 0
      ? QuranRepeatMode.activeRange
      : QuranRepeatMode.none;
  @Deprecated('Read ayahTotalPlays/rangeTotalCycles.')
  int get totalPlayCount =>
      mode == QuranRepeatMode.activeRange ? rangeTotalCycles : ayahTotalPlays;
  @Deprecated('Read currentAyahIteration/currentRangeCycle.')
  int get currentIteration => mode == QuranRepeatMode.activeRange
      ? currentRangeCycle
      : currentAyahIteration;
  @Deprecated('Read hasRepetition.')
  bool get isEnabled => hasRepetition;

  QuranRepeatState copyWith({
    int? ayahAdditionalRepeats,
    int? rangeAdditionalRepeats,
    int? currentAyahIteration,
    int? currentRangeCycle,
    AyahKey? currentAyah,
    int? currentRangeIndex,
    bool? repeatAfterMe,
    int? customAyahAdditionalRepeats,
    int? customRangeAdditionalRepeats,
    QuranMemorizationPhase? phase,
    Duration? responseDuration,
    Duration? remainingResponseTime,
  }) => QuranRepeatState(
    ayahAdditionalRepeats: ayahAdditionalRepeats ?? this.ayahAdditionalRepeats,
    rangeAdditionalRepeats:
        rangeAdditionalRepeats ?? this.rangeAdditionalRepeats,
    currentAyahIteration: currentAyahIteration ?? this.currentAyahIteration,
    currentRangeCycle: currentRangeCycle ?? this.currentRangeCycle,
    currentAyah: currentAyah ?? this.currentAyah,
    currentRangeIndex: currentRangeIndex ?? this.currentRangeIndex,
    repeatAfterMe: repeatAfterMe ?? this.repeatAfterMe,
    customAyahAdditionalRepeats:
        customAyahAdditionalRepeats ?? this.customAyahAdditionalRepeats,
    customRangeAdditionalRepeats:
        customRangeAdditionalRepeats ?? this.customRangeAdditionalRepeats,
    phase: phase ?? this.phase,
    responseDuration: responseDuration ?? this.responseDuration,
    remainingResponseTime: remainingResponseTime ?? this.remainingResponseTime,
  );
}

abstract interface class QuranMemorizationControls {
  QuranRepeatState get repeatState;
  Future<void> setAyahAdditionalRepeats(int value);
  Future<void> setRangeAdditionalRepeats(int value);
  Future<void> setRepeatAfterMe(bool enabled);
  @Deprecated('Use the independent repeat setters.')
  Future<void> configureRepeat(QuranRepeatMode mode, int totalPlayCount);
}

typedef QuranResponseDelayFactory = QuranResponseDelay Function();

abstract interface class QuranResponseDelay {
  Future<bool> wait(
    Duration duration, {
    required void Function(Duration remaining) onRemaining,
  });
  void pause();
  void resume();
  void cancel();
}
