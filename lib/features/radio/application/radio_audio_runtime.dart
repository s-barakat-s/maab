import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:tasbeh/app/audio/application_media_controller.dart';
import 'package:tasbeh/app/audio/application_media_player.dart';
import 'package:tasbeh/app/audio/application_media_runtime.dart';
import 'package:tasbeh/features/radio/application/radio_listening_stats.dart';
import 'package:tasbeh/features/radio/application/radio_media_controller.dart';
import 'package:tasbeh/features/radio/application/radio_network_policy.dart';
import 'package:tasbeh/features/radio/application/radio_sleep_timer.dart';
import 'package:tasbeh/features/radio/data/radio_catalog_parser.dart';
import 'package:tasbeh/features/radio/data/radio_listening_stats_store.dart';
import 'package:tasbeh/features/radio/data/radio_repository.dart';
import 'package:tasbeh/features/radio/domain/radio_playback_state.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';

/// Feature runtime connecting radio station selection to the shared
/// application media session.
///
/// The runtime and its controller are created lazily and are never
/// initialized from application bootstrap. Station selection resolves IDs
/// through the repository's eligible playback lookup and revalidates the
/// stream URI before claiming audio ownership; the catalog is never
/// refreshed automatically during playback activation.
///
/// R7: the runtime also owns the application-lifetime advanced playback
/// policies — the single Radio sleep timer with optional fade-out, the
/// Radio-specific base volume, local listening statistics, and the
/// Wi-Fi-only network policy — never any individual screen.
final class RadioAudioRuntime extends ChangeNotifier {
  RadioAudioRuntime._({
    required RadioRepository repository,
    required ApplicationMediaRuntime mediaRuntime,
    RadioMediaController? controller,
  }) : _repository = repository,
       _mediaRuntime = mediaRuntime {
    // The controller is created in the constructor body, where instance
    // members (the network policy) are legally accessible on a fully
    // initialized runtime — no implicit-this initializer access.
    final resolvedController =
        controller ??
        RadioMediaController(
          playback: mediaRuntime.playback,
          mediaRuntime: mediaRuntime,
          resolveStation: (stationId) async {
            // Eligible-lookup resolution and URI revalidation shared by
            // manual resume/retry and automatic reconnect attempts.
            // Never throws: resolution failures surface as an
            // unavailable station.
            try {
              await repository.initialize();
              final station = repository.stationById(stationId);
              if (station == null) return null;
              if (!RadioCatalogParser.isRuleEligibleStation(station)) {
                return null;
              }
              return station;
            } on Object {
              return null;
            }
          },
          transportPermitted: () async {
            // Playback-policy gate shared by manual resume/retry and
            // every automatic reconnect transport attempt. Unknown,
            // ambiguous, VPN, and cellular-only networks are
            // conservatively not permitted; there are no HTTP probes.
            if (!repository.settings.wifiOnlyPlayback) return true;
            final state = await _networkPolicy.currentState();
            return state == RadioNetworkState.wifi;
          },
          onPlaybackEstablished: (stationId) async {
            // Listening history is written once per successful selection
            // session; preference persistence failures must never
            // interrupt otherwise successful audio playback.
            try {
              await repository.recordSuccessfulPlayback(stationId);
            } on Object {
              // Best-effort only.
            }
          },
        );
    this.controller = resolvedController;
    this.controller.addListener(_relayControllerState);
    this.controller.addListener(_onAdvancedControllerState);
    _repository.addListener(_onRepositoryChanged);
    _networkPolicy.addListener(_onNetworkStateChanged);
  }

  static RadioAudioRuntime? _instance;

  /// The single application-lived Radio runtime.
  ///
  /// Construction is lazy and side-effect free apart from plain Dart object
  /// creation; catalog loading, audio ownership, and network activity all
  /// happen only through explicit feature entry points.
  static RadioAudioRuntime get instance => _instance ??= RadioAudioRuntime._(
    repository: RadioRepository(),
    mediaRuntime: ApplicationMediaRuntime.instance,
  );

  /// Whether the Radio runtime has been created in this process.
  ///
  /// Lets bootstrap-time surfaces (Home card) probe Radio safely without
  /// constructing the feature.
  static bool get exists => _instance != null;

  final RadioRepository _repository;
  final ApplicationMediaRuntime _mediaRuntime;
  late final RadioMediaController controller;
  int _generation = 0;

  // ------------------------------------------------- R7 advanced components

  /// Typed default-network policy source. Registered only through the
  /// main application engine; the Tasbeeh overlay engine never constructs
  /// this runtime.
  final RadioNetworkPolicy _networkPolicy = RadioNetworkPolicy();

