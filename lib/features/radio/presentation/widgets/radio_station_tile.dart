import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/domain/radio_playback_state.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/radio_presentation_utils.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';

class RadioStationTile extends StatelessWidget {
  const RadioStationTile({
    required this.scope,
    required this.station,
    required this.tuningScope,
    required this.scopeLabel,
    this.onFavoriteFailure,
    this.onAddToCollection,
    super.key,
  });

  final RadioFeatureScope scope;
  final RadioStation station;
  final List<RadioStation> tuningScope;
  final String scopeLabel;
  final VoidCallback? onFavoriteFailure;
  final VoidCallback? onAddToCollection;

  Future<void> _toggleFavorite() async {
    try {
      await scope.repository.toggleFavorite(station.stationId);
    } on Object {
      onFavoriteFailure?.call();
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([scope.runtime, scope.repository]),
    builder: (context, _) {
      final colors = context.appColors;
      final tokens = RadioVisualTokens.of(context);
      final selected = scope.selectedStation?.stationId == station.stationId;
      final state = scope.playbackState;
      final active = selected && state.hasActivePlaybackIntent;
      final playing = selected && state.status == RadioPlaybackStatus.playing;
      final favorite = scope.repository.favoriteStationIds.contains(
        station.stationId,
      );
      final metadata = radioStationMetadata(station);
      return Semantics(
        button: true,
        selected: selected,
        label: [radioStationDisplayName(station), ?metadata].join('، '),
        hint: active ? 'اضغط لإيقاف التشغيل مؤقتًا' : 'اضغط لتشغيل الإذاعة',
        onTap: () {
          if (active) {
            unawaited(scope.togglePrimary());
          } else {
            unawaited(
              scope.playStation(
                station,
                scope: tuningScope,
                scopeLabel: scopeLabel,
              ),
            );
          }
        },
        child: Material(
          color: selected
              ? colors.primaryContainer.withValues(alpha: .82)
              : colors.surfaceElevated.withValues(alpha: .94),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: selected
                  ? tokens.brass
                  : tokens.brass.withValues(alpha: .30),
              width: selected ? 1.4 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              if (active) {
                unawaited(scope.togglePrimary());
              } else {
                unawaited(
                  scope.playStation(
                    station,
                    scope: tuningScope,
                    scopeLabel: scopeLabel,
                  ),
                );
              }
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 76),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(13, 10, 6, 10),
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 54,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: selected
                              ? [tokens.cabinetTop, tokens.cabinetBottom]
                              : [
                                  colors.surfaceSoft,
                                  colors.surfaceSoft.withValues(alpha: .72),
                                ],
                        ),
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(23),
                          topRight: Radius.circular(23),
                          bottomLeft: Radius.circular(9),
                          bottomRight: Radius.circular(9),
                        ),
                        border: Border.all(
                          color: tokens.brass.withValues(
                            alpha: selected ? .8 : .45,
                          ),
                        ),
                      ),
                      child: Icon(
                        playing
                            ? Icons.graphic_eq_rounded
                            : active
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        color: selected
                            ? tokens.brassHighlight
                            : tokens.outsideCabinet,
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            radioStationDisplayName(station),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppFonts.thmanyahSans,
                              color: colors.textPrimary,
                              fontSize: 15.5,
                              height: 1.3,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (metadata != null) ...[
                            const SizedBox(height: 3),
                            Text(
                              metadata,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: colors.textSecondary),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (onAddToCollection != null)
                      IconButton(
                        tooltip: 'إضافة إلى مجموعة',
                        onPressed: onAddToCollection,
                        icon: Icon(
                          Icons.playlist_add_rounded,
                          color: colors.textSecondary,
                        ),
                      ),
                    IconButton(
                      tooltip: favorite
                          ? 'إزالة من المفضلة'
                          : 'إضافة إلى المفضلة',
                      onPressed: () => unawaited(_toggleFavorite()),
                      icon: Icon(
                        favorite
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        color: favorite
                            ? const Color(0xFF9C624D)
                            : colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
