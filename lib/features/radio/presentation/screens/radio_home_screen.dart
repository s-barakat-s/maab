import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_catalogue.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_look.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_metrics.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_parts.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_stage.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';

/// Prepares the local catalogue, then hands over to the radio's stage.
class RadioHomeScreen extends StatefulWidget {
  const RadioHomeScreen({required this.scope, super.key});

  final RadioFeatureScope scope;

  @override
  State<RadioHomeScreen> createState() => _RadioHomeScreenState();
}

class _RadioHomeScreenState extends State<RadioHomeScreen> {
  bool _ready = false, _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_prepare()));
  }

  Future<void> _prepare() async {
    if (_failed) setState(() => _failed = false);
    final scope = widget.scope;
    try {
      await scope.initialize();
      if (!mounted) return;
      // On a first visit the play button already has something to play.
      if (scope.selectedStation == null) {
        final first = radioFirstStation(scope);
        if (first != null) {
          scope.setTuningScope(
            scope.repository.eligibleStations,
            label: 'كل الإذاعات',
            preferredStationId: first.stationId,
          );
        }
      }
      setState(() => _ready = true);
    } on Object {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) => _ready
      ? RadioStage(scope: widget.scope)
      : _Preparing(failed: _failed, onRetry: () => unawaited(_prepare()));
}

/// The same ground the stage rises from, so nothing flashes in between.
class _Preparing extends StatelessWidget {
  const _Preparing({required this.failed, required this.onRetry});

  final bool failed;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    return Scaffold(
      backgroundColor: look.ground,
      body: Stack(
        children: [
          if (failed)
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(32),
                child: Column(
                  children: [
                    Text(
                      'تعذر تجهيز فهرس الإذاعات المحلي',
                      textAlign: TextAlign.center,
                      style: look.serif(22),
                    ),
                    const SizedBox(height: 24),
                    RadioPill(label: 'إعادة المحاولة', onTap: onRetry),
                  ],
                ),
              ),
            ),
          RadioPageHeader(
            metrics: RadioMetrics.of(context),
            title: failed ? 'الإذاعة' : '',
            onBack: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
    );
  }
}
