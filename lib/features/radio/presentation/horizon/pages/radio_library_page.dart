import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:tasbeh/features/radio/domain/radio_collection.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_catalogue.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_glyphs.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_look.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_metrics.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_parts.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_play_button.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_scene.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_stage.dart';
import 'package:tasbeh/features/radio/presentation/radio_collection_actions.dart';
import 'package:tasbeh/features/radio/presentation/radio_presentation_utils.dart';
import 'package:tasbeh/features/radio/presentation/radio_preset_actions.dart';
import 'package:tasbeh/features/radio/presentation/radio_routes.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_collection_detail_screen.dart';

enum _Shelf {
  favorites('المفضلة'),
  collections('مجموعاتي'),
  history('السجل');

  const _Shelf(this.title);

  final String title;
}

/// «مكتبتي»: the last voice, the quick stations, and everything kept.
class RadioLibraryPage extends StatefulWidget {
  const RadioLibraryPage({
    required this.host,
    required this.metrics,
    required this.scroll,
    super.key,
  });

  final RadioStageHost host;
  final RadioMetrics metrics;
  final ScrollController scroll;

  @override
  State<RadioLibraryPage> createState() => _RadioLibraryPageState();
}

class _RadioLibraryPageState extends State<RadioLibraryPage> {
  _Shelf _shelf = _Shelf.favorites;

  /// A heart taken back by mistake can be given again: the row stays until
  /// the list is opened anew.
  late List<RadioStation> _favorites =
      widget.host.scope.repository.favoriteStations;

  RadioStageHost get _host => widget.host;

  @override
  void initState() {
    super.initState();
    _host.scope.repository.addListener(_onLibrary);
  }

  @override
  void dispose() {
    _host.scope.repository.removeListener(_onLibrary);
    super.dispose();
  }

  void _onLibrary() => setState(() {
    final seen = {for (final station in _favorites) station.stationId};
    _favorites = [
      ..._favorites,
      for (final station in _host.scope.repository.favoriteStations)
        if (!seen.contains(station.stationId)) station,
    ];
  });

  void _choose(_Shelf shelf) {
    if (shelf == _shelf) return;
    _host.scope.requestSelectionHaptic();
    setState(() {
      _shelf = shelf;
      _favorites = _host.scope.repository.favoriteStations;
    });
  }

  void _browse() => _host.open(RadioPlace.explore);

  Future<void> _create() async {
    final name = await promptRadioCollectionName(
      context,
      title: 'مجموعة جديدة',
    );
    if (name == null || name.isEmpty) return;
    try {
      await _host.scope.repository.createCollection(name: name);
      if (mounted) _choose(_Shelf.collections);
    } on Object {
      _host.say('تعذر إنشاء المجموعة');
    }
  }

  void _openCollection(RadioCollection collection) => unawaited(
    Navigator.of(context).push(
      radioFadeRoute<void>(
        RadioCollectionDetailScreen(
          scope: _host.scope,
          collectionId: collection.id,
          onBrowse: () {
            Navigator.of(context).pop();
            _browse();
          },
        ),
      ),
    ),
  );