  /// Owner-safe live volume capability of the shared player, when present.
  late final ApplicationLiveVolumePlayback? _volumePlayback =
      _mediaRuntime.playback is ApplicationLiveVolumePlayback
      ? _mediaRuntime.playback as ApplicationLiveVolumePlayback
      : null;

  /// The one application-lifetime Radio sleep timer. Expiry stops Radio
  /// only through this runtime's ownership-checked stop path, so it can
  /// never stop Quran or Adhkar.
  late final RadioSleepTimer sleepTimer = RadioSleepTimer(
    controller: controller,
    mediaRuntime: _mediaRuntime,
    onAuthorizedExpiry: () => stopPlayback(),
    volumePlayback: _volumePlayback,
    baseVolume: () => _repository.settings.volume,
  );

  /// Local-only confirmed-playback statistics measurement.
  late final RadioListeningStatsTracker listeningStats =
      RadioListeningStatsTracker(
        controller: controller,
        repository: _repository,
        store: RadioListeningStatsStore(),
        enabled: () => _repository.settings.listeningStatsEnabled,
      );

  /// The local-first catalog and preference authority used by this runtime.
  ///
  /// Presentation surfaces share this instance so favorites, recent history,
  /// and successful playback updates stay coherent without creating a second
  /// repository owner.
  RadioRepository get repository => _repository;

  /// Live playback snapshot relayed from the controller.
  RadioPlaybackState get playbackState => controller.playbackState;

  /// Typed default-network policy source (main engine only).
  RadioNetworkPolicy get networkPolicy => _networkPolicy;

  /// Typed diagnostics for future Radio UI surfaces.
  RadioPlaybackDiagnostics get diagnostics => controller.diagnostics;

  /// The retained selection, when present.
  RadioStation? get selectedStation => controller.selectedStation;

  ApplicationMediaController get sharedMediaController =>
      _mediaRuntime.controller;

  bool get ownsSharedMediaSession =>
      _mediaRuntime.isActiveController(controller);

  bool get hasActiveSharedMediaSession =>
      ownsSharedMediaSession && controller.isActive;

  /// Resolves and plays a station by its stable ID.
  ///
  /// Missing, excluded, or unavailable stations — and, under the Wi-Fi-only
  /// policy, ineligible current networks — are rejected before any audio
  /// ownership is claimed. A newer user request can still supersede the
  /// activation while it is being established.
  Future<bool> playStation(String stationId) async {
    final generation = ++_generation;
    // Local-only catalog initialization; no refresh is triggered here.
    await _repository.initialize();
    if (generation != _generation) return false;
    final station = _repository.stationById(stationId);
    if (station == null) {
      controller.reportRejectedStation(
        stationId,
        RadioStationUnavailableFailure(stationId),
      );
      notifyListeners();
      return false;
    }
    // Independent revalidation of the stream URI shape before ownership.
    if (!RadioCatalogParser.isRuleEligibleStation(station)) {
      controller.reportRejectedStation(
        station.stationId,
        RadioInvalidStreamFailure(station.stationId, station.streamUri),
      );
      notifyListeners();
      return false;
    }
    // Wi-Fi-only playback policy: explicit Radio startup is permitted only
    // on an eligible current default Wi-Fi network, checked before
    // claiming audio ownership.
    if (_repository.settings.wifiOnlyPlayback) {
      final networkState = await _networkPolicy.currentState();
      if (generation != _generation) return false;
      if (networkState != RadioNetworkState.wifi) {
        controller.reportRejectedStation(
          station.stationId,
          RadioNetworkPolicyFailure(station.stationId),
        );
        notifyListeners();
        return false;
      }
    }
    // Reconcile the sleep timer's elapsed time before starting another
    // Radio transport; the timer itself continues across station changes.
    sleepTimer.reconcileElapsed();
    // Ownership ordering established now, without interrupting current
    // playback; a newer Quran/Adhkar request can still supersede it.
    final activation = _mediaRuntime.reserveActivation();
    final activated = await _mediaRuntime.activateIfCurrent(
      controller,
      activation,
    );
    if (!activated || generation != _generation) return false;
    // Never waits for the broadcast; the controller reports transitions.
    controller.playStation(station);
    if (generation == _generation) notifyListeners();
    return true;
  }

  /// Pauses the live connection while retaining the selection.
  Future<void> pausePlayback() async {
    if (ownsSharedMediaSession) {
      await controller.pause();
    }
    notifyListeners();
  }

  /// Reconnects to the live broadcast through a fresh valid activation.
  Future<void> resumePlayback() => controller.resume();

  /// Releases the stream and terminates pending radio operations.
  Future<void> stopPlayback() async {
    _generation++;
    if (ownsSharedMediaSession) {
      await controller.stop();
    } else {
      controller.abandonStaleSession();
    }
    notifyListeners();
  }

