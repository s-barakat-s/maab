import 'dart:async';
import 'package:tasbeh/features/adhkar_strand/adhkar_strand.dart' as strand;
import 'package:tasbeh/features/adhkar_strand/data/maab_wird_session.dart';
import 'package:tasbeh/features/tasbeeh/domain/bead_style.dart' as beads;
import 'package:tasbeh/features/tasbeeh/data/repositories/tasbeeh_appearance_repository.dart'
    as appearance;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:tasbeh/core/assets/rafiqi_icons.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:flutter/services.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/adhkar/domain/entities/adhkar.dart';
import 'package:tasbeh/features/adhkar/domain/entities/wird_reader_mode.dart';
import 'package:tasbeh/features/adhkar/presentation/controllers/wird_reader_controller.dart';
import 'package:tasbeh/features/adhkar/presentation/screens/dhikr_details_screen.dart';
import 'package:tasbeh/features/adhkar_audio/application/dhikr_audio_controller.dart';
import 'package:tasbeh/features/adhkar_audio/application/dhikr_audio_runtime.dart';
import 'package:tasbeh/features/adhkar_audio/data/dhikr_audio_manifest_repository.dart';
import 'package:tasbeh/features/adhkar_audio/domain/dhikr_audio.dart';
import 'package:tasbeh/features/settings/data/repositories/app_preferences_repository.dart';
import 'package:tasbeh/shared/widgets/app_glass_surface.dart';
import 'package:tasbeh/shared/widgets/app_decorative_background.dart';
import 'package:tasbeh/shared/widgets/app_theme_artwork.dart';
import 'package:tasbeh/shared/widgets/rafiqi_svg_icon.dart';
import 'package:tasbeh/features/tasbeeh/data/repositories/tasbeeh_appearance_repository.dart'
    show TasbeehBeadStyle;
import 'package:tasbeh/features/tasbeeh/presentation/widgets/tasbeeh_strand.dart'
    show TasbeehBeadSwatch;

part '../widgets/reader/dhikr_card.dart';
part '../widgets/reader/dhikr_deck.dart';
part '../widgets/reader/reader_chrome.dart';
part '../widgets/reader/focus_reader_view.dart';
part '../widgets/reader/list_reader_view.dart';
part '../widgets/reader/reading_reader_view.dart';
part '../widgets/reader/reader_mode_selector.dart';
part '../widgets/reader/dhikr_details_transition.dart';
part '../widgets/reader/audio_controls.dart';

class WirdReaderScreen extends StatefulWidget {
  const WirdReaderScreen({
    required this.category,
    required this.vibrationEnabled,
    required this.soundEnabled,
    this.morphTransition,
    this.audioRuntimeInitializer,
    this.openAudioOnEntry = false,
    super.key,
  });

  final AdhkarCategory category;
  final bool vibrationEnabled;
  final bool soundEnabled;
  final bool openAudioOnEntry;

  /// Overrides the shared runtime initializer in focused widget tests.
  /// Production readers always use [DhikrAudioRuntime.instance].
  final Future<DhikrAudioRuntime> Function()? audioRuntimeInitializer;

  /// When provided, the header morphs from the Adhkar Hub hero (same tag)
  /// and the body fades/slides in during the later part of the flight.
  final MorphTransitionSpec? morphTransition;

  /// Stable shared-element tag for the hub hero ↔ reader header morph.
  static String heroTagFor(String collectionId) =>
      'adhkar_header_$collectionId';

