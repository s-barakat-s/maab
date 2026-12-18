import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tasbeh/app/audio/application_media_controller.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/audio/application/quran_repeat_state.dart';
import 'package:tasbeh/features/quran/presentation/quran_routes.dart';
import 'package:tasbeh/features/radio/application/radio_media_controller.dart';
import 'package:tasbeh/features/radio/presentation/radio_routes.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_full_player_view.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_mini_player_view.dart';
import 'package:tasbeh/shared/widgets/app_glass_surface.dart';

const applicationMiniPlayerKey = ValueKey('application-mini-player');
const applicationFullPlayerKey = ValueKey('application-full-player');
const _applicationMiniPlayerReservedHeight = 80.0;

/// Tracks the root Navigator so the app-wide player can distinguish the main
/// shell from pushed pages and avoid painting above modal routes.
class ApplicationPlayerNavigatorObserver extends NavigatorObserver
    with ChangeNotifier {
  final List<Route<dynamic>> _routes = <Route<dynamic>>[];
  bool _publishScheduled = false;
  bool _disposed = false;

  int get pageDepth => _routes.whereType<PageRoute<dynamic>>().length;

  bool get isCoveredByPopup =>
      _routes.isNotEmpty && _routes.last is PopupRoute<dynamic>;

  bool get suppressesMiniPlayer =>
      _routes.isNotEmpty &&
      (_routes.last.settings.name == quranReaderRouteName ||
          // The Radio Home shows the embedded cabinet; the shared mini
          // player stays hidden there to avoid overlapping controls.
          _routes.last.settings.name == radioHomeRouteName ||
          _routes.last.settings.name == radioLandscapeRouteName);

  void _publish() {
    if (_disposed || _publishScheduled) return;
    // Navigator can invoke observers from restoreState while BuildOwner is
    // mounting the root tree. SchedulerPhase may still report idle there, so
    // it cannot safely identify whether a synchronous notification may dirty
    // the already-building overlay. Commit route state immediately, then
    // publish once the current synchronous Navigator operation has unwound.
    _publishScheduled = true;
    scheduleMicrotask(() {
      _publishScheduled = false;
      if (!_disposed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.add(route);
    _publish();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _publish();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _publish();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = oldRoute == null ? -1 : _routes.indexOf(oldRoute);
    if (index >= 0 && newRoute != null) {
      _routes[index] = newRoute;
    } else {
      if (oldRoute != null) _routes.remove(oldRoute);
      if (newRoute != null) _routes.add(newRoute);
    }
    _publish();
  }
}

/// Hosts the one app-wide Mini Player above the root Navigator.
///
/// Main-shell content reserves its own bottom-navigation space through
/// [bottomInsetOf]. Pushed routes receive extra MediaQuery bottom padding so
/// their SafeAreas and bottom controls remain above the player.
class ApplicationPlayerOverlay extends StatelessWidget {
  const ApplicationPlayerOverlay({
    required this.controller,
    required this.navigationObserver,
    required this.child,
    this.radioCabinetNotifier,
    super.key,
  });

  final ApplicationMediaController controller;
  final ApplicationPlayerNavigatorObserver navigationObserver;

  /// Maintained by the app shell: true while the Radio tab's embedded
  /// cabinet is the visible main-shell surface AND Radio is the current
  /// audio owner. Suppresses only the redundant Radio mini player; an
  /// active Quran or Adhkar session is never suppressed by Radio tab
  /// selection, and pushed Radio routes (category, search, favorites,
  /// collections) keep their shared mini player.
  final ValueNotifier<bool>? radioCabinetNotifier;

  final Widget child;

  static double bottomInsetOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_ApplicationPlayerInset>()
          ?.bottomInset ??
      0;

  @override
  Widget build(BuildContext context) {
    final radioCabinet = radioCabinetNotifier;
    return AnimatedBuilder(
      animation: Listenable.merge([
        controller,
        navigationObserver,
        ?radioCabinet,
      ]),
      child: child,
      builder: (context, child) {
        final mediaQuery = MediaQuery.of(context);
        // Radio's embedded cabinet suppression applies only on the bare
        // main shell — pushed Radio routes re-show the shared mini
        // player, matching the existing route-name suppression for the
        // pushed Radio home.
        final radioCabinetSuppresses =
            (radioCabinet?.value ?? false) &&
            navigationObserver.pageDepth <= 1;
        final visible =
            _hasPlayableItem(controller) &&
            controller.metadata != null &&
            !navigationObserver.suppressesMiniPlayer &&
            !radioCabinetSuppresses &&
            !navigationObserver.isCoveredByPopup;
        final onMainShell = navigationObserver.pageDepth <= 1;
        final playerInset = visible
            ? _applicationMiniPlayerReservedHeight
            : 0.0;
        final keyboardInset = mediaQuery.viewInsets.bottom;
        final safeBottom = mediaQuery.viewPadding.bottom;
        final playerBottom = onMainShell
            ? safeBottom + 96
            : (keyboardInset > 0 ? keyboardInset : safeBottom);

        Widget routedContent = child ?? const SizedBox.shrink();
        if (visible && !onMainShell) {
          routedContent = MediaQuery(
            data: mediaQuery.copyWith(
              padding: mediaQuery.padding.copyWith(
                bottom: mediaQuery.padding.bottom + playerInset,
              ),
            ),
            child: routedContent,
          );
        }

        return _ApplicationPlayerInset(
          bottomInset: visible && onMainShell ? playerInset : 0,
          child: Stack(
            fit: StackFit.expand,
            children: [
              routedContent,
              if (visible)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: playerBottom,
                  child: ApplicationMiniPlayer._embedded(
                    controller: controller,
                    navigator: navigationObserver.navigator,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _ApplicationPlayerInset extends InheritedWidget {
  const _ApplicationPlayerInset({
    required this.bottomInset,
    required super.child,
  });

  final double bottomInset;

  @override
  bool updateShouldNotify(_ApplicationPlayerInset oldWidget) =>
      bottomInset != oldWidget.bottomInset;
}

Future<void> showApplicationFullPlayer({
  required BuildContext context,
  required ApplicationMediaController controller,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: .46),
    builder: (_) => ApplicationFullPlayer(controller: controller),
  );
}

/// The single app-shell playback surface. It observes, but never initializes or
/// owns, the shared media engine.
class ApplicationMiniPlayer extends StatefulWidget {
  const ApplicationMiniPlayer({required this.controller, super.key})
    : _observesController = true,
      _navigator = null;

  const ApplicationMiniPlayer._embedded({
    required this.controller,
    required NavigatorState? navigator,
  }) : _navigator = navigator,
       _observesController = false,
       super(key: null);

  final ApplicationMediaController controller;
  final bool _observesController;
  final NavigatorState? _navigator;

  @override
  State<ApplicationMiniPlayer> createState() => _ApplicationMiniPlayerState();
}

class _ApplicationMiniPlayerState extends State<ApplicationMiniPlayer> {
  bool _openingPlayer = false;

  Future<void> _openPlayer() async {
    if (_openingPlayer || !_hasPlayableItem(widget.controller)) return;
    _openingPlayer = true;
    try {
      await showApplicationFullPlayer(
        context: widget._navigator?.context ?? context,
        controller: widget.controller,
      );
    } finally {
      _openingPlayer = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget._observesController) return _buildPlayer();
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) => _buildPlayer(),
    );
  }

  Widget _buildPlayer() {
    final controller = widget.controller;
    final metadata = controller.metadata;
    final visible = _hasPlayableItem(controller) && metadata != null;
    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      alignment: Alignment.bottomCenter,
      child: visible
          ? Padding(
              key: applicationMiniPlayerKey,
              padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
              child: _MiniPlayerCard(
                controller: controller,
                metadata: metadata,
                onOpen: _openPlayer,
              ),
            )
          : const SizedBox.shrink(
              key: ValueKey('application-mini-player-hidden'),
            ),
    );
  }
}

class _MiniPlayerCard extends StatelessWidget {
  const _MiniPlayerCard({
    required this.controller,
    required this.metadata,
    required this.onOpen,
  });

  final ApplicationMediaController controller;
  final ApplicationMediaMetadata metadata;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final capabilities = controller.capabilities;
    // The active media owner's typed supplement decides which presentation
    // renders; Radio is never inferred from titles, IDs, or labels.
    final radio = _radioControllerOf(controller);
    if (radio != null) {
      return AppGlassSurface(
        borderRadius: BorderRadius.circular(22),
        borderColor: colors.outlineStrong,
        child: RadioMiniPlayerView(controller: radio, onOpen: onOpen),
      );
    }
    final playPauseAction = _playPauseAction(controller);
    return AppGlassSurface(
      borderRadius: BorderRadius.circular(22),
      borderColor: colors.outlineStrong,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 68),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: 'فتح مشغل الصوت الكامل',
                      child: InkWell(
                        key: const ValueKey('application-mini-player-open'),
                        onTap: onOpen,
                        borderRadius: BorderRadius.circular(14),
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(start: 6),
                          child: Row(
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: colors.primaryContainer,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Icon(
                                  Icons.auto_stories_rounded,
                                  color: colors.primary,
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      metadata.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelLarge
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    if (_nonEmpty(metadata.artist)
                                        case final artist?)
                                      Text(
                                        artist,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: colors.textSecondary,
                                            ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  _CompactTransportButton(
                    key: const ValueKey('mini-previous'),
                    tooltip: 'السابق',
                    icon: Icons.skip_previous_rounded,
                    onPressed: capabilities.canSkipToPrevious
                        ? () => unawaited(controller.skipToPrevious())
                        : null,
                  ),
                  _CompactTransportButton(
                    key: const ValueKey('mini-play-pause'),
                    tooltip: controller.isPlaying ? 'إيقاف مؤقت' : 'تشغيل',
                    icon: controller.isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    emphasized: true,
                    onPressed: playPauseAction,
                  ),
                  _CompactTransportButton(
                    key: const ValueKey('mini-next'),
                    tooltip: 'التالي',
                    icon: Icons.skip_next_rounded,
                    onPressed: capabilities.canSkipToNext
                        ? () => unawaited(controller.skipToNext())
                        : null,
                  ),
                ],
              ),
            ),
          ),
          if (metadata.duration > Duration.zero)
            ValueListenableBuilder<Duration>(
              valueListenable: controller.positionListenable,
              builder: (context, position, _) => ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(22),
                ),
                child: LinearProgressIndicator(
                  key: const ValueKey('mini-progress'),
                  minHeight: 3,
                  value: _progress(position, metadata.duration),
                  color: colors.progress,
                  backgroundColor: colors.progressTrack,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CompactTransportButton extends StatelessWidget {
  const _CompactTransportButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.emphasized = false,
    super.key,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: tooltip,
      child: IconButton(
        onPressed: onPressed,
        constraints: const BoxConstraints(minWidth: 44, minHeight: 48),
        padding: EdgeInsets.zero,
        style: emphasized
            ? IconButton.styleFrom(
                backgroundColor: colors.primary,
                foregroundColor: colors.onPrimary,
                disabledBackgroundColor: colors.surfaceSoft,
                disabledForegroundColor: colors.navigationInactive,
              )
            : null,
        icon: Icon(icon, size: emphasized ? 27 : 23),
      ),
    );
  }
}

class ApplicationFullPlayer extends StatefulWidget {
  const ApplicationFullPlayer({required this.controller, super.key});

  final ApplicationMediaController controller;

  @override
  State<ApplicationFullPlayer> createState() => _ApplicationFullPlayerState();
}

class _ApplicationFullPlayerState extends State<ApplicationFullPlayer> {
  Duration? _dragPosition;
  bool _closingAfterStop = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant ApplicationFullPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    oldWidget.controller.removeListener(_onControllerChanged);
    widget.controller.addListener(_onControllerChanged);
  }

  void _onControllerChanged() {
    if (!_hasPlayableItem(widget.controller)) {
      _dragPosition = null;
      if (!_closingAfterStop) {
        _closingAfterStop = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          }
        });
      }
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final metadata = controller.metadata;
    final colors = context.appColors;
    // The active media owner's typed supplement picks the presentation:
    // Radio renders the vintage expanded player; everything else keeps the
    // existing recording-style layout unchanged. Ownership switches while
    // the sheet is open swap the presentation live.
    final radio = _radioControllerOf(controller);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: FractionallySizedBox(
        heightFactor: .94,
        child: Material(
          key: applicationFullPlayerKey,
          color: colors.surface,
          clipBehavior: Clip.antiAlias,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
          child: SafeArea(
            top: false,
            child: radio != null
                ? SingleChildScrollView(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      20,
                      8,
                      20,
                      24,
                    ),
                    child: RadioFullPlayerView(
                      controller: radio,
                      onClose: () => Navigator.of(context).pop(),
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      20,
                      8,
                      20,
                      24,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _PlayerHeader(
                          contentType: metadata?.album,
                          onClose: () => Navigator.of(context).pop(),
                        ),
                        const SizedBox(height: 20),
                        if (metadata == null)
                          _EmptyPlayer(colors: colors)
                        else ...[
                          _NowPlayingSummary(
                            metadata: metadata,
                            queueIndex: controller.queueIndex,
                            queueLength: controller.queue.length,
                          ),
                          const SizedBox(height: 24),
                          _PlayerProgress(
                            controller: controller,
                            duration: metadata.duration,
                            dragPosition: _dragPosition,
                            onDragStarted: (position) {
                              setState(() => _dragPosition = position);
                            },
                            onDragChanged: (position) {
                              setState(() => _dragPosition = position);
                            },
                            onDragEnded: (position) {
                              setState(() => _dragPosition = null);
                              unawaited(controller.seek(position));
                            },
                          ),
                          const SizedBox(height: 16),
                          _FullTransportControls(controller: controller),
                          const SizedBox(height: 24),
                          _SpeedSelector(controller: controller),
                          if (_quranMemorizationControls(controller)
                              case final memorization?) ...[
                            const SizedBox(height: 24),
                            _QuranMemorizationSection(
                              controls: memorization,
                              rangeLength: controller.queue.length,
                            ),
                          ] else ...[
                            const SizedBox(height: 24),
                            _QueueView(
                              items: controller.queue,
                              activeIndex: controller.queueIndex,
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _PlayerHeader extends StatelessWidget {
  const _PlayerHeader({required this.contentType, required this.onClose});

  final String? contentType;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Row(
      children: [
        IconButton(
          key: const ValueKey('full-player-close'),
          tooltip: 'تصغير المشغل',
          onPressed: onClose,
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
        ),
        Expanded(
          child: Column(
            children: [
              Text(
                'مشغل maab',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (_nonEmpty(contentType) case final type?)
                Text(
                  type,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: colors.textSecondary),
                ),
            ],
          ),
        ),
        const SizedBox(width: 48),
      ],
    );
  }
}

class _NowPlayingSummary extends StatelessWidget {
  const _NowPlayingSummary({
    required this.metadata,
    required this.queueIndex,
    required this.queueLength,
  });

  final ApplicationMediaMetadata metadata;
  final int? queueIndex;
  final int queueLength;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final validIndex =
        queueIndex != null && queueIndex! >= 0 && queueIndex! < queueLength;
    return Column(
      children: [
        Container(
          width: 112,
          height: 112,
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            borderRadius: BorderRadius.circular(32),
            border: Border.all(color: colors.outline),
          ),
          child: Icon(
            Icons.auto_stories_rounded,
            color: colors.primary,
            size: 48,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          metadata.title,
          textAlign: TextAlign.center,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        if (_nonEmpty(metadata.artist) case final artist?) ...[
          const SizedBox(height: 6),
          Text(
            artist,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: colors.textSecondary),
          ),
        ],
        if (_nonEmpty(metadata.contextLabel) case final contextLabel?) ...[
          const SizedBox(height: 6),
          Text(
            contextLabel,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
        if (validIndex) ...[
          const SizedBox(height: 8),
          Text(
            'المقطع ${ArabicNumerals.integer(queueIndex! + 1)} من '
            '${ArabicNumerals.integer(queueLength)}',
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: colors.textSecondary),
          ),
        ],
      ],
    );
  }
}

class _PlayerProgress extends StatelessWidget {
  const _PlayerProgress({
    required this.controller,
    required this.duration,
    required this.dragPosition,
    required this.onDragStarted,
    required this.onDragChanged,
    required this.onDragEnded,
  });

  final ApplicationMediaController controller;
  final Duration duration;
  final Duration? dragPosition;
  final ValueChanged<Duration> onDragStarted;
  final ValueChanged<Duration> onDragChanged;
  final ValueChanged<Duration> onDragEnded;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Duration>(
      valueListenable: controller.positionListenable,
      builder: (context, livePosition, _) {
        final validDuration = duration > Duration.zero;
        final canSeek = validDuration && controller.capabilities.canSeek;
        final shownPosition = _clampDuration(
          dragPosition ?? livePosition,
          Duration.zero,
          validDuration ? duration : Duration.zero,
        );
        final durationMicros = duration.inMicroseconds;
        final value = validDuration
            ? shownPosition.inMicroseconds
                  .toDouble()
                  .clamp(0, durationMicros.toDouble())
                  .toDouble()
            : 0.0;
        final max = validDuration ? durationMicros.toDouble() : 1.0;
        return Column(
          children: [
            Semantics(
              label: 'موضع التشغيل',
              value:
                  '${_formatDuration(shownPosition)} من '
                  '${_formatDuration(duration)}',
              child: Slider(
                key: const ValueKey('full-player-seek'),
                value: value,
                max: max,
                onChangeStart: canSeek
                    ? (raw) =>
                          onDragStarted(Duration(microseconds: raw.round()))
                    : null,
                onChanged: canSeek
                    ? (raw) =>
                          onDragChanged(Duration(microseconds: raw.round()))
                    : null,
                onChangeEnd: canSeek
                    ? (raw) => onDragEnded(Duration(microseconds: raw.round()))
                    : null,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(_formatDuration(shownPosition)),
                  Text(_formatDuration(duration)),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _FullTransportControls extends StatelessWidget {
  const _FullTransportControls({required this.controller});

  final ApplicationMediaController controller;

  @override
  Widget build(BuildContext context) {
    final capabilities = controller.capabilities;
    final colors = context.appColors;
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _LargeTransportButton(
              key: const ValueKey('full-player-previous'),
              tooltip: 'السابق',
              icon: Icons.skip_previous_rounded,
              onPressed: capabilities.canSkipToPrevious
                  ? () => unawaited(controller.skipToPrevious())
                  : null,
            ),
            const SizedBox(width: 12),
            IconButton.filled(
              key: const ValueKey('full-player-play-pause'),
              tooltip: controller.isPlaying ? 'إيقاف مؤقت' : 'تشغيل',
              onPressed: _playPauseAction(controller),
              style: IconButton.styleFrom(
                minimumSize: const Size.square(64),
                backgroundColor: colors.primary,
                foregroundColor: colors.onPrimary,
                disabledBackgroundColor: colors.surfaceSoft,
                disabledForegroundColor: colors.navigationInactive,
              ),
              icon: Icon(
                controller.isPlaying
                    ? Icons.pause_rounded
                    : Icons.play_arrow_rounded,
                size: 34,
              ),
            ),
            const SizedBox(width: 12),
            _LargeTransportButton(
              key: const ValueKey('full-player-next'),
              tooltip: 'التالي',
              icon: Icons.skip_next_rounded,
              onPressed: capabilities.canSkipToNext
                  ? () => unawaited(controller.skipToNext())
                  : null,
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextButton.icon(
          key: const ValueKey('full-player-stop'),
          onPressed: capabilities.canStop
              ? () => unawaited(controller.stop())
              : null,
          icon: const Icon(Icons.stop_circle_outlined),
          label: const Text('إيقاف التشغيل'),
        ),
      ],
    );
  }
}

class _LargeTransportButton extends StatelessWidget {
  const _LargeTransportButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    super.key,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton.outlined(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(minimumSize: const Size.square(52)),
      icon: Icon(icon, size: 28),
    );
  }
}

class _SpeedSelector extends StatelessWidget {
  const _SpeedSelector({required this.controller});

  final ApplicationMediaController controller;

  @override
  Widget build(BuildContext context) {
    final enabled = controller.capabilities.canSetSpeed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'سرعة التشغيل',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final speed in applicationPlaybackSpeeds)
              ChoiceChip(
                key: ValueKey('speed-$speed'),
                label: Text(
                  '${speed == speed.roundToDouble() ? speed.toInt() : speed}×',
                ),
                selected: controller.speed == speed,
                onSelected: enabled
                    ? (selected) {
                        if (selected) unawaited(controller.setSpeed(speed));
                      }
                    : null,
              ),
          ],
        ),
      ],
    );
  }
}

class _QuranMemorizationSection extends StatefulWidget {
  const _QuranMemorizationSection({
    required this.controls,
    required this.rangeLength,
  });

  final QuranMemorizationControls controls;
  final int rangeLength;

  @override
  State<_QuranMemorizationSection> createState() =>
      _QuranMemorizationSectionState();
}

class _QuranMemorizationSectionState extends State<_QuranMemorizationSection> {
  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final state = widget.controls.repeatState;
    return Column(
      key: const ValueKey('quran-memorization-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _RepeatChoiceRow(
          label: 'تكرار كل آية',
          keyPrefix: 'quran-ayah-repeat',
          value: state.ayahAdditionalRepeats,
          customValue: state.customAyahAdditionalRepeats,
          onChanged: widget.controls.setAyahAdditionalRepeats,
          onCustom: () => _showCustomRepeats(ayah: true),
        ),
        const SizedBox(height: 18),
        _RepeatChoiceRow(
          label: 'تكرار المقطع',
          keyPrefix: 'quran-range-repeat',
          value: state.rangeAdditionalRepeats,
          customValue: state.customRangeAdditionalRepeats,
          onChanged: widget.controls.setRangeAdditionalRepeats,
          onCustom: () => _showCustomRepeats(ayah: false),
        ),
        const SizedBox(height: 18),
        Container(
          key: const ValueKey('quran-repeat-after-me'),
          padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 10, 10),
          decoration: BoxDecoration(
            color: colors.surfaceSoft,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.outline),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'وضع ردّد معي',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'استمع إلى الآية، ثم ردّدها خلال فترة صمت مساوية لمدة تلاوتها.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                key: const ValueKey('quran-repeat-after-me-switch'),
                value: state.repeatAfterMe,
                onChanged: (value) =>
                    unawaited(widget.controls.setRepeatAfterMe(value)),
              ),
            ],
          ),
        ),
        if (state.repeatAfterMe || state.hasRepetition) ...[
          const SizedBox(height: 12),
          _MemorizationProgress(state: state, rangeLength: widget.rangeLength),
        ],
      ],
    );
  }

  Future<void> _showCustomRepeats({required bool ayah}) async {
    final controller = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final value = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              20 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    ayah ? 'عدد مرات تكرار الآية' : 'عدد مرات تكرار المقطع',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    key: const ValueKey('quran-custom-repeat-input'),
                    controller: controller,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'عدد التكرارات الإضافية',
                      hintText: 'من ١ إلى ٩٩',
                      border: OutlineInputBorder(),
                    ),
                    validator: (text) {
                      final parsed = int.tryParse(text ?? '');
                      if (parsed == null ||
                          parsed < 1 ||
                          parsed > quranMaximumAdditionalRepeats) {
                        return 'أدخل عددًا صحيحًا من ١ إلى ٩٩';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('إلغاء'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        key: const ValueKey('quran-custom-repeat-apply'),
                        onPressed: () {
                          if (!formKey.currentState!.validate()) return;
                          Navigator.pop(context, int.parse(controller.text));
                        },
                        child: const Text('تطبيق'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (value == null || !mounted) return;
    if (ayah) {
      await widget.controls.setAyahAdditionalRepeats(value);
    } else {
      await widget.controls.setRangeAdditionalRepeats(value);
    }
  }
}

class _RepeatChoiceRow extends StatelessWidget {
  const _RepeatChoiceRow({
    required this.label,
    required this.keyPrefix,
    required this.value,
    required this.customValue,
    required this.onChanged,
    required this.onCustom,
  });

  final String label;
  final String keyPrefix;
  final int value;
  final int? customValue;
  final Future<void> Function(int value) onChanged;
  final VoidCallback onCustom;

  @override
  Widget build(BuildContext context) {
    final customSelected = value > 3;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final count in quranQuickAdditionalRepeats)
              ChoiceChip(
                key: ValueKey('$keyPrefix-$count'),
                label: Text(
                  count == 0
                      ? 'بدون'
                      : ArabicNumerals.integer(count, groupThousands: false),
                ),
                selected: value == count,
                onSelected: (selected) {
                  if (selected) unawaited(onChanged(count));
                },
              ),
            ChoiceChip(
              key: ValueKey('$keyPrefix-custom'),
              label: Text(
                customSelected
                    ? 'مخصص · ${ArabicNumerals.integer(value, groupThousands: false)}'
                    : customValue == null
                    ? 'مخصص'
                    : 'مخصص · ${ArabicNumerals.integer(customValue!, groupThousands: false)}',
              ),
              selected: customSelected,
              onSelected: (selected) {
                if (selected) onCustom();
              },
            ),
          ],
        ),
      ],
    );
  }
}

class _MemorizationProgress extends StatelessWidget {
  const _MemorizationProgress({required this.state, required this.rangeLength});

  final QuranRepeatState state;
  final int rangeLength;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final responding = state.isResponding;
    final remainingSeconds = (state.remainingResponseTime.inMilliseconds / 1000)
        .ceil();
    return Container(
      key: const ValueKey('quran-repeat-progress'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            responding ? 'دورك الآن — ردّد الآية' : 'استمع إلى الآية',
            style: TextStyle(
              color: colors.primary,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (responding) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: state.responseDuration <= Duration.zero
                  ? 0
                  : 1 -
                        state.remainingResponseTime.inMicroseconds /
                            state.responseDuration.inMicroseconds,
            ),
            const SizedBox(height: 6),
            Text('متبقي ${ArabicNumerals.integer(remainingSeconds)} ثانية'),
          ],
          const SizedBox(height: 6),
          Text(
            'الآية ${ArabicNumerals.integer(state.currentRangeIndex + 1)} '
            'من ${ArabicNumerals.integer(rangeLength)}',
          ),
          if (state.ayahAdditionalRepeats > 0)
            Text(
              'التكرار ${ArabicNumerals.integer(state.currentAyahIteration)} '
              'من ${ArabicNumerals.integer(state.ayahTotalPlays)}',
            ),
          if (state.rangeAdditionalRepeats > 0)
            Text(
              'الدورة ${ArabicNumerals.integer(state.currentRangeCycle)} '
              'من ${ArabicNumerals.integer(state.rangeTotalCycles)}',
            ),
        ],
      ),
    );
  }
}

class _QueueView extends StatelessWidget {
  const _QueueView({required this.items, required this.activeIndex});

  final List<ApplicationMediaMetadata> items;
  final int? activeIndex;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'قائمة التشغيل',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Center(
              child: Text(
                'لا توجد مقاطع في قائمة التشغيل',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: colors.textSecondary),
              ),
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 6),
            itemBuilder: (context, index) {
              final item = items[index];
              final active = index == activeIndex;
              final artist = _nonEmpty(item.artist);
              return Semantics(
                selected: active,
                label: active ? '${item.title}، يُشغّل الآن' : item.title,
                child: DecoratedBox(
                  key: ValueKey('queue-item-${item.id}'),
                  decoration: BoxDecoration(
                    color: active ? colors.selected : colors.surfaceSoft,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: active ? colors.primary : colors.outline,
                    ),
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsetsDirectional.symmetric(
                      horizontal: 14,
                      vertical: 2,
                    ),
                    leading: SizedBox.square(
                      dimension: 28,
                      child: Center(
                        child: active
                            ? Icon(
                                Icons.graphic_eq_rounded,
                                color: colors.primary,
                                size: 22,
                              )
                            : Text(
                                ArabicNumerals.integer(index + 1),
                                style: Theme.of(context).textTheme.labelLarge,
                              ),
                      ),
                    ),
                    title: Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: artist == null ? null : Text(artist, maxLines: 1),
                    trailing: item.duration > Duration.zero
                        ? Text(_formatDuration(item.duration))
                        : null,
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

class _EmptyPlayer extends StatelessWidget {
  const _EmptyPlayer({required this.colors});

  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        children: [
          Icon(Icons.headphones_rounded, size: 48, color: colors.textSecondary),
          const SizedBox(height: 12),
          Text(
            'لا يوجد تشغيل صوتي حاليًا',
            style: Theme.of(
              context,
            ).textTheme.bodyLarge?.copyWith(color: colors.textSecondary),
          ),
        ],
      ),
    );
  }
}

bool _hasPlayableItem(ApplicationMediaController controller) =>
    controller.isActive && controller.metadata != null;

/// Resolves the Radio feature controller when — and only when — it is the
/// actual active media owner, via the router's opaque typed supplement.
/// No titles, IDs, or labels are inspected.
RadioMediaController? _radioControllerOf(
  ApplicationMediaController controller,
) {
  if (controller is! ApplicationMediaSupplementProvider) return null;
  final supplement =
      (controller as ApplicationMediaSupplementProvider).mediaSupplement;
  return supplement is RadioMediaController ? supplement : null;
}

QuranMemorizationControls? _quranMemorizationControls(
  ApplicationMediaController controller,
) {
  if (controller is! ApplicationMediaSupplementProvider) return null;
  final supplement =
      (controller as ApplicationMediaSupplementProvider).mediaSupplement;
  return supplement is QuranMemorizationControls ? supplement : null;
}

VoidCallback? _playPauseAction(ApplicationMediaController controller) {
  final capabilities = controller.capabilities;
  if (controller.isPlaying) {
    return capabilities.canPause ? () => unawaited(controller.pause()) : null;
  }
  return capabilities.canPlay ? () => unawaited(controller.play()) : null;
}

String? _nonEmpty(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

double _progress(Duration position, Duration duration) {
  if (duration <= Duration.zero) return 0;
  return (position.inMicroseconds / duration.inMicroseconds).clamp(0.0, 1.0);
}

Duration _clampDuration(Duration value, Duration minimum, Duration maximum) {
  if (value < minimum) return minimum;
  if (value > maximum) return maximum;
  return value;
}

String _formatDuration(Duration duration) {
  final safe = duration < Duration.zero ? Duration.zero : duration;
  final hours = safe.inHours;
  final minutes = safe.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = safe.inSeconds.remainder(60).toString().padLeft(2, '0');
  final raw = hours > 0
      ? '$hours:$minutes:$seconds'
      : '${safe.inMinutes}:$seconds';
  return ArabicNumerals.digits(raw);
}
