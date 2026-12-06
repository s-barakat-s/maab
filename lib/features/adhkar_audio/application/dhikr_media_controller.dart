import 'package:flutter/foundation.dart';
import 'package:tasbeh/app/audio/application_media_controller.dart';
import 'package:tasbeh/features/adhkar_audio/application/dhikr_audio_controller.dart';
import 'package:tasbeh/features/adhkar_audio/domain/dhikr_audio.dart';

/// Adapts Adhkar-specific playback policy to the shared platform media owner.
final class DhikrMediaController implements ApplicationMediaController {
  DhikrMediaController(this.controller);

  final DhikrAudioController controller;

  @override
  void addListener(VoidCallback listener) => controller.addListener(listener);

  @override
  void removeListener(VoidCallback listener) =>
      controller.removeListener(listener);

  @override
  bool get isActive => controller.isActive;

  @override
  bool get isPlaying => controller.status == DhikrPlaybackStatus.playing;

  @override
  ValueListenable<Duration> get positionListenable =>
      controller.mediaPositionListenable;

  @override
  double get speed => controller.speed;

  @override
  ApplicationMediaCapabilities get capabilities => ApplicationMediaCapabilities(
    canPlay: controller.status == DhikrPlaybackStatus.paused,
    canPause: controller.status == DhikrPlaybackStatus.playing,
    canStop: controller.isActive,
    canSkipToPrevious: controller.canSkipToPrevious,
    canSkipToNext: controller.canSkipToNext,
    canSeek: controller.canSeekCurrent,
    canSetSpeed: controller.isActive,
  );

  @override
  ApplicationMediaMetadata? get metadata {
    final item = controller.currentMediaQueueItem;
    final id = item?.id ?? controller.currentDhikrId;
    if (id == null) return null;
    return ApplicationMediaMetadata(
      id: id,
      title:
          item?.title ??
          'ذكر ${controller.currentRepeatNumber} من '
              '${controller.totalRepeatCount}',
      album: controller.phase == DhikrPlaybackPhase.repeatSilence
          ? 'حان وقت الترديد'
          : 'maab — الأذكار',
      artist: controller.selectedReciterName,
      duration: item?.duration ?? controller.mediaDuration,
    );
  }

  @override
  List<ApplicationMediaMetadata> get queue => [
    for (final item in controller.mediaQueue)
      ApplicationMediaMetadata(
        id: item.id,
        title: item.title,
        album: 'maab — الأذكار',
        artist: controller.selectedReciterName,
        duration: item.duration,
      ),
  ];

  @override
  int? get queueIndex => controller.mediaQueueIndex;

  @override
  Duration get position => controller.mediaPosition;

  @override
  Future<void> pause() => controller.pause();

  @override
  Future<void> play() => controller.resume();

  @override
  Future<void> seek(Duration position) => controller.seekCurrent(position);

  @override
  Future<void> setSpeed(double speed) => controller.setSpeed(speed);

  @override
  Future<void> skipToPrevious() => controller.skipToPrevious();

  @override
  Future<void> skipToNext() => controller.skip();

  @override
  Future<void> stop() => controller.stop();
}
