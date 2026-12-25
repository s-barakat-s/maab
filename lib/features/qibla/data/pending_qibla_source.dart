import 'package:flutter/foundation.dart';

import '../domain/qibla_reading.dart';

/// Stands in until location and compass are connected. It never reports a
/// direction, so the page cannot point the wrong way.
class PendingQiblaSource implements QiblaSource {
  const PendingQiblaSource({required this.onAction});

  /// Either button of the location scene was pressed.
  final VoidCallback onAction;

  @override
  ValueListenable<QiblaReading> get reading => const _NoPlaceYet();

  @override
  void requestLocation() => onAction();

  @override
  void chooseCity() => onAction();
}

class _NoPlaceYet implements ValueListenable<QiblaReading> {
  const _NoPlaceYet();

  @override
  QiblaReading get value =>
      const QiblaReading(status: QiblaStatus.needsLocation);

  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}
}
