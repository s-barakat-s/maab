import 'package:flutter/foundation.dart';
import 'package:tasbeh/features/adhan/domain/adhan_day.dart';

enum AdhanAlertMode {
  full('أذان كامل'),
  short('تنبيه قصير'),
  silent('صامت');

  const AdhanAlertMode(this.label);

  final String label;
}

/// How one prayer calls.
@immutable
class AdhanAlert {
  const AdhanAlert({
    this.mode = AdhanAlertMode.full,
    this.voice = 0,
    this.reminder = 10,
    this.iqama = false,
  });

  final AdhanAlertMode mode;

  /// Index in [AdhanAlerts.voices].
  final int voice;

  /// Minutes before the adhan; 0 means no reminder.
  final int reminder;
  final bool iqama;

  bool get audible => mode != AdhanAlertMode.silent;

  AdhanAlert copyWith({
    AdhanAlertMode? mode,
    int? voice,
    int? reminder,
    bool? iqama,
  }) => AdhanAlert(
    mode: mode ?? this.mode,
    voice: voice ?? this.voice,
    reminder: reminder ?? this.reminder,
    iqama: iqama ?? this.iqama,
  );
}

/// The choices of the alert pages. They live in memory only: saving them and
/// scheduling the notifications belong to the app's backend.
class AdhanAlerts extends ChangeNotifier {
  final _alerts = List.filled(AdhanPrayer.values.length, const AdhanAlert());
  final _audible = List.filled(AdhanPrayer.values.length, AdhanAlertMode.full);

  /// Placeholder names until the real recordings are added.
  static const voices = [
    'محمد رفعت',
    'عبدالباسط عبدالصمد',
    'محمود خليل الحصري',
  ];

  static const reminders = [0, 5, 10, 15, 20];

  AdhanAlert of(int prayer) => _alerts[prayer];

  void update(int prayer, AdhanAlert alert) {
    _alerts[prayer] = alert;
    if (alert.audible) _audible[prayer] = alert.mode;
    notifyListeners();
  }

  /// The switch in the list: silent, or back to the last sound chosen.
  void toggle(int prayer) => update(
    prayer,
    _alerts[prayer].copyWith(
      mode: _alerts[prayer].audible ? AdhanAlertMode.silent : _audible[prayer],
    ),
  );

  /// The reminder shared by all five, or null when they differ.
  int? get commonReminder =>
      _alerts.every((alert) => alert.reminder == _alerts.first.reminder)
      ? _alerts.first.reminder
      : null;

  void remindAll(int minutes) {
    for (var i = 0; i < _alerts.length; i++) {
      _alerts[i] = _alerts[i].copyWith(reminder: minutes);
    }
    notifyListeners();
  }
}
