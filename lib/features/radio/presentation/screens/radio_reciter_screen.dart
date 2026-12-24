import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/domain/radio_category.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_screen_shell.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_category_artwork.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_station_tile.dart';
import '../radio_presentation_utils.dart';

class RadioReciterScreen extends StatelessWidget {
  const RadioReciterScreen({
    required this.scope,
    required this.reciterCode,
    super.key,
  });

  final RadioFeatureScope scope;
  final String reciterCode;

  @override
  Widget build(BuildContext context) {
    final stations =
        scope.repository.stationsByReciterCode[reciterCode] ??
        const <RadioStation>[];
    final name = stations.isEmpty
        ? 'قارئ غير متاح'
        : stations.first.reciterName ?? radioStationDisplayName(stations.first);
    return RadioScreenShell(
      title: name,
      subtitle: '${stations.length} إذاعة متاحة',
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            sliver: SliverToBoxAdapter(
              child: _ReciterHero(
                name: name,
                count: stations.length,
                onPlay: stations.isEmpty
                    ? null
                    : () => unawaited(
                        scope.playStation(
                          stations.first,
                          scope: stations,
                          scopeLabel: name,
                        ),
                      ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 36),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate((context, index) {
                final station = stations[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: RadioStationTile(
                    scope: scope,
                    station: station,
                    tuningScope: stations,
                    scopeLabel: name,
                  ),
                );
              }, childCount: stations.length),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReciterHero extends StatelessWidget {
  const _ReciterHero({
    required this.name,
    required this.count,
    required this.onPlay,
  });

  final String name;
  final int count;
  final VoidCallback? onPlay;

  String get _monogram {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'ق';
    for (final prefix in const ['الشيخ ', 'القارئ ', 'الدكتور ']) {
      if (trimmed.startsWith(prefix) && trimmed.length > prefix.length) {
        return trimmed.substring(prefix.length).characters.first;
      }
    }
    return trimmed.characters.first;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = RadioVisualTokens.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: SizedBox(
        height: 176,
        child: RadioCategoryArtwork(
          category: RadioCategory.reciters,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
            child: Row(
              children: [
                Container(
                  width: 84,
                  height: 104,
                  decoration: BoxDecoration(
                    color: const Color(0x2E000000),
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(42),
                      topRight: Radius.circular(42),
                      bottomLeft: Radius.circular(14),
                      bottomRight: Radius.circular(14),
                    ),
                    border: Border.all(
                      color: tokens.brassHighlight.withValues(alpha: .75),
                      width: 1.3,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    _monogram,
                    style: TextStyle(
                      fontFamily: AppFonts.primary,
                      color: tokens.brassHighlight,
                      fontSize: 44,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'قارئ',
                        style: TextStyle(
                          fontFamily: AppFonts.ui,
                          color: tokens.brassHighlight,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: .4,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: AppFonts.primary,
                          color: Color(0xFFF6F1E0),
                          fontSize: 25,
                          height: 1.3,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '$count رواية وتلاوة موثقة',
                        style: TextStyle(
                          fontFamily: AppFonts.ui,
                          color: const Color(0xFFF6F1E0).withValues(alpha: .85),
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: onPlay,
                        style: FilledButton.styleFrom(
                          backgroundColor: tokens.ivoryKey,
                          foregroundColor: tokens.keyText,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(color: tokens.brass),
                          ),
                        ),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('تشغيل الأولى'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
