import 'package:tasbeh/features/radio/application/radio_sleep_timer.dart';
import 'package:tasbeh/features/radio/domain/radio_playback_state.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';

/// Concise localized remaining-time label for LCD, full player, and mini
/// player surfaces; derived from the authoritative timer state, never
/// from a second countdown engine.
String radioSleepRemainingLabel(RadioSleepTimer timer) {
  if (!timer.isActive) return '';
  final remaining = timer.remaining;
  final minutes = remaining.inMinutes;
  final seconds = remaining.inSeconds % 60;
  return 'إيقاف تلقائي بعد $minutes:'
      '${seconds.toString().padLeft(2, '0')}';
}


String radioPlaybackLabel(RadioPlaybackState state) => switch (state.status) {
  RadioPlaybackStatus.idle => 'اختر إذاعة',
  RadioPlaybackStatus.connecting => 'جاري الاتصال',
  RadioPlaybackStatus.buffering => 'جاري تحميل البث',
  RadioPlaybackStatus.playing => 'بث مباشر',
  RadioPlaybackStatus.paused => 'متوقف مؤقتًا',
  RadioPlaybackStatus.reconnecting =>
    'جاري إعادة الاتصال · المحاولة ${state.reconnectAttempt} من ${state.maximumReconnectAttempts}',
  RadioPlaybackStatus.stopped => 'جاهز للاستماع',
  RadioPlaybackStatus.error => _failureLabel(state.failure),
};

String _failureLabel(RadioPlaybackFailure? failure) => switch (failure) {
  RadioUnexpectedCompletionFailure() => 'انقطع البث',
  RadioStationUnavailableFailure() => 'الإذاعة غير متاحة',
  RadioInvalidStreamFailure() => 'تعذر تشغيل الإذاعة',
  RadioLiveUnsupportedFailure() => 'تعذر تشغيل الإذاعة',
  RadioStartupTimeoutFailure() => 'تعذر تشغيل الإذاعة',
  RadioStreamFailure() => 'انقطع البث',
  RadioBufferingTimeoutFailure() => 'انقطع البث',
  RadioPlayerStopFailure() => 'تعذر تشغيل الإذاعة',
  RadioNetworkPolicyFailure() => 'توقف البث لأن اتصال Wi-Fi غير متاح',
  null => 'تعذر تشغيل الإذاعة',
};

String? radioStationMetadata(RadioStation station) {
  final reciter = station.reciterName?.trim();
  final riwayah = station.riwayahName?.trim();
  final parts = <String>[];
  if (reciter != null && reciter.isNotEmpty && reciter != radioStationDisplayName(station)) {
    parts.add(radioCleanDisplayText(reciter));
  }
  if (riwayah != null && riwayah.isNotEmpty) {
    parts.add(radioCleanDisplayText(riwayah));
  }
  if (parts.isEmpty) return null;
  return parts.join(' · ');
}

String radioPresetShortName(RadioStation station) {
  final reciter = station.reciterName?.trim();
  final source = reciter == null || reciter.isEmpty ? radioStationDisplayName(station) : radioCleanDisplayText(reciter);
  const removable = <String>['الشيخ ', 'القارئ ', 'إذاعة ', 'القرآن الكريم - '];
  var result = source;
  for (final prefix in removable) {
    if (result.startsWith(prefix)) result = result.substring(prefix.length);
  }
  return result;
}

/// Unified display-name cleanup for every radio surface.
///
/// Provider names are preserved unchanged in the model; only what the
/// user sees is cleaned: decorative markers around a name (for example
/// `***قصص الأنبياء***`) never reach the screen.
String radioCleanDisplayText(String value) {
  var result = value.trim();
  result = result.replaceAll(RegExp(r'^[\*\-\u2022\s]+'), '');
  result = result.replaceAll(RegExp(r'[\*\-\u2022\s]+$'), '');
  return result.trim();
}

/// The station name as shown to the user on every radio surface.
String radioStationDisplayName(RadioStation station) =>
    radioCleanDisplayText(station.name);

/// Display name for a station that may not resolve, or null.
String? radioStationDisplayNameOrNull(RadioStation? station) =>
    station == null ? null : radioStationDisplayName(station);
