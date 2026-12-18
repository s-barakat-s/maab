/// Versioned Radio feature settings persisted under `radio.settings.v1`.
///
/// Values are user preferences only: they never describe an active playback
/// session, and an active session or sleep timer is never restored from
/// them after a process restart.
class RadioSettings {
  const RadioSettings({
    required this.wifiOnlyPlayback,
    required this.hapticFeedback,
    required this.sleepFadeOutDefault,
    required this.volume,
    required this.listeningStatsEnabled,
  });

  /// Approved defaults.
  static const RadioSettings defaults = RadioSettings(
    wifiOnlyPlayback: false,
    hapticFeedback: true,
    sleepFadeOutDefault: false,
    volume: 1.0,
    listeningStatsEnabled: true,
  );

  /// Radio startup and automatic reconnection are permitted only on an
  /// eligible current default Wi-Fi network.
  final bool wifiOnlyPlayback;

  /// Restrained haptic feedback on preset selection, tuning commit, and
  /// primary tactile controls.
  final bool hapticFeedback;

  /// Default state of the sleep-timer fade-out checkbox.
  final bool sleepFadeOutDefault;

  /// Radio-specific base playback volume in the range 0.0–1.0. Device-wide
  /// media volume is never touched.
  final double volume;

  /// Whether confirmed listening time continues to be collected. Disabling
  /// never deletes previously stored totals.
  final bool listeningStatsEnabled;

  RadioSettings copyWith({
    bool? wifiOnlyPlayback,
    bool? hapticFeedback,
    bool? sleepFadeOutDefault,
    double? volume,
    bool? listeningStatsEnabled,
  }) => RadioSettings(
    wifiOnlyPlayback: wifiOnlyPlayback ?? this.wifiOnlyPlayback,
    hapticFeedback: hapticFeedback ?? this.hapticFeedback,
    sleepFadeOutDefault: sleepFadeOutDefault ?? this.sleepFadeOutDefault,
    volume: volume ?? this.volume,
    listeningStatsEnabled: listeningStatsEnabled ?? this.listeningStatsEnabled,
  );
}
