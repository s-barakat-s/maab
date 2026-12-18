import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';

@immutable
class RadioVisualTokens {
  const RadioVisualTokens({
    required this.pageBackground,
    required this.enclosure,
    required this.enclosureShadow,
    required this.speakerFabric,
    required this.speakerThread,
    required this.lcdSurface,
    required this.lcdText,
    required this.lcdMuted,
    required this.brass,
    required this.brassHighlight,
    required this.control,
    required this.controlForeground,
    required this.recess,
    required this.cabinetTop,
    required this.cabinetBottom,
    required this.woodFrame,
    required this.woodFrameDark,
    required this.woodHighlight,
    required this.leather,
    required this.leatherDark,
    required this.stitch,
    required this.metalTrim,
    required this.ivoryKey,
    required this.ivoryKeyEdge,
    required this.keyText,
    required this.keyMuted,
    required this.outsideCabinet,
    required this.ivoryKeyTop,
    required this.ivoryKeyMid,
    required this.ivoryKeyLower,
    required this.ivoryKeyThickness,
    required this.keyLettering,
    required this.selectedKeyTop,
    required this.selectedKeyBottom,
    required this.selectedKeyText,
    required this.grilleChampagneLight,
    required this.grilleChampagneMid,
    required this.grilleChampagneDark,
    required this.lcdGlassDeep,
    required this.lcdGlassGlow,
    required this.lcdRecessEdge,
    required this.brassBezelLight,
    required this.brassBezelDark,
    required this.liveDot,
    required this.liveCapsule,
  });

  final Color pageBackground;
  final Color enclosure;
  final Color enclosureShadow;
  final Color speakerFabric;
  final Color speakerThread;
  final Color lcdSurface;
  final Color lcdText;
  final Color lcdMuted;
  final Color brass;
  final Color brassHighlight;
  final Color control;
  final Color controlForeground;
  final Color recess;

  /// R9 premium cabinet materials.
  final Color cabinetTop;
  final Color cabinetBottom;
  final Color woodFrame;
  final Color woodFrameDark;
  final Color woodHighlight;
  final Color leather;
  final Color leatherDark;
  final Color stitch;
  final Color metalTrim;
  final Color ivoryKey;
  final Color ivoryKeyEdge;
  final Color keyText;
  final Color keyMuted;

  /// Text/icons sitting on the page background outside the cabinet
  /// (for example the edit-presets link); must stay readable in dark.
  final Color outsideCabinet;

  /// FIX 03-E physical material palette (same hardware in both themes).
  final Color ivoryKeyTop;
  final Color ivoryKeyMid;
  final Color ivoryKeyLower;
  final Color ivoryKeyThickness;
  final Color keyLettering;
  final Color selectedKeyTop;
  final Color selectedKeyBottom;
  final Color selectedKeyText;
  final Color grilleChampagneLight;
  final Color grilleChampagneMid;
  final Color grilleChampagneDark;
  final Color lcdGlassDeep;
  final Color lcdGlassGlow;
  final Color lcdRecessEdge;
  final Color brassBezelLight;
  final Color brassBezelDark;
  final Color liveDot;
  final Color liveCapsule;