  /// Shared flight shuttle: cross-fades hub hero content into the compact
  /// reader header while the Hero system animates the rect. Wrapped in a
  /// transparent Material so nothing flashes white and clipping stays stable.
  static Widget heroFlightShuttle(
    BuildContext flightContext,
    Animation<double> animation,
    HeroFlightDirection flightDirection,
    BuildContext fromHeroContext,
    BuildContext toHeroContext,
  ) {
    final fromChild = (fromHeroContext.widget as Hero).child;
    final toChild = (toHeroContext.widget as Hero).child;
    final fromSize = (fromHeroContext.findRenderObject()! as RenderBox).size;
    final toSize = (toHeroContext.findRenderObject()! as RenderBox).size;
    // Keep each endpoint at its natural layout size throughout the flight.
    // In particular, never lay out the Hub's Column at the compact bar height.
    Widget endpoint(Widget child, Size size) => FittedBox(
      fit: BoxFit.fill,
      child: SizedBox(width: size.width, height: size.height, child: child),
    );
    return Material(
      type: MaterialType.transparency,
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, _) {
          final t = animation.value.clamp(0.0, 1.0);
          return Stack(
            fit: StackFit.expand,
            children: [
              endpoint(
                flightDirection == HeroFlightDirection.push
                    ? fromChild
                    : toChild,
                flightDirection == HeroFlightDirection.push ? fromSize : toSize,
              ),
              Opacity(
                opacity: t,
                child: endpoint(
                  flightDirection == HeroFlightDirection.push
                      ? toChild
                      : fromChild,
                  flightDirection == HeroFlightDirection.push
                      ? toSize
                      : fromSize,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  State<WirdReaderScreen> createState() => _WirdReaderScreenState();
}

/// Parameters handed to the reader so the hub hero and the reader header can
/// participate in one continuous shared-element transition.
class MorphTransitionSpec {
  const MorphTransitionSpec({required this.controller});

  final Animation<double> controller;
}

class _WirdReaderScreenState extends State<WirdReaderScreen>
    with WidgetsBindingObserver {
  late final WirdReaderController _reader = WirdReaderController(
    category: widget.category,
  );
  DateTime? _lastCounterTapAt;
  // Completed items can be browsed without moving the persisted reading cursor.
  int? _reviewIndex;
  int get _focusIndex => _mode == WirdReaderMode.focus
      ? _strandController?.index ?? _reader.index
      : _reviewIndex ?? _reader.index;
  strand.WirdController? _strandController;
  MaabWirdSession? _strandSession;
  int _strandGeneration = 0;
  bool _appearanceReady = false;
  final _appearance = appearance.TasbeehAppearanceRepository.instance;
  TasbeehBeadStyle _focusColor = TasbeehBeadStyle.amber;
  final _preferences = AppPreferencesRepository.instance;
  late WirdReaderMode _mode = _preferences.value.readerMode;
  late bool _hapticEnabled = _preferences.value.adhkarVibrationEnabled;
  late bool _audioEnabled = _preferences.value.adhkarSoundEnabled;
  final ValueNotifier<double> _readingScrollProgress = ValueNotifier(0);
  int _readingSessionGeneration = 0;
  DhikrAudioRuntime? _audioRuntime;
  Future<DhikrAudioRuntime?>? _audioInitialization;
  bool _audioListenersAttached = false;
  bool _audioInitializing = false;
  bool _audioActionPending = false;
  bool _audioUpdatePending = false;

  DhikrAudioController? get _audio => _audioRuntime?.playback;

  Animation<double>? get _morph => widget.morphTransition?.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reader.addListener(_onReaderChanged);
    _preferences.adhkarFeedbackChanges.addListener(_onPreferencesChanged);
    _preferences.readerModeChanges.addListener(_onPreferencesChanged);
    _reader.initialize();
    if (widget.openAudioOnEntry) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_openAudioOptions());
      });
    }
    unawaited(_loadFocusColor());
    if (widget.audioRuntimeInitializer == null &&
        DhikrAudioRuntime.instance.isInitialized) {
      _audioRuntime = DhikrAudioRuntime.instance;
      _attachAudioListeners(_audioRuntime!);
    }
  }

  Future<void> _loadFocusColor() async {
    await _appearance.initialize();
    if (mounted) {
      setState(() {
        _focusColor = _appearance.style;
        _appearanceReady = true;
      });
    }
  }

  void _onReaderChanged() {
    if (_reader.isComplete &&
        _mode == WirdReaderMode.reading &&
        _readingScrollProgress.value != 1) {
      _readingScrollProgress.value = 1;
    }
    if (mounted) setState(() {});
  }

  void _onPreferencesChanged() {
    if (!mounted) return;
    final value = _preferences.value;
    if (_mode == value.readerMode &&
        _hapticEnabled == value.adhkarVibrationEnabled &&
        _audioEnabled == value.adhkarSoundEnabled) {
      return;
    }
    setState(() {
      if (_mode != value.readerMode) {
        _reviewIndex = null;
        if (value.readerMode == WirdReaderMode.focus) {
          unawaited(_loadFocusColor());
        }
      }
      _mode = value.readerMode;
      _hapticEnabled = value.adhkarVibrationEnabled;
      _audioEnabled = value.adhkarSoundEnabled;
    });
  }

  void _onAudioChanged() {
    if (!mounted) return;
    final phase = WidgetsBinding.instance.schedulerPhase;
    final isBuilding =
        phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks;
    if (isBuilding) {
      if (_audioUpdatePending) return;
      _audioUpdatePending = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _audioUpdatePending = false;
        if (!mounted) return;
        setState(() {});
      });
    } else {
      setState(() {});
    }
  }

  Future<DhikrAudioRuntime?> _ensureAudio() async {
    if (_audioRuntime != null) {
      _attachAudioListeners(_audioRuntime!);
      return _audioRuntime;
    }
    final pending = _audioInitialization;
    if (pending != null) return pending;

    final initialization = _initializeAudio();
    _audioInitialization = initialization;
    return initialization;
  }

  Future<DhikrAudioRuntime?> _initializeAudio() async {
    if (mounted) setState(() => _audioInitializing = true);
    try {
      final runtime = widget.audioRuntimeInitializer == null
          ? await _initializeSharedAudioRuntime()
          : await widget.audioRuntimeInitializer!();
      if (!mounted) return null;
      _attachAudioListeners(runtime);
      if (_audioRuntime != runtime) {
        setState(() => _audioRuntime = runtime);
      }
      return runtime;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تهيئة تشغيل الأذكار الصوتية')),
        );
      }
      return null;
    } finally {
      _audioInitialization = null;
      if (mounted) setState(() => _audioInitializing = false);
    }
  }

  Future<DhikrAudioRuntime> _initializeSharedAudioRuntime() async {
    final runtime = DhikrAudioRuntime.instance;
    await runtime.initialize();
    return runtime;
  }

  void _attachAudioListeners(DhikrAudioRuntime runtime) {
    if (!_audioListenersAttached) {
      _audioListenersAttached = true;
      runtime.playback.addListener(_onAudioChanged);
      runtime.downloads.addListener(_onAudioChanged);
    }
  }

  void _detachAudioListeners() {
    if (_audioListenersAttached && _audioRuntime != null) {
      _audioRuntime!.playback.removeListener(_onAudioChanged);
      _audioRuntime!.downloads.removeListener(_onAudioChanged);
      _audioListenersAttached = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _reviewIndex = null;
      final refresh = _reader.needsDayRefresh;
      _reader.resumeIfDayChanged().then((_) {
        if (mounted && refresh) setState(() => _strandGeneration++);
      });
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _reader.removeListener(_onReaderChanged);
    _preferences.adhkarFeedbackChanges.removeListener(_onPreferencesChanged);
    _preferences.readerModeChanges.removeListener(_onPreferencesChanged);
    _detachAudioListeners();
    _reader.dispose();
    _readingScrollProgress.dispose();
    super.dispose();
  }

  Future<void> _undo() async {
    if (!_reader.canUndo) return;
    _reviewIndex = null;
    await _strandSession?.flushed;
    await _reader.undo();
    if (mounted) setState(() => _strandGeneration++);
  }

  Future<void> _restart() async {
    _reviewIndex = null;
    if (_mode == WirdReaderMode.reading) {
      _readingScrollProgress.value = 0;
      setState(() => _readingSessionGeneration++);
    }
    await _strandSession?.flushed;
    await _reader.restart();
    if (mounted) setState(() => _strandGeneration++);
  }

  Future<void> _decrementItem(
    DhikrItem item, {
    Future<void> Function()? animateRemoval,
  }) async {
    if (_reader.isTransitioning || _reader.isItemCompleted(item.id)) return;
    // Guard against an accidental double-tap counting twice; deliberate
    // rapid counting (slower than this window) still registers every tap.
    final now = DateTime.now();
    if (_lastCounterTapAt != null &&
        now.difference(_lastCounterTapAt!) <
            const Duration(milliseconds: 120)) {
      return;
    }
    _lastCounterTapAt = now;

    if (!item.isPrelude && _hapticEnabled) {
      HapticFeedback.selectionClick();
    }
    if (!item.isPrelude && _audioEnabled) {
      SystemSound.play(SystemSoundType.click);
    }
    await _reader.decrementItem(item.id, animateRemoval: animateRemoval);
  }

  Future<void> _selectMode(WirdReaderMode mode) async {
    if (_mode == mode) return;
    await _strandSession?.flushed;
    if (!mounted) return;
    if (mode == WirdReaderMode.focus) unawaited(_loadFocusColor());
    setState(() {
      _mode = mode;
      _reviewIndex = null;
    });
    if (mode == WirdReaderMode.reading && _reader.isComplete) {
      _readingScrollProgress.value = 1;
    }
    await _preferences.setReaderMode(mode);
  }

  Widget _strandFocus(BuildContext context) {
    if (_reader.isLoading || !_appearanceReady) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final session = _strandSession ??= MaabWirdSession(_reader);
    final prefs = _appearance;
    return Scaffold(
      body: SafeArea(
        top: false,
        bottom: false,
        child: SizedBox.expand(
          child: strand.WirdScreen(
            key: ValueKey((widget.category.id, _strandGeneration)),
            wird: session.wird,
            dark: Theme.of(context).brightness == Brightness.dark,
            initialStep: session.initialStep,
            initialCount: session.initialCount,
            initialCompleted: _reader.isComplete,
            vibration: _hapticEnabled,
            style: prefs.style == appearance.TasbeehBeadStyle.lapis
                ? beads.BeadStyle.sapphire
                : beads.BeadStyle.values.byName(prefs.style.name),
            countForStep: session.countForStep,
            onController: (controller) => _strandController = controller,
            onProgress: (step, count) {
              if (count > 0 &&
                  _audioEnabled &&
                  !widget.category.items[step].isPrelude) {
                SystemSound.play(SystemSoundType.click);
              }
              session.onProgress(step, count);
            },
            onFinished: () => unawaited(session.onFinished()),
            onRestart: _restart,
            onOptions: _focusOptions,
            onDetails: (step) => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) =>
                    DhikrDetailsScreen(item: widget.category.items[step]),
              ),
            ),
            onStyleSaved: (style) => unawaited(
              prefs.setAppearance(
                style == beads.BeadStyle.sapphire
                    ? appearance.TasbeehBeadStyle.lapis
                    : appearance.TasbeehBeadStyle.values.byName(style.name),
                prefs.beadCount,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _focusOptions() async {
    final action = await showModalBottomSheet<_FocusAction>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => _FocusOptions(
        canUndo: _reader.canUndo,
        reviewing: _reviewIndex != null,
        haptic: _hapticEnabled,
        color: _focusColor,
        onColor: (style) async {
          Navigator.pop(context);
          setState(() => _focusColor = style);
          await _appearance.setAppearance(style, _appearance.beadCount);
        },
      ),
    );
    if (!mounted) return;
    switch (action) {
      case _FocusAction.audio:
        await _focusAudio();
      case _FocusAction.restart:
        await _restart();
      case _FocusAction.undo:
        await _undo();
      case _FocusAction.repeat:
        final index = _reviewIndex;
        if (index != null) {
          _reviewIndex = null;
          await _reader.restartItem(widget.category.items[index].id);
        }
      case _FocusAction.list:
        await _selectMode(WirdReaderMode.list);
      case _FocusAction.reading:
        await _selectMode(WirdReaderMode.reading);
      case _FocusAction.haptic:
        await _toggleHaptic();
      case null:
        break;
    }
  }

  Future<void> _focusAudio() async {
    if (_audioInitializing || _audioActionPending) return;
    final item = _reader.isLoading || _reader.isComplete
        ? null
        : widget.category.items[_focusIndex];
    final single = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: ListenableBuilder(
            listenable: Listenable.merge([_audio]),
            builder: (_, _) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (item != null)
                  ListTile(
                    leading: const Icon(Icons.volume_up_outlined),
                    title: const Text('الاستماع إلى الذكر الحالي'),
                    onTap: () => Navigator.pop(sheet, true),
                  ),
                _CollectionAudioBar(
                  audio: _audio,
                  initializing: _audioInitializing,
                  manifests:
                      _audioRuntime?.manifests ??
                      const DhikrAudioManifestRepository(),
                  collectionId: widget.category.id,
                  onOpen: () => Navigator.pop(sheet, false),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (mounted && single != null) {
      await _openAudioOptions(item: single ? item : null);
    }
  }

  Future<void> _toggleHaptic() =>
      _preferences.setAdhkarVibration(!_hapticEnabled);

  Future<void> _openAudioOptions({DhikrItem? item}) async {
    if (_audioActionPending) return;
    _audioActionPending = true;
    try {
      final runtime = await _ensureAudio();
      if (!mounted || runtime == null) return;
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (context) => _ReciterSelectorSheet(
          runtime: runtime,
          collectionId: widget.category.id,
          dhikrId: item?.id,
          onPlay: (mode) async {
            Navigator.of(context).pop();
            if (item == null && _mode == WirdReaderMode.focus) {
              await _selectMode(WirdReaderMode.list);
            }
            final played = item == null
                ? await runtime.playback.playAll(
                    collectionId: widget.category.id,
                    items: widget.category.items,
                    playbackMode: mode,
                  )
                : await runtime.playback.playOne(
                    collectionId: widget.category.id,
                    item: item,
                    playbackMode: mode,
                  );
            if (!played && mounted) {
              ScaffoldMessenger.of(this.context).showSnackBar(
                const SnackBar(
                  content: Text('الصوت غير متاح أو لم يُنزّل لهذا الذكر'),
                ),
              );
            }
          },
        ),
      );
    } finally {
      _audioActionPending = false;
    }
  }

  Widget _buildHeader(BuildContext context) {
    return _MorphingReaderHeader(
      category: widget.category,
      morph: _morph,
      onBackPressed: () => Navigator.of(context).pop(),
      mode: _mode,
      onModeSelected: _selectMode,
      canUndo: _reader.canUndo,
      onUndo: _undo,
      hapticEnabled: _hapticEnabled,
      onToggleHaptic: _toggleHaptic,
      progress: _reader.progress,
      readingProgress: _readingScrollProgress,
    );
  }

  @override
  Widget build(BuildContext context) {
    final focus = _mode == WirdReaderMode.focus;
    if (focus) return _strandFocus(context);
    final morph = _morph;
    final body = _reader.isLoading
        ? const Center(child: CircularProgressIndicator())
        : _buildReaderBody(context);
    final readerBody = SafeArea(
      top: false,
      child: focus
          ? body
          : Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
              child: body,
            ),
    );
    final presentedBody = morph == null
        ? readerBody
        : AnimatedBuilder(
            animation: morph,
            child: readerBody,
            builder: (context, child) {
              final bodyT = const Interval(
                .65,
                1,
                curve: Curves.easeOutCubic,
              ).transform(morph.value.clamp(0.0, 1.0));
              return IgnorePointer(
                ignoring: morph.status != AnimationStatus.completed,
                child: Opacity(
                  opacity: bodyT,
                  child: Transform.translate(
                    offset: Offset(0, 14 * (1 - bodyT)),
                    child: child,
                  ),
                ),
              );
            },
          );
    final page = AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarIconBrightness:
            focus && Theme.of(context).brightness == Brightness.light
            ? Brightness.dark
            : Brightness.light,
        statusBarBrightness:
            focus && Theme.of(context).brightness == Brightness.light
            ? Brightness.light
            : Brightness.dark,
        statusBarColor: Colors.transparent,
        systemStatusBarContrastEnforced: false,
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Column(
          children: [
            _buildHeader(context),
            Expanded(child: presentedBody),
          ],
        ),
      ),
    );
    if (!focus) return AppDecorativeBackground(child: page);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: dark
                ? const [
                    Color(0xff0a2823),
                    Color(0xff041713),
                    Color(0xff03120e),
                  ]
                : const [
                    Color(0xfff6eed7),
                    Color(0xfff9f3e6),
                    Color(0xfff5f0e4),
                  ],
          ),
        ),
        child: page,
      ),
    );
  }

  Widget _buildReaderBody(BuildContext context) {
    final total = _reader.total;
    return Column(
      children: [
        const SizedBox(height: 12),
        _CollectionAudioBar(
          audio: _audio,
          initializing: _audioInitializing,
          manifests:
              _audioRuntime?.manifests ?? const DhikrAudioManifestRepository(),
          collectionId: widget.category.id,
          onOpen: () => _openAudioOptions(),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: BackdropGroup(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: _reader.isComplete
                  ? _CompletionState(
                      key: const ValueKey('reader-complete'),
                      total: total,
                      onRestart: _restart,
                    )
                  : _mode == WirdReaderMode.list
                  ? _ListReaderView(
                      key: const ValueKey('list-reader'),
                      reader: _reader,
                      onDecrement: _decrementItem,
                      onRestart: _restart,
                      audio: _audio,
                      onAudioPressed: (item) => _openAudioOptions(item: item),
                    )
                  : _ReadingReaderView(
                      key: ValueKey(
                        'reading-reader-$_readingSessionGeneration',
                      ),
                      category: widget.category,
                      sessionGeneration: _readingSessionGeneration,
                      onProgressChanged: (value) {
                        _readingScrollProgress.value = value;
                      },
                      onComplete: _reader.completeFromReading,
                    ),
            ),
          ),
        ),
      ],
    );
  }
}
