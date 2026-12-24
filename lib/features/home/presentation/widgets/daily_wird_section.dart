part of '../home_screen.dart';

class DailyWirdFeatureScreen extends StatefulWidget {
  const DailyWirdFeatureScreen({required this.onOpenAdhkar, super.key});

  final Future<void> Function(String categoryId) onOpenAdhkar;

  @override
  State<DailyWirdFeatureScreen> createState() => _DailyWirdFeatureScreenState();
}

class _DailyWirdFeatureScreenState extends State<DailyWirdFeatureScreen> {
  final _store = DailyWirdRepository.instance;
  final _progressRepository = AdhkarProgressRepository.instance;
  Map<String, AdhkarProgressSummary> _adhkarProgress = const {};
  late final ValueListenable<int> _morningProgressChanges;
  late final ValueListenable<int> _eveningProgressChanges;
  late final ValueListenable<int> _morningDefinitionChanges;
  late final ValueListenable<int> _eveningDefinitionChanges;

  List<DailyTask> get _tasks => _store.tasks;
  Set<String> get _completedIds => _store.initialized
      ? _store.todayRecord.items
            .where((item) => item.completed)
            .map((item) => item.id)
            .toSet()
      : <String>{};

  @override
  void initState() {
    super.initState();
    _store.addListener(_onChanged);
    _morningProgressChanges = _progressRepository.changesFor('morning')
      ..addListener(_loadProgress);
    _eveningProgressChanges = _progressRepository.changesFor('evening')
      ..addListener(_loadProgress);
    _morningDefinitionChanges =
        AdhkarCollectionOverridesRepository.instance.changesFor('morning')
          ..addListener(_loadProgress);
    _eveningDefinitionChanges =
        AdhkarCollectionOverridesRepository.instance.changesFor('evening')
          ..addListener(_loadProgress);
    _initialize();
  }

