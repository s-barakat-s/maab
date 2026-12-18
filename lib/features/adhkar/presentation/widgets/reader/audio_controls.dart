part of '../../screens/wird_reader_screen.dart';

/// Top listening bar inside a wird (e.g. morning adhkar).
/// Tap opens the reciter sheet; while this wird plays it becomes a
/// green MAAB player strip with pause/resume, stop and progress.
class _CollectionAudioBar extends StatelessWidget {
  const _CollectionAudioBar({
    required this.audio,
    required this.initializing,
    required this.manifests,
    required this.collectionId,
    required this.onOpen,
  });

  final DhikrAudioController? audio;
  final bool initializing;
  final DhikrAudioManifestRepository manifests;
  final String collectionId;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final reciterId = audio?.selectedReciterId ?? manifests.reciters.first.id;
    final reciter = manifests.reciters.firstWhere(
      (value) => value.id == reciterId,
      orElse: () => manifests.reciters.first,
    );
    final active =
        audio?.selectedCollectionId == collectionId && audio!.isActive;
    final playing = active && audio!.status == DhikrPlaybackStatus.playing;
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    // On the green strip text/icons flip to onPrimary; idle keeps theme text.
    final titleColor = active ? colors.onPrimary : colors.textPrimary;
    final subtitleColor = active
        ? colors.onPrimary.withValues(alpha: .82)
        : colors.textSecondary;
    final queueIndex = active ? audio!.mediaQueueIndex : null;
    final queueLength = active ? audio!.mediaQueue.length : 0;