  factory RadioVisualTokens.of(BuildContext context) {
    final colors = context.appColors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (dark) {
      return RadioVisualTokens(
        pageBackground: const Color(0xFF14251D),
        enclosure: Color.lerp(const Color(0xFF304638), colors.surface, .16)!,
        enclosureShadow: const Color(0xFF08110D),
        speakerFabric: const Color(0xFFCBB58A),
        speakerThread: const Color(0xFF5C3E23),
        lcdSurface: const Color(0xFF102D1C),
        lcdText: const Color(0xFFDDE7C4),
        lcdMuted: const Color(0xFFC2D2AC),
        brass: const Color(0xFFB79254),
        brassHighlight: const Color(0xFFE3C88D),
        control: Color.lerp(const Color(0xFF345D43), colors.primary, .14)!,
        controlForeground: const Color(0xFFF0F3DF),
        recess: const Color(0xFF16241C),
        cabinetTop: const Color(0xFF173D2A),
        cabinetBottom: const Color(0xFF102C20),
        woodFrame: const Color(0xFF79502F),
        woodFrameDark: const Color(0xFF4B2A17),
        woodHighlight: const Color(0xFFB1733D),
        leather: const Color(0xFF6A3218),
        leatherDark: const Color(0xFF35160C),
        stitch: const Color(0xFFE8D6AF),
        metalTrim: const Color(0xFFC7C2AF),
        ivoryKey: const Color(0xFFF0DDB6),
        ivoryKeyEdge: const Color(0xFFB89A60),
        keyText: const Color(0xFF14361A),
        keyMuted: const Color(0xFF55634B),
        outsideCabinet: const Color(0xFFD8E4C2),
        ivoryKeyTop: const Color(0xFFFFF3DA),
        ivoryKeyMid: const Color(0xFFF0DDB6),
        ivoryKeyLower: const Color(0xFFDCC08D),
        ivoryKeyThickness: const Color(0xFFB89A60),
        keyLettering: const Color(0xFF14361A),
        selectedKeyTop: const Color(0xFF226B3D),
        selectedKeyBottom: const Color(0xFF123D22),
        selectedKeyText: const Color(0xFFFFF3DA),
        grilleChampagneLight: const Color(0xFFF6E3B4),
        grilleChampagneMid: const Color(0xFFDDBE85),
        grilleChampagneDark: const Color(0xFFA9854F),
        lcdGlassDeep: const Color(0xFF08220F),
        lcdGlassGlow: const Color(0xFF23804A),
        lcdRecessEdge: const Color(0xFF04150A),
        brassBezelLight: const Color(0xFFF0D9A0),
        brassBezelDark: const Color(0xFF8A6A34),
        liveDot: const Color(0xFF3DDC5A),
        liveCapsule: const Color(0xFF0C3319),
      );
    }
    return RadioVisualTokens(
      pageBackground: const Color(0xFFF2F2E4),
      enclosure: Color.lerp(const Color(0xFFDADBC5), colors.background, .10)!,
      enclosureShadow: const Color(0xFF6F725F),
      speakerFabric: const Color(0xFFCBB58A),
      speakerThread: const Color(0xFF5A3B20),
      lcdSurface: const Color(0xFF102D1C),
      lcdText: const Color(0xFFE0E8C4),
      lcdMuted: const Color(0xFFC9D8B4),
      brass: const Color(0xFFB79254),
      brassHighlight: const Color(0xFFE8CA8B),
      control: const Color(0xFF345D43),
      controlForeground: const Color(0xFFF2F2E4),
      recess: const Color(0xFF89917C),
      cabinetTop: const Color(0xFF173D2A),
      cabinetBottom: const Color(0xFF102C20),
      woodFrame: const Color(0xFF79502F),
      woodFrameDark: const Color(0xFF4B2A17),
      woodHighlight: const Color(0xFFB9773C),
      leather: const Color(0xFF71371B),
      leatherDark: const Color(0xFF3A190D),
      stitch: const Color(0xFFF0DFB8),
      metalTrim: const Color(0xFFD0CCBA),
      ivoryKey: const Color(0xFFF0DDB6),
      ivoryKeyEdge: const Color(0xFFB89A60),
      keyText: const Color(0xFF14361A),
      keyMuted: const Color(0xFF5A6A4E),
      outsideCabinet: const Color(0xFF2E5240),
      ivoryKeyTop: const Color(0xFFFFF3DA),
      ivoryKeyMid: const Color(0xFFF0DDB6),
      ivoryKeyLower: const Color(0xFFDCC08D),
      ivoryKeyThickness: const Color(0xFFB89A60),
      keyLettering: const Color(0xFF14361A),
      selectedKeyTop: const Color(0xFF226B3D),
      selectedKeyBottom: const Color(0xFF123D22),
      selectedKeyText: const Color(0xFFFFF3DA),
      grilleChampagneLight: const Color(0xFFF6E3B4),
      grilleChampagneMid: const Color(0xFFDDBE85),
      grilleChampagneDark: const Color(0xFFA9854F),
      lcdGlassDeep: const Color(0xFF08220F),
      lcdGlassGlow: const Color(0xFF23804A),
      lcdRecessEdge: const Color(0xFF04150A),
      brassBezelLight: const Color(0xFFF0D9A0),
      brassBezelDark: const Color(0xFF8A6A34),
      liveDot: const Color(0xFF3DDC5A),
      liveCapsule: const Color(0xFF0C3319),
    );
  }
}
