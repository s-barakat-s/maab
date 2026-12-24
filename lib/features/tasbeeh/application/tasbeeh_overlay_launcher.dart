import 'package:flutter/foundation.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:tasbeh/features/tasbeeh/domain/models/tasbeeh_settings.dart';
import 'package:tasbeh/features/floating_misbaha/domain/floating_motion.dart';
import 'tasbeeh_overlay_layout_controller.dart';
import 'package:tasbeh/features/tasbeeh/presentation/overlay/floating_window_layout.dart';

class TasbeehOverlayLauncher {
  const TasbeehOverlayLauncher._();

  static Future<void> restartOverlay({
    required TasbeehSettings settings,
  }) async {
    if (await FlutterOverlayWindow.isActive()) {
      debugPrint('Closing active overlay before restart');
      await FlutterOverlayWindow.closeOverlay();
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }

    await showOverlay(settings);
  }

  static Future<void> showOverlay(TasbeehSettings settings) async {
    final metrics = await TasbeehOverlayLayoutController.screenGeometry();
    final ratio = metrics.pixelRatio;
    final screen = metrics.size;
    final window =
        FloatingWindow.rest *
        FloatingWindowLayout.fitScale(settings.sizeScale, screen);
    final width = (window.width * ratio).round();
    final height = (window.height * ratio).round();
    final startPosition = OverlayPosition(
      settings.floatingSide == TasbeehSettings.sideLeft
          ? 0
          : screen.width - window.width,
      (screen.height - window.height) / 2,
    );
    await FlutterOverlayWindow.showOverlay(
      height: height,
      width: width,
      alignment: OverlayAlignment.topLeft,
      flag: OverlayFlag.defaultFlag,
      visibility: NotificationVisibility.visibilityPublic,
      overlayTitle: 'Floating Tasbeeh',
      overlayContent: 'Tasbeeh overlay is running',
      enableDrag: true,
      positionGravity: PositionGravity.auto,
      startPosition: startPosition,
    );
  }
}