  @override
  void dispose() {
    _store.removeListener(_onChanged);
    _morningProgressChanges.removeListener(_loadProgress);
    _eveningProgressChanges.removeListener(_loadProgress);
    _morningDefinitionChanges.removeListener(_loadProgress);
    _eveningDefinitionChanges.removeListener(_loadProgress);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _initialize() async {
    await _store.initialize();
    await _loadProgress();
  }

  Future<void> _loadProgress() async {
    final categoryIds = <String>{
      'morning',
      'evening',
      for (final task in _tasks)
        if (task.collectionId != null) task.collectionId!,
    };
    final entries = await Future.wait(
      categoryIds.map((id) async {
        final category = await AdhkarLocalRepository.loadResolvedCategory(id);
        if (category == null) return null;
        return MapEntry(id, await _progressRepository.loadSummary(category));
      }),
    );
    if (!mounted) return;
    setState(() {
      _adhkarProgress = {
        for (final entry
            in entries.whereType<MapEntry<String, AdhkarProgressSummary>>())
          entry.key: entry.value,
      };
    });
  }

  Future<void> _openTasbeehTask(DailyTask task) async {
    final todayItem = _store.todayRecord.items
        .where((item) => item.id == task.id)
        .firstOrNull;
    final taskContext = TasbeehTaskContext(
      taskId: task.id,
      phraseId: task.tasbeehPhraseId ?? 'subhan_allah',
      phraseText: task.tasbeehPhraseText ?? task.title,
      targetCount: task.tasbeehTargetCount ?? task.goal ?? 33,
      initialProgress: todayItem?.progress ?? 0,
    );
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => TasbeehTaskSessionScreen(taskContext: taskContext),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _onTaskTap(DailyTask task) async {
    if (task.taskType == DailyTask.adhkarCollectionTaskType &&
        task.collectionId != null) {
      await widget.onOpenAdhkar(task.collectionId!);
      await _loadProgress();
      return;
    }
    if (task.taskType == DailyTask.tasbeehTargetTaskType) {
      await _openTasbeehTask(task);
      return;
    }
    await _toggleTask(task);
  }

  Future<void> _toggleTask(DailyTask task) async {
    if (_completedIds.contains(task.id)) {
      await _store.setCompleted(task.id, false);
      return;
    }
    if (task.isBase || task.taskType == DailyTask.tasbeehTargetTaskType) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            task.taskType == DailyTask.tasbeehTargetTaskType
                ? 'هل أتممت هذه المهمة خارج maab؟'
                : 'هل أتممت هذا الورد خارج التطبيق؟',
          ),
          content: const Text(
            'إذا كنت قد أتممته خارج التطبيق، يمكنك تسجيله منجزًا لليوم.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('لا، سأكمله هنا'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('نعم، تم'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    await _store.setCompleted(task.id, true, source: 'manual');
  }

  Future<void> _showAddTaskSheet() async {
    final choice = await showModalBottomSheet<_DailyTaskAddChoice>(
      context: context,
      useSafeArea: true,
      builder: (_) => const _AddTaskChoiceSheet(),
    );
    if (choice == null || !mounted) return;
    if (choice == _DailyTaskAddChoice.readyMade) {
      await _showReadyTaskPicker();
      return;
    }
    final task = await showModalBottomSheet<DailyTask>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _AddTaskSheet(),
    );
    if (task != null) await _store.addTask(task);
  }

  Future<void> _showReadyTaskPicker() async {
    final categories = await AdhkarLocalRepository.loadCategories();
    if (!mounted) return;
    final task = await showModalBottomSheet<DailyTask>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ReadyTaskPickerSheet(categories: categories),
    );
    if (task == null || !mounted) return;
    if (task.taskType == DailyTask.adhkarCollectionTaskType &&
        task.collectionId != null &&
        _store.hasLinkedCollection(task.collectionId!)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('هذا الورد مضاف بالفعل إلى وردك اليومي')),
      );
      return;
    }
    if (task.taskType == DailyTask.tasbeehTargetTaskType &&
        task.tasbeehPhraseId != null &&
        task.tasbeehTargetCount != null &&
        _store.hasLinkedTasbeehTask(
          task.tasbeehPhraseId!,
          task.tasbeehTargetCount!,
        )) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('هذا العمل مضاف بالفعل إلى وردك اليومي')),
      );
      return;
    }
    await _store.addTask(task);
  }

  AdhkarProgressSummary? _taskProgress(DailyTask task) =>
      task.collectionId == null ? null : _adhkarProgress[task.collectionId];

  int? _taskTasbeehProgress(DailyTask task) {
    if (task.taskType != DailyTask.tasbeehTargetTaskType) return null;
    return _store.todayRecord.items
            .where((entry) => entry.id == task.id)
            .firstOrNull
            ?.progress ??
        0;
  }

  @override
  Widget build(BuildContext context) {
    final completedCount = _completedIds.length.clamp(0, _tasks.length);
    final progress = _tasks.isEmpty ? 0.0 : completedCount / _tasks.length;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('وردك اليوم')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _DailyWirdCard(
              tasks: _tasks,
              completedIds: _completedIds,
              progress: progress,
              readyForStreak: _store.initialized && _store.readyForStreak,
              progressFor: _taskProgress,
              tasbeehProgressFor: _taskTasbeehProgress,
              onTapTask: _onTaskTap,
              onToggleCheckbox: _toggleTask,
              onAdd: _showAddTaskSheet,
            ),
          ],
        ),
      ),
    );
  }
}

class _DailyWirdCard extends StatelessWidget {
  const _DailyWirdCard({
    required this.tasks,
    required this.completedIds,
    required this.progress,
    required this.readyForStreak,
    required this.progressFor,
    required this.tasbeehProgressFor,
    required this.onTapTask,
    required this.onToggleCheckbox,
    required this.onAdd,
  });

  final List<DailyTask> tasks;
  final Set<String> completedIds;
  final double progress;
  final bool readyForStreak;
  final AdhkarProgressSummary? Function(DailyTask task) progressFor;
  final int? Function(DailyTask task) tasbeehProgressFor;
  final Future<void> Function(DailyTask task) onTapTask;
  final Future<void> Function(DailyTask task) onToggleCheckbox;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appColors = context.appColors;
    final rafiqiCardSurface = appColors.isRafiqi
        ? theme.brightness == Brightness.light
              ? AppPalette.rafiqiLightCardSurface
              : AppPalette.rafiqiDarkCardSurface
        : null;
    final colors = appColors;
    final text = theme.textTheme;
    final isEmpty = tasks.isEmpty;

