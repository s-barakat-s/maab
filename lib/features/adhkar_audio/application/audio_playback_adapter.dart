import 'package:tasbeh/app/audio/application_media_player.dart';
import 'package:tasbeh/features/adhkar_audio/domain/dhikr_audio.dart';

abstract interface class AudioPlaybackAdapter {
  Stream<Duration> get positionStream;
  Stream<Duration?> get durationStream;
  Future<Duration?> play(ResolvedDhikrAudio source);
  Future<void> seek(Duration position);
  Future<void> setSpeed(double speed);
  Future<void> pause();
  Future<void> resume();
  Future<void> stop();
  Future<void> dispose();
}

final class DhikrAudioPlaybackAdapter implements AudioPlaybackAdapter {
  DhikrAudioPlaybackAdapter({required ApplicationMediaPlayback player})
    : _player = player;

  final ApplicationMediaPlayback _player;

  @override
  Stream<Duration> get positionStream => _player.positionStream;

  @override
  Stream<Duration?> get durationStream => _player.durationStream;

  @override
  Future<Duration?> play(ResolvedDhikrAudio source) => _player.play(
    source.bundledAssetPath != null
        ? ApplicationMediaSource.asset(
            source.bundledAssetPath!,
            clipStart: source.clipStart,
            clipEnd: source.clipEnd,
          )
        : ApplicationMediaSource.file(
            source.file!.uri,
            clipStart: source.clipStart,
            clipEnd: source.clipEnd,
          ),
  );

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);

  @override
  Future<void> resume() => _player.resume();

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> dispose() => stop();
}
