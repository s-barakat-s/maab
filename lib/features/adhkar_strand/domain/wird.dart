import 'mushaf_passage.dart';

/// One thing to read and how many times. A compound dhikr (33 + 33 + 33 after
/// prayer) is several steps that share the same [slot] on the wird strand.
class WirdStep {
  const WirdStep({
    required this.id,
    required this.text,
    required this.count,
    required this.slot,
    this.passage,
    this.lead,
    this.round = 1,
    this.rounds = 1,
  }) : assert(count > 0);

  /// The app's own id for this dhikr, or for this step of a compound one.
  final String id;

  /// Plain text; also what screen readers say.
  final String text;
  final int count;

  /// Which bead of the wird strand this step belongs to, from 0.
  final int slot;

  /// Set when the dhikr is Quran: it is then drawn from the mushaf, not [text].
  final MushafPassage? passage;

  /// Isti'adha or basmala shown above [passage].
  final String? lead;

  /// A compound dhikr can be repeated as a whole, like the three suras read
  /// three times before sleep.
  final int round, rounds;
}

class Wird {
  Wird(this.title, this.steps)
    : assert(steps.isNotEmpty),
      slots = steps.last.slot + 1;

  final String title;
  final List<WirdStep> steps;

  /// Number of beads on the wird strand.
  final int slots;

  bool endsSlot(int i) =>
      i == steps.length - 1 || steps[i + 1].slot != steps[i].slot;
}
