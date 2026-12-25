import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:tasbeh/features/adhkar_horizon/presentation/painters/horizon_painter.dart';
import 'package:tasbeh/features/journey/domain/journey_words.dart';
import 'package:tasbeh/features/journey/presentation/widgets/journey_hero.dart';
import 'package:tasbeh/shared/horizon/horizon_palette.dart';
import 'package:tasbeh/shared/horizon/horizon_sky.dart';

const _size = Size(390, 520);
const _scale = 1080 / 390;
const _line = 330.0;

/// A 1080 wide picture of the streak, in the colours of the page.
Future<Uint8List> renderJourneyShareImage({
  required int streak,
  required HorizonPalette palette,
}) async {
  if (palette.dark) await HorizonShader.load();
  final shader = palette.dark ? HorizonShader.create() : null;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(_scale);
  paintHorizonSky(
    canvas,
    _size,
    tone: HorizonTone.emerald,
    apex: _line,
    dark: palette.dark,
    pixels: _scale,
    shader: shader,
  );
  JourneyNumberPainter(
    number: streak,
    line: _line,
    dark: palette.dark,
  ).paint(canvas, _size);
  void words(String text, TextStyle style, double top) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.rtl,
    )..layout();
    painter
      ..paint(canvas, Offset((_size.width - painter.width) / 2, top))
      ..dispose();
  }

  words(JourneyWords.streakTitle(streak), palette.serif(40), _line + 40);
  words('مآب', palette.sans(14, color: palette.faint), _size.height - 46);

  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(
      (_size.width * _scale).round(),
      (_size.height * _scale).round(),
    );
    try {
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      if (png == null) throw Exception('Unable to encode the journey image');
      return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
    shader?.dispose();
  }
}
