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
      final palette = HorizonPalette.of(context);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: palette.sheet,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(30),
          ),
          title: Text(
            task.taskType == DailyTask.tasbeehTargetTaskType
                ? 'هل أتممت هذه المهمة خارج maab؟'
                : 'هل أتممت هذا الورد خارج التطبيق؟',
            style: palette.serif(22),
          ),
          content: Text(
            'إذا كنت قد أتممته خارج التطبيق، يمكنك تسجيله منجزًا لليوم.',
            style: palette
                .sans(15, color: palette.soft)
                .copyWith(height: 1.6),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(
                'لا، سأكمله هنا',
                style: palette.sans(15, color: palette.soft),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(
                'نعم، تم',
                style: palette.sans(15, bold: true, color: palette.accent),
              ),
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

  static const _planets = {
    'morning': 'morning',
    'evening': 'evening',
    'sleep': 'sleep',
    'after_prayer': 'prayer',
  };

  static String _dhikrs(int count) => switch (count) {
    1 => 'ذكر واحد',
    2 => 'ذكران',
    _ => '$count ${count % 100 >= 3 && count % 100 <= 10 ? 'أذكار' : 'ذكرًا'}',
  };

  DailyWirdDeed _deed(DailyTask task) {
    final done = _completedIds.contains(task.id);
    final tasbeeh = task.taskType == DailyTask.tasbeehTargetTaskType;
    final adhkar = task.taskType == DailyTask.adhkarCollectionTaskType;
    final target = task.tasbeehTargetCount ?? task.goal ?? 33;
    final counted = (_taskTasbeehProgress(task) ?? 0).clamp(0, target);
    final read = _taskProgress(task);
    final begun = tasbeeh ? counted > 0 : read?.hasProgress ?? false;
    return DailyWirdDeed(
      id: task.id,
      title: task.title,
      done: done,
      begun: begun,
      opens: tasbeeh || adhkar,
      planet: tasbeeh ? 'prayer' : _planets[task.collectionId] ?? 'custom',
      detail: tasbeeh
          ? '$counted من $target'
          : done
          ? 'تم الإنجاز'
          : adhkar && begun
          ? '${read!.completedSteps} من ${read.totalSteps}'
          : adhkar && (read?.totalSteps ?? 0) > 0
          ? _dhikrs(read!.totalSteps)
          : task.goal != null
          ? '${task.type}، الهدف ${task.goal}'
          : task.type,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: DailyWirdView(
      ready: _store.initialized,
      deeds: [for (final task in _tasks) _deed(task)],
      onOpen: (id) => _with(id, _onTaskTap),
      onToggle: (id) => _with(id, _toggleTask),
      onAdd: _showAddTaskSheet,
    ),
  );

  void _with(String id, Future<void> Function(DailyTask task) act) {
    final task = _tasks.where((task) => task.id == id).firstOrNull;
    if (task != null) unawaited(act(task));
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
