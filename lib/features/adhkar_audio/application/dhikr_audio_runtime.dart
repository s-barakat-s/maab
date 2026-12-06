import 'package:tasbeh/app/audio/application_media_runtime.dart';
import 'package:tasbeh/features/adhkar_audio/application/audio_playback_adapter.dart';
import 'package:tasbeh/features/adhkar_audio/application/dhikr_audio_controller.dart';
import 'package:tasbeh/features/adhkar_audio/application/dhikr_audio_download_controller.dart';
import 'package:tasbeh/features/adhkar_audio/application/dhikr_media_controller.dart';
import 'package:tasbeh/features/adhkar_audio/data/dhikr_audio_file_store.dart';
import 'package:tasbeh/features/adhkar_audio/data/dhikr_audio_manifest_repository.dart';
import 'package:tasbeh/features/adhkar_audio/data/dhikr_audio_repository.dart';

class DhikrAudioRuntime {
  DhikrAudioRuntime._();

  static final instance = DhikrAudioRuntime._();
  Future<void>? _initialization;
  bool _isInitialized = false;

  late final DhikrAudioManifestRepository manifests;
  late final DhikrAudioFileStore files;
  late final DhikrAudioRepository repository;
  late final DhikrAudioController playback;
  late final DhikrAudioDownloadController downloads;
  late final DhikrMediaController mediaController;
  late final ApplicationMediaRuntime _mediaRuntime;

  bool get isInitialized => _isInitialized && _mediaRuntime.isInitialized;

  Future<void> initialize() {
    if (_isInitialized) return Future<void>.value();
    final pending = _initialization;
    if (pending != null) return pending;

    late final Future<void> initialization;
    initialization = _initialize().then(
      (_) => _isInitialized = true,
      onError: (Object error, StackTrace stackTrace) {
        if (identical(_initialization, initialization)) {
          _initialization = null;
        }
        Error.throwWithStackTrace(error, stackTrace);
      },
    );
    _initialization = initialization;
    return initialization;
  }

  Future<void> _initialize() async {
    final mediaRuntime = ApplicationMediaRuntime.instance;
    final initializedManifests = await DhikrAudioManifestRepository.load();
    final initializedFiles = DhikrAudioFileStore();
    final initializedRepository = DhikrAudioRepository(
      manifests: initializedManifests,
      files: initializedFiles,
    );
    late final DhikrMediaController initializedMediaController;
    final initializedPlayback = DhikrAudioController(
      repository: initializedRepository,
      manifests: initializedManifests,
      player: DhikrAudioPlaybackAdapter(player: mediaRuntime.playback),
      reserveMediaActivation: mediaRuntime.reserveActivation,
      activateMedia: (request) =>
          mediaRuntime.activateIfCurrent(initializedMediaController, request),
    );
    initializedMediaController = DhikrMediaController(initializedPlayback);
    final downloadBackend = BackgroundAudioDownloadBackend();
    final initializedDownloads = DhikrAudioDownloadController(
      manifests: initializedManifests,
      files: initializedFiles,
      backend: downloadBackend,
    );
    try {
      await Future.wait([
        initializedPlayback.initialize(),
        downloadBackend.initialize(),
        mediaRuntime.initialize(),
      ]);
    } catch (_) {
      initializedPlayback.dispose();
      rethrow;
    }
    manifests = initializedManifests;
    files = initializedFiles;
    repository = initializedRepository;
    playback = initializedPlayback;
    downloads = initializedDownloads;
    mediaController = initializedMediaController;
    _mediaRuntime = mediaRuntime;
  }
}