  /// Applies the user's Radio-specific base volume immediately; used when
  /// the setting changes while Radio owns an active session. The
  /// persisted value is the base — fade steps never overwrite it.
  Future<void> applyVolumeNow() async {
    if (!ownsSharedMediaSession) return;
    if (!controller.playbackState.hasActivePlaybackIntent) return;
    try {
      await sleepTimer.applyBaseVolume(_repository.settings.volume);
    } on Object {
      // Volume is best-effort; playback continues at the current level.
    }
  }

  /// Owner-safe, non-persisting update used while the physical dial moves.
  /// The shared player's serialized volume implementation coalesces ordering,
  /// and the sleep timer preserves any active fade multiplier.
  Future<void> applyPreviewVolume(double value) async {
    if (!ownsSharedMediaSession) return;
    if (!controller.playbackState.hasActivePlaybackIntent) return;
    try {
      await sleepTimer.applyBaseVolume(value.clamp(0.0, 1.0).toDouble());
    } on Object {
      // A tactile preview must never interrupt playback.
    }
  }

  void _relayControllerState() {
    // The controller owns the retained selection; the runtime only relays
    // its notifications to presentation scopes.
    notifyListeners();
  }

  /// Runtime-level advanced-policy reactions to controller state:
  /// Radio-specific base volume on fresh transports and Wi-Fi-only
  /// network monitoring around active playback.
  void _onAdvancedControllerState() {
    final status = controller.playbackState.status;
    if (ownsSharedMediaSession &&
        status == RadioPlaybackStatus.connecting &&
        _volumePlayback != null) {
      // Each fresh transport attempt (manual or automatic) re-applies the
      // persisted base volume; the player preserves the pre-Radio shared
      // volume exactly once and restores it before any other feature
      // issues its source commands.
      unawaited(applyVolumeNow());
    }
    unawaited(_updateNetworkMonitoring());
  }

  void _onRepositoryChanged() {
    // Settings changes (including the Wi-Fi-only toggle) re-evaluate the
    // monitoring lifecycle immediately.
    unawaited(_updateNetworkMonitoring());
    notifyListeners();
  }

  /// Native default-network change while monitoring is active. When Wi-Fi
  /// eligibility is lost, pending Radio recovery is cancelled and the
  /// stream is released with the station retained for explicit manual
  /// resume; nothing resumes automatically when Wi-Fi returns.
  void _onNetworkStateChanged() {
    if (!_networkPolicy.isMonitoring) return;
    if (!_repository.settings.wifiOnlyPlayback) return;
    if (!ownsSharedMediaSession) return;
    if (!controller.playbackState.hasActivePlaybackIntent) return;
    if (_networkPolicy.isWifiPermitted) return;
    final stationId = controller.selectedStation?.stationId;
    if (stationId == null) return;
    controller.reportPolicyBlocked(
      stationId,
      RadioNetworkPolicyFailure(stationId),
    );
  }

  /// Wi-Fi-only monitoring lifecycle. The default-network callback is
  /// registered only while the policy is enabled and Radio holds an active
  /// playback intent, and unregistered otherwise; duplicate registration
  /// is impossible through the policy's own guard.
  Future<void> _updateNetworkMonitoring() async {
    final policyNeeded =
        _repository.settings.wifiOnlyPlayback &&
        ownsSharedMediaSession &&
        controller.playbackState.hasActivePlaybackIntent;
    if (!policyNeeded) {
      await _networkPolicy.stopMonitoring();
      return;
    }
    // The policy engages active playback only after checking current
    // network eligibility; a non-eligible current network stops the Radio
    // stream with the station retained for explicit manual resume.
    final state = await _networkPolicy.currentState();
    if (state != RadioNetworkState.wifi) {
      final stationId = controller.selectedStation?.stationId;
      if (stationId != null &&
          ownsSharedMediaSession &&
          controller.playbackState.hasActivePlaybackIntent) {
        controller.reportPolicyBlocked(
          stationId,
          RadioNetworkPolicyFailure(stationId),
        );
      }
      return;
    }
    await _networkPolicy.startMonitoring();
  }

  @visibleForTesting
  Future<void> disposeForTesting() async {
    _generation++;
    controller.removeListener(_relayControllerState);
    controller.removeListener(_onAdvancedControllerState);
    _repository.removeListener(_onRepositoryChanged);
    _networkPolicy.removeListener(_onNetworkStateChanged);
    sleepTimer.shutdown();
    await _networkPolicy.stopMonitoring();
    listeningStats.dispose();
    await controller.stop();
    controller.dispose();
    super.dispose();
  }
}