  Future<void> _clearHistory() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('مسح سجل الاستماع'),
          content: const Text(
            'لن يتأثر البث الحالي، ولا المفضلة، ولا المجموعات.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('مسح'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    try {
      await _host.scope.repository.clearHistory();
    } on Object {
      _host.say('تعذر مسح سجل الاستماع');
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.metrics;
    final look = RadioLook.of(context);
    final listTop = m.libraryApex + RadioMetrics.libraryPlay / 2 + 24;
    return Stack(
      children: [
        Positioned.fill(
          child: RadioListFade(
            from: m.headerBottom - 6,
            child: SingleChildScrollView(
              controller: widget.scroll,
              child: ConstrainedBox(
                // The sky keeps its place when a shorter shelf is chosen.
                constraints: BoxConstraints(
                  minHeight: m.height + m.libraryApex * .3,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: listTop,
                      child: _LastHeard(host: _host, metrics: m),
                    ),
                    _Presets(host: _host, metrics: m, onBrowse: _browse),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        m.side - 6,
                        28,
                        m.side - 6,
                        8,
                      ),
                      child: _Segments(shown: _shelf, onChanged: _choose),
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        m.side,
                        0,
                        m.side,
                        m.listEnd,
                      ),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 320),
                        switchInCurve: const Interval(
                          .35,
                          1,
                          curve: Curves.easeOut,
                        ),
                        switchOutCurve: const Interval(
                          .55,
                          1,
                          curve: Curves.easeIn,
                        ),
                        layoutBuilder: (current, previous) => Stack(
                          alignment: Alignment.topCenter,
                          children: [
                            // What leaves no longer pushes the page taller.
                            for (final child in previous)
                              Positioned(
                                top: 0,
                                left: 0,
                                right: 0,
                                child: IgnorePointer(child: child),
                              ),
                            ?current,
                          ],
                        ),
                        child: KeyedSubtree(
                          key: ValueKey(_shelf),
                          child: _content(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        RadioPageHeader(
          metrics: m,
          title: 'مكتبتي',
          onBack: _host.back,
          color: look.skyText,
          onSky: true,
          action: RadioRoundButton(
            label: 'مجموعة جديدة',
            background: look.skyFill,
            onTap: () => unawaited(_create()),
            child: RadioIcon(RadioGlyph.plus, color: look.skyText),
          ),
        ),
      ],
    );
  }

  Widget _content() {
    final repository = _host.scope.repository;
    switch (_shelf) {
      case _Shelf.favorites:
        if (_favorites.isEmpty) {
          return _Nothing(
            text: 'المس القلب في أي إذاعة تحبها، وستجدها هنا.',
            action: 'استكشف الإذاعات',
            onTap: _browse,
          );
        }
        return _Stations(
          host: _host,
          stations: _favorites,
          label: _shelf.title,
        );
      case _Shelf.collections:
        final collections = repository.collections;
        if (collections.isEmpty) {
          return _Nothing(
            text: 'اجمع إذاعاتك لكل وقت: قبل النوم، أو في الطريق.',
            action: 'مجموعة جديدة',
            onTap: () => unawaited(_create()),
          );
        }
        return Column(
          children: [
            for (final (i, collection) in collections.indexed)
              _Collection(
                host: _host,
                collection: collection,
                last: i == collections.length - 1,
                onOpen: () => _openCollection(collection),
              ),
          ],
        );
      case _Shelf.history:
        final recent = repository.recentStations;
        if (recent.isEmpty) {
          return _Nothing(
            text: 'ما تستمع إليه سيظهر هنا، الأحدث أولًا.',
            action: 'استكشف الإذاعات',
            onTap: _browse,
          );
        }
        return Column(
          children: [
            _Stations(host: _host, stations: recent, label: _shelf.title),
            const SizedBox(height: 20),
            RadioPill(
              label: 'مسح السجل',
              quiet: true,
              onTap: () => unawaited(_clearHistory()),
            ),
          ],
        );
    }
  }
}

/// The last voice, over the horizon the play button stands on.
class _LastHeard extends StatelessWidget {
  const _LastHeard({required this.host, required this.metrics});

  final RadioStageHost host;
  final RadioMetrics metrics;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    final m = metrics;
    final label = math.min(m.scaled(15), 40.0);
    return ListenableBuilder(
      listenable: host.scope,
      builder: (context, _) {
        final scope = host.scope;
        final on = scope.playbackState.hasActivePlaybackIntent;
        return Stack(
          children: [
            Positioned(
              left: 24,
              right: 24,
              top: m.libraryNameTop,
              height: label,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  on
                      ? 'تسمع الآن'
                      : scope.repository.lastStation == null
                      ? 'ابدأ مع'
                      : 'آخر ما سمعت',
                  style: look.sans(
                    15.5,
                    color: look.skyText.withValues(alpha: .86),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 24,
              right: 24,
              top: m.libraryNameTop + label,
              height: m.libraryNameHeight,
              child: RadioNameSwitcher(
                name:
                    radioStationDisplayNameOrNull(scope.selectedStation) ??
                    'اختر إذاعة',
                style: look.serif(44, color: look.skyText, height: 1.25),
                direction: host.direction,
                lines: m.short ? 1 : 2,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Five stations, one touch each, like the buttons of a car radio.
class _Presets extends StatelessWidget {
  const _Presets({
    required this.host,
    required this.metrics,
    required this.onBrowse,
  });

  final RadioStageHost host;
  final RadioMetrics metrics;
  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    final m = metrics;
    final scope = host.scope;
    return ListenableBuilder(
      listenable: scope,
      builder: (context, _) {
        final ids = scope.repository.presetStationIds;
        final stations = [
          for (final id in ids)
            id == null ? null : scope.repository.stationById(id),
        ];
        final among = stations.nonNulls.toList();
        final current = scope.selectedStation?.stationId;
        void edit(int slot) => unawaited(
          showRadioPresetEdit(
            context: context,
            scope: scope,
            slotIndex: slot,
            onBrowse: onBrowse,
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: m.side),
              child: Row(
                children: [
                  Expanded(child: Text('محطات سريعة', style: look.serif(21))),
                  if (among.isNotEmpty)
                    RadioPressable(
                      label: 'ترتيب المحطات السريعة',
                      onTap: () => unawaited(
                        showRadioPresetManager(
                          context: context,
                          scope: scope,
                          onBrowse: onBrowse,
                        ),
                      ),
                      sink: 0,
                      dim: .5,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'ترتيب',
                          style: look.sans(14.5, color: look.accent),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              padding: EdgeInsets.symmetric(horizontal: m.side - 8),
              child: Row(
                children: [
                  for (final (slot, station) in stations.indexed) ...[
                    if (slot > 0) const SizedBox(width: 12),
                    _Preset(
                      slot: slot,
                      station: station,
                      metrics: m,
                      on: station != null && station.stationId == current,
                      onTap: station == null
                          ? () => edit(slot)
                          : station.stationId == current
                          ? host.togglePlay
                          : () => host.play(station, among, 'محطات سريعة'),
                      onHold: () => edit(slot),
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Preset extends StatelessWidget {
  const _Preset({
    required this.slot,
    required this.station,
    required this.metrics,
    required this.on,
    required this.onTap,
    required this.onHold,
  });

  final int slot;
  final RadioStation? station;
  final RadioMetrics metrics;
  final bool on;
  final VoidCallback onTap, onHold;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    final station = this.station;
    final name = station == null ? 'أضف محطة' : radioPresetShortName(station);
    const white = Color(0xFFFFFFFF);
    final words = metrics.scaled(15, lines: 2, height: 1.3);
    return RadioPressable(
      label: 'المحطة ${slot + 1}، $name',
      selected: on,
      onTap: onTap,
      onLongPress: onHold,
      sink: .04,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        width: metrics.scaled(122, height: 1).clamp(122, 176),
        height: 72 + words + 16,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          border: Border.all(
            color: on ? const Color(0x00FFFFFF) : look.cardLine,
          ),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: on
                ? look.dark
                      ? const [Color(0xFF1E7A5C), Color(0xFF0C3B2D)]
                      : const [Color(0xFF17946C), Color(0xFF07503C)]
                : station == null
                ? [look.fill, look.fill]
                : [look.card, look.card],
          ),
          boxShadow: on
              ? look.primaryShadow
              : station == null
              ? const []
              : look.cardShadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 60,
              child: Text(
                '${slot + 1}',
                textScaler: TextScaler.noScaling,
                style: RadioLook.digits(
                  look.sans(
                    46,
                    height: 1.2,
                    color: on
                        ? white
                        : station == null
                        ? look.faint
                        : look.accent,
                  ),
                ),
              ),
            ),
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.bottomStart,
                child: Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: station == null
                      ? look.sans(13.5, color: look.faint)
                      : look.serif(
                          15,
                          height: 1.3,
                          color: on ? white : look.text,
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Segments extends StatelessWidget {
  const _Segments({required this.shown, required this.onChanged});

  final _Shelf shown;
  final ValueChanged<_Shelf> onChanged;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    final height = math.max(
      52.0,
      MediaQuery.textScalerOf(context).scale(14.5) * 1.4 + 26,
    );
    return Container(
      height: height,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: look.fill,
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 340),
            curve: Curves.easeInOutCubic,
            alignment: AlignmentDirectional(shown.index - 1.0, 0),
            child: FractionallySizedBox(
              widthFactor: 1 / _Shelf.values.length,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(height / 2),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: look.primary,
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final shelf in _Shelf.values)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: shelf == shown,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onChanged(shelf),
                      child: Center(
                        child: AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 260),
                          style: look.sans(
                            14.5,
                            color: shelf == shown ? look.onPrimary : look.soft,
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(shelf.title),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stations extends StatelessWidget {
  const _Stations({
    required this.host,
    required this.stations,
    required this.label,
  });

  final RadioStageHost host;
  final List<RadioStation> stations;
  final String label;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    return ListenableBuilder(
      listenable: host.scope,
      builder: (context, _) {
        final current = host.scope.selectedStation?.stationId;
        final kept = host.scope.repository.favoriteStationIds;
        return Column(
          children: [
            for (final (i, station) in stations.indexed)
              _StationRow(
                station: station,
                look: look,
                playing: station.stationId == current,
                loved: kept.contains(station.stationId),
                last: i == stations.length - 1,
                onTap: () => station.stationId == current
                    ? host.togglePlay()
                    : host.play(station, stations, label),
                onLove: () => unawaited(host.toggleFavorite(station)),
              ),
          ],
        );
      },
    );
  }
}

class _StationRow extends StatelessWidget {
  const _StationRow({
    required this.station,
    required this.look,
    required this.playing,
    required this.loved,
    required this.last,
    required this.onTap,
    required this.onLove,
  });

  final RadioStation station;
  final RadioLook look;
  final bool playing, loved, last;
  final VoidCallback onTap, onLove;

  @override
  Widget build(BuildContext context) {
    final name = radioStationDisplayName(station);
    final note =
        radioRecording(station) ??
        radioRiwayah(station) ??
        station.category.radioTitle;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: look.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: RadioPressable(
              label: '$name، $note',
              selected: playing,
              onTap: onTap,
              sink: 0,
              dim: .5,
              child: Container(
                constraints: const BoxConstraints(minHeight: 74),
                padding: const EdgeInsets.symmetric(vertical: 10),
                alignment: AlignmentDirectional.centerStart,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 250),
                      style: look.serif(
                        19,
                        color: playing ? look.accent : look.text,
                        height: 1.35,
                      ),
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      note,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: look.sans(13, color: look.faint),
                    ),
                  ],
                ),
              ),
            ),
          ),
          RadioRoundButton(
            label: loved ? 'احذف $name من المفضلة' : 'أضف $name إلى المفضلة',
            selected: loved,
            background: const Color(0x00000000),
            onTap: onLove,
            child: RadioHeart(on: loved, color: look.faint),
          ),
        ],
      ),
    );
  }
}

class _Collection extends StatelessWidget {
  const _Collection({
    required this.host,
    required this.collection,
    required this.last,
    required this.onOpen,
  });

  final RadioStageHost host;
  final RadioCollection collection;
  final bool last;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    final scope = host.scope;
    final stations = [
      for (final id in collection.stationIds) ?scope.repository.stationById(id),
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: look.line)),
      ),
      child: ListenableBuilder(
        listenable: scope,
        builder: (context, _) {
          final mine =
              scope.tuningLabel == collection.name &&
              stations.any(
                (s) => s.stationId == scope.selectedStation?.stationId,
              );
          final on = mine && scope.playbackState.hasActivePlaybackIntent;
          return Row(
            children: [
              Expanded(
                child: RadioPressable(
                  label:
                      '${collection.name}، ${radioCountLabel(stations.length)}',
                  onTap: onOpen,
                  sink: 0,
                  dim: .5,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 104),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    alignment: AlignmentDirectional.centerStart,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          collection.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: look.serif(28, height: 1.3),
                        ),
                        const SizedBox(height: 5),
                        RadioText(
                          radioCountLabel(stations.length),
                          look.sans(14, color: look.faint),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: stations.isEmpty ? .35 : 1,
                child: RadioPrimaryRound(
                  label: on ? 'إيقاف مؤقت' : 'شغّل ${collection.name}',
                  size: 56,
                  on: on,
                  quiet: !mine,
                  onTap: stations.isEmpty
                      ? null
                      : mine
                      ? host.togglePlay
                      : () => host.play(
                          stations.first,
                          stations,
                          collection.name,
                        ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Nothing extends StatelessWidget {
  const _Nothing({
    required this.text,
    required this.action,
    required this.onTap,
  });

  final String text, action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 30),
      child: Column(
        children: [
          Text(
            text,
            textAlign: TextAlign.center,
            style: look.sans(15.5, color: look.soft, height: 1.6),
          ),
          const SizedBox(height: 20),
          RadioPill(label: action, quiet: true, onTap: onTap),
        ],
      ),
    );
  }
}