    return Semantics(
      container: true,
      label: active ? 'جارٍ تشغيل الورد صوتيًا' : 'تشغيل صوتي للأذكار',
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        decoration: BoxDecoration(
          gradient: active
              ? LinearGradient(
                  colors: [colors.primary, colors.secondary],
                  begin: AlignmentDirectional.topStart,
                  end: AlignmentDirectional.bottomEnd,
                )
              : null,
          color: active ? null : colors.surfaceSoft,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: active
                ? colors.secondary.withValues(alpha: .6)
                : colors.outlineStrong.withValues(alpha: .8),
          ),
          boxShadow: [
            BoxShadow(
              color: (active ? colors.primary : colors.textPrimary).withValues(
                alpha: active ? .28 : .06,
              ),
              blurRadius: active ? 18 : 10,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(22),
          child: InkWell(
            onTap: initializing ? null : onOpen,
            borderRadius: BorderRadius.circular(22),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 8, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: active
                                ? colors.onPrimary.withValues(alpha: .18)
                                : colors.selected,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            active
                                ? Icons.graphic_eq_rounded
                                : Icons.headphones_rounded,
                            size: 24,
                            color: active ? colors.onPrimary : colors.secondary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                active
                                    ? (playing
                                          ? 'جارٍ تشغيل الورد'
                                          : 'الورد متوقف مؤقتًا')
                                    : 'الاستماع إلى الورد',
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(
                                      color: titleColor,
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),
                              Text(
                                queueIndex != null && queueLength > 0
                                    ? 'القارئ: ${reciter.nameAr} · ذكر ${queueIndex + 1} من $queueLength'
                                    : 'القارئ: ${reciter.nameAr}',
                                maxLines: largeText ? 3 : 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: subtitleColor),
                              ),
                            ],
                          ),
                        ),
                        if (initializing)
                          const SizedBox.square(
                            dimension: 48,
                            child: Center(
                              child: SizedBox.square(
                                dimension: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                ),
                              ),
                            ),
                          )
                        else if (active) ...[
                          IconButton.filled(
                            tooltip: playing ? 'إيقاف مؤقت' : 'متابعة',
                            onPressed: playing ? audio!.pause : audio!.resume,
                            style: IconButton.styleFrom(
                              backgroundColor: colors.onPrimary,
                              foregroundColor: colors.primary,
                              minimumSize: const Size(48, 48),
                            ),
                            icon: Icon(
                              playing
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                            ),
                          ),
                          IconButton(
                            tooltip: 'إيقاف',
                            onPressed: audio!.stop,
                            style: IconButton.styleFrom(
                              foregroundColor: colors.onPrimary,
                              minimumSize: const Size(48, 48),
                            ),
                            icon: const Icon(Icons.stop_rounded),
                          ),
                        ] else
                          Container(
                            constraints: const BoxConstraints(minHeight: 48),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: colors.selected,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (!largeText)
                                  Text(
                                    'اختيار القارئ',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: colors.secondary,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                Icon(
                                  Icons.expand_more_rounded,
                                  size: 20,
                                  color: colors.secondary,
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    if (active) ...[
                      const SizedBox(height: 10),
                      ValueListenableBuilder<Duration>(
                        valueListenable: audio!.mediaPositionListenable,
                        builder: (context, position, _) {
                          final duration = audio!.mediaDuration;
                          final fraction = duration > Duration.zero
                              ? (position.inMilliseconds /
                                        duration.inMilliseconds)
                                    .clamp(0.0, 1.0)
                              : null;
                          return ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: fraction,
                              minHeight: 5,
                              backgroundColor: colors.onPrimary.withValues(
                                alpha: .25,
                              ),
                              valueColor: AlwaysStoppedAnimation(
                                colors.onPrimary,
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DhikrAudioAction extends StatelessWidget {
  const _DhikrAudioAction({
    required this.active,
    required this.phase,
    required this.status,
    required this.onPressed,
  });

  final bool active;
  final DhikrPlaybackPhase? phase;
  final DhikrPlaybackStatus? status;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final repeating = active && phase == DhikrPlaybackPhase.repeatSilence;
    final label = repeating
        ? 'حان وقت الترديد'
        : active
        ? 'يُشغّل الآن'
        : 'استماع';
    return Semantics(
      button: true,
      selected: active,
      label: label,
      child: TextButton.icon(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: active ? colors.secondary : colors.textSecondary,
          backgroundColor: active ? colors.selected : Colors.transparent,
        ),
        icon: Icon(
          repeating
              ? Icons.mic_none_rounded
              : active && status == DhikrPlaybackStatus.playing
              ? Icons.graphic_eq_rounded
              : Icons.play_circle_outline_rounded,
          size: 21,
        ),
        label: Text(label),
      ),
    );
  }
}

class _ReciterSelectorSheet extends StatefulWidget {
  const _ReciterSelectorSheet({
    required this.runtime,
    required this.collectionId,
    required this.onPlay,
    this.dhikrId,
  });

  final DhikrAudioRuntime runtime;
  final String collectionId;
  final String? dhikrId;
  final ValueChanged<DhikrPlaybackMode> onPlay;

  @override
  State<_ReciterSelectorSheet> createState() => _ReciterSelectorSheetState();
}

class _ReciterSelectorSheetState extends State<_ReciterSelectorSheet> {
  @override
  void initState() {
    super.initState();
    for (final reciter in widget.runtime.manifests.reciters) {
      widget.runtime.downloads.refresh(reciter.id, widget.collectionId);
    }
    widget.runtime.downloads.addListener(_refresh);
    widget.runtime.playback.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.runtime.downloads.removeListener(_refresh);
    widget.runtime.playback.removeListener(_refresh);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final playback = widget.runtime.playback;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('القارئ', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            ...widget.runtime.manifests.reciters.map((reciter) {
              final collection = widget.runtime.manifests.collectionFor(
                reciter.id,
                widget.collectionId,
              );
              final mappedForContent = widget.dhikrId == null
                  ? collection?.hasMappedAudio ?? false
                  : collection?.sourceFor(widget.dhikrId!) != null;
              final snapshot = widget.runtime.downloads.snapshot(
                reciter.id,
                widget.collectionId,
              );
              final selected = playback.selectedReciterId == reciter.id;
              return RadioGroup<String>(
                groupValue: playback.selectedReciterId,
                onChanged: (value) {
                  if (mappedForContent && value != null) {
                    unawaited(playback.selectReciter(value));
                  }
                },
                child: ListTile(
                  minTileHeight: 56,
                  contentPadding: EdgeInsets.zero,
                  enabled: mappedForContent,
                  leading: Radio<String>(
                    value: reciter.id,
                    enabled: mappedForContent,
                  ),
                  title: Text(reciter.nameAr),
                  subtitle: Text(
                    mappedForContent
                        ? reciter.coverage == ReciterCoverage.partial
                              ? 'تغطية جزئية'
                              : 'تغطية كاملة'
                        : 'غير متاح لهذا المحتوى حاليًا',
                  ),
                  trailing: _DownloadTrailing(
                    snapshot: snapshot,
                    selected: selected,
                    onDownload: () => widget.runtime.downloads.download(
                      reciter.id,
                      widget.collectionId,
                    ),
                    onRetry: () => widget.runtime.downloads.retry(
                      reciter.id,
                      widget.collectionId,
                    ),
                    onCancel: () => widget.runtime.downloads.cancel(
                      reciter.id,
                      widget.collectionId,
                    ),
                    onDelete: () => widget.runtime.downloads.delete(
                      reciter.id,
                      widget.collectionId,
                    ),
                  ),
                ),
              );
            }),
            const SizedBox(height: 10),
            SegmentedButton<DhikrPlaybackMode>(
              segments: const [
                ButtonSegment(
                  value: DhikrPlaybackMode.listen,
                  icon: Icon(Icons.headphones_rounded),
                  label: Text('استماع'),
                ),
                ButtonSegment(
                  value: DhikrPlaybackMode.repeatAfterMe,
                  icon: Icon(Icons.record_voice_over_outlined),
                  label: Text('ردّد خلفي'),
                ),
              ],
              selected: {playback.mode},
              onSelectionChanged: (value) => playback.selectMode(value.single),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => widget.onPlay(playback.mode),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(
                widget.dhikrId == null ? 'تشغيل الورد' : 'تشغيل الذكر',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DownloadTrailing extends StatelessWidget {
  const _DownloadTrailing({
    required this.snapshot,
    required this.selected,
    required this.onDownload,
    required this.onRetry,
    required this.onCancel,
    required this.onDelete,
  });

  final AudioDownloadSnapshot snapshot;
  final bool selected;
  final VoidCallback onDownload;
  final VoidCallback onRetry;
  final VoidCallback onCancel;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    if (!snapshot.isAvailable) {
      return const Icon(Icons.block_rounded, semanticLabel: 'غير متاح');
    }
    if (snapshot.isBundledDevelopment) {
      return const Icon(
        Icons.offline_pin_rounded,
        semanticLabel: 'متاح محليًا للتطوير',
      );
    }
    return switch (snapshot.status) {
      AudioDownloadStatus.notDownloaded => IconButton(
        tooltip: 'تنزيل',
        onPressed: onDownload,
        icon: const Icon(Icons.download_rounded),
      ),
      AudioDownloadStatus.queued ||
      AudioDownloadStatus.downloading => IconButton(
        tooltip: 'إلغاء التنزيل',
        onPressed: onCancel,
        icon: SizedBox.square(
          dimension: 24,
          child: CircularProgressIndicator(value: snapshot.progress),
        ),
      ),
      AudioDownloadStatus.downloaded => IconButton(
        tooltip: 'حذف الصوت المحلي',
        onPressed: onDelete,
        icon: const Icon(Icons.download_done_rounded),
      ),
      AudioDownloadStatus.failed => IconButton(
        tooltip: 'إعادة المحاولة',
        onPressed: onRetry,
        icon: const Icon(Icons.refresh_rounded),
      ),
    };
  }
}