    return AppGlassSurface(
      borderRadius: BorderRadius.circular(26),
      padding: const EdgeInsets.all(18),
      backgroundColor: rafiqiCardSurface,
      child: Theme(
        data: theme.copyWith(extensions: [colors]),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: title (+ optional count pill) on the right, add on the left.
            Row(
              children: [
                Text(
                  'وردك اليوم',
                  style: TextStyle(
                    fontFamily: AppFonts.primary,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                if (!isEmpty) ...[
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceSoft.withValues(alpha: .85),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: colors.outline.withValues(alpha: .5),
                      ),
                    ),
                    child: Text(
                      '${ArabicNumerals.integer(tasks.length)} مهام',
                      style: text.labelSmall?.copyWith(
                        color: colors.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                Semantics(
                  button: true,
                  label: 'إضافة عمل يومي',
                  child: Material(
                    color: colors.primary,
                    borderRadius: BorderRadius.circular(999),
                    child: InkWell(
                      onTap: onAdd,
                      customBorder: const CircleBorder(),
                      child: const SizedBox(
                        width: 38,
                        height: 38,
                        child: Icon(
                          Icons.add_rounded,
                          size: 22,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (isEmpty)
              _DailyWirdEmpty(onAdd: onAdd)
            else ...[
              LayoutBuilder(
                builder: (context, constraints) {
                  final compact =
                      constraints.maxWidth < 330 ||
                      MediaQuery.textScalerOf(context).scale(1) > 1.2;
                  final progressRing = _DailyWirdProgressRing(
                    progress: progress,
                  );
                  final taskList = Column(
                    children: [
                      for (final task in tasks)
                        _DailyTaskRow(
                          task: task,
                          complete: completedIds.contains(task.id),
                          adhkarProgress: progressFor(task),
                          tasbeehProgress: tasbeehProgressFor(task),
                          onTap: () => onTapTask(task),
                          onToggle: () => onToggleCheckbox(task),
                        ),
                    ],
                  );
                  if (compact) {
                    return Column(
                      children: [
                        Center(child: progressRing),
                        const SizedBox(height: 16),
                        taskList,
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      progressRing,
                      const SizedBox(width: 18),
                      Expanded(child: taskList),
                    ],
                  );
                },
              ),
              if (readyForStreak)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(
                    children: [
                      Icon(
                        Icons.emoji_events_outlined,
                        size: 16,
                        color: colors.success,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'أتممت ورد اليوم، بارك الله في مداومتك',
                          style: text.labelMedium?.copyWith(
                            color: colors.success,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Prominent circular completion indicator for وردك اليوم (72dp).
class _DailyWirdProgressRing extends StatelessWidget {
  const _DailyWirdProgressRing({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final percent = (progress * 100).round();
    return Semantics(
      label: 'اكتمال الورد اليومي',
      value: '${ArabicNumerals.integer(percent)}٪',
      excludeSemantics: true,
      child: SizedBox(
        width: 72,
        height: 72,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CircularProgressIndicator(
              value: progress,
              strokeWidth: 6,
              strokeCap: StrokeCap.round,
              backgroundColor: colors.progressTrack.withValues(alpha: .8),
              color: colors.progress,
            ),
            Center(
              child: Text(
                '${ArabicNumerals.integer(percent)}٪',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Calm empty state inside the same outer card.
class _DailyWirdEmpty extends StatelessWidget {
  const _DailyWirdEmpty({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ابدأ بخطوة صغيرة',
            style: text.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'أضف أول أذكار أو عمل يومي وابدأ مداومتك',
            style: text.bodySmall?.copyWith(color: colors.textSecondary),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            child: FilledButton.tonal(
              onPressed: onAdd,
              style: FilledButton.styleFrom(
                backgroundColor: colors.primaryContainer,
                foregroundColor: colors.onPrimaryContainer ?? colors.primary,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                visualDensity: VisualDensity.compact,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.add_rounded, size: 18),
                  const SizedBox(width: 6),
                  Text('أضف وردك الأول'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.color});
  final String title;
  final Color? color;
  @override
  Widget build(BuildContext context) => Text(
    title,
    textAlign: TextAlign.right,
    textDirection: TextDirection.rtl,
    style: TextStyle(
      fontFamily: AppFonts.thmanyahSans,
      fontSize: 26,
      height: 1.2,
      fontWeight: FontWeight.w700,
      color: color,
    ),
  );
}

class _DailyTaskRow extends StatelessWidget {
  const _DailyTaskRow({
    required this.task,
    required this.complete,
    required this.adhkarProgress,
    required this.tasbeehProgress,
    required this.onTap,
    required this.onToggle,
  });

  final DailyTask task;
  final bool complete;
  final AdhkarProgressSummary? adhkarProgress;
  final int? tasbeehProgress;
  final VoidCallback onTap;
  final VoidCallback onToggle;

  static const _collectionIcons = {
    'morning': RafiqiIcons.morningAdhkar,
    'evening': RafiqiIcons.eveningAdhkar,
    'sleep': RafiqiIcons.sleepAdhkar,
    'after_prayer': RafiqiIcons.afterPrayerAdhkar,
  };

  String _iconForTask() {
    if (task.taskType == DailyTask.adhkarCollectionTaskType) {
      return _collectionIcons[task.collectionId] ?? RafiqiIcons.adhkar;
    }
    if (task.taskType == DailyTask.tasbeehTargetTaskType) {
      return RafiqiIcons.tasbeeh;
    }
    return '';
  }

  String _detailText() {
    if (task.taskType == DailyTask.tasbeehTargetTaskType) {
      final target = task.tasbeehTargetCount ?? task.goal ?? 33;
      final current = (tasbeehProgress ?? 0).clamp(0, target).toInt();
      return '${ArabicNumerals.integer(current)} / ${ArabicNumerals.integer(target)}';
    }
    if (complete) return 'تم الإنجاز';
    if (task.taskType == DailyTask.adhkarCollectionTaskType) {
      if (adhkarProgress?.hasProgress ?? false) {
        return '${ArabicNumerals.integer(adhkarProgress!.completedSteps)} من ${ArabicNumerals.integer(adhkarProgress!.totalSteps)}';
      }
      return task.type;
    }
    if (task.goal != null) {
      return '${task.type} · الهدف ${ArabicNumerals.integer(task.goal!)}';
    }
    return task.type;
  }

  /// 0..1 for partially completed tasbeeh tasks; null otherwise.
  double? _partialProgress() {
    if (complete) return null;
    if (task.taskType == DailyTask.tasbeehTargetTaskType) {
      final target = task.tasbeehTargetCount ?? task.goal ?? 33;
      if (target <= 0) return null;
      final current = (tasbeehProgress ?? 0).clamp(0, target).toInt();
      return current / target;
    }
    final progress = adhkarProgress;
    if (progress != null && progress.totalSteps > 0) {
      return progress.completedSteps / progress.totalSteps;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    final taskIcon = _iconForTask();
    final detail = _detailText();
    final partialProgress = _partialProgress();
    final isActionable =
        task.taskType == DailyTask.adhkarCollectionTaskType ||
        task.taskType == DailyTask.tasbeehTargetTaskType;

    // More opaque than the outer glass card so rows read as their own
    // rectangles in Light Mode too. No BackdropFilter here — fill only.
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: colors.surfaceElevated.withValues(
          alpha: Theme.of(context).brightness == Brightness.dark ? .92 : .96,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: complete
                ? colors.success.withValues(alpha: .35)
                : colors.outline.withValues(alpha: .7),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Row(
              children: [
                Semantics(
                  button: true,
                  label: complete ? 'إلغاء الإنجاز' : 'تسجيل منجز',
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: InkResponse(
                      onTap: onToggle,
                      radius: 24,
                      child: Icon(
                        complete
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                        size: 24,
                        color: complete ? colors.success : colors.outlineStrong,
                      ),
                    ),
                  ),
                ),
                if (taskIcon.isNotEmpty) ...[
                  Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: colors.counterSurface,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: RafiqiSvgIcon(
                      taskIcon,
                      size: 19,
                      color: colors.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.labelLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: complete
                              ? colors.textSecondary
                              : colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              detail,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.labelSmall?.copyWith(
                                color: complete
                                    ? colors.success
                                    : colors.textSecondary,
                              ),
                            ),
                          ),
                          if (partialProgress != null) ...[
                            const SizedBox(width: 8),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(2),
                                child: LinearProgressIndicator(
                                  value: partialProgress,
                                  minHeight: 3,
                                  backgroundColor: colors.outline.withValues(
                                    alpha: .5,
                                  ),
                                  color: colors.primary,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                if (isActionable && !complete) ...[
                  const SizedBox(width: 4),
                  Icon(
                    Icons.arrow_back_ios_new_rounded,
                    size: 13,
                    color: colors.outlineStrong,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
