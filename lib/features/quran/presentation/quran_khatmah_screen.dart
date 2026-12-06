import 'package:flutter/material.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/features/quran/data/annotations/quran_annotation_store.dart';
import 'package:tasbeh/features/quran/domain/personal/quran_personal_models.dart';

final class QuranKhatmahScreen extends StatefulWidget {
  const QuranKhatmahScreen({
    required this.store,
    this.dataLoader,
    this.embedded = false,
    this.onOpenPage,
    this.activation = 0,
    @visibleForTesting this.pageCompletionHandler,
    @visibleForTesting this.khatmahDeleter,
    super.key,
  });
  final QuranAnnotationStore store;
  final Future<(QuranKhatmah?, List<QuranKhatmah>, QuranReadingPosition?)>
  Function()?
  dataLoader;
  final bool embedded;
  final Future<void> Function(int page)? onOpenPage;

  /// Bumped by the hosting Hub whenever this screen's tab is activated
  /// again (tab switch or return from a pushed route). A changed value
  /// triggers exactly one silent reload of personal data.
  final int activation;
  final Future<void> Function(String khatmahId, int page, bool completed)?
  pageCompletionHandler;

  /// Test seam for the active-khatmah abandonment action. When null the
  /// screen deletes through [store].
  @visibleForTesting
  final Future<void> Function(String khatmahId)? khatmahDeleter;
  @override
  State<QuranKhatmahScreen> createState() => _QuranKhatmahScreenState();
}

class _QuranKhatmahScreenState extends State<QuranKhatmahScreen> {
  late Future<(QuranKhatmah?, List<QuranKhatmah>, QuranReadingPosition?)>
  _data = _load();

  Future<(QuranKhatmah?, List<QuranKhatmah>, QuranReadingPosition?)>
  _load() async {
    if (widget.dataLoader case final loader?) return loader();
    return (
      await widget.store.loadActiveKhatmah(),
      await widget.store.loadKhatmahHistory(),
      await widget.store.loadReadingPosition(),
    );
  }

  void _reload() {
    if (!mounted) return;
    final nextData = _load();
    setState(() {
      _data = nextData;
    });
  }

  @override
  void didUpdateWidget(covariant QuranKhatmahScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.activation != oldWidget.activation) _reload();
  }

  Future<void> _openPage(int page) async {
    final callback = widget.onOpenPage;
    if (callback != null) {
      await callback(page);
    } else if (mounted) {
      Navigator.pop(context, page);
    }
  }

  Future<void> _create() async {
    final name = TextEditingController();
    final goal = TextEditingController();
    DateTime? targetDate;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('بدء ختمة جديدة'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(
                  labelText: 'اسم الختمة (اختياري)',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: goal,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'الهدف اليومي بالصفحات (اختياري)',
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  final selected = await showDatePicker(
                    context: context,
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 3650)),
                    initialDate: targetDate ?? DateTime.now(),
                  );
                  if (selected != null) {
                    setDialogState(() => targetDate = selected);
                  }
                },
                icon: const Icon(Icons.event_outlined),
                label: Text(
                  targetDate == null
                      ? 'تاريخ مستهدف (اختياري)'
                      : '${ArabicNumerals.integer(targetDate!.day)}/'
                            '${ArabicNumerals.integer(targetDate!.month)}/'
                            '${ArabicNumerals.integer(targetDate!.year)}',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('بدء'),
            ),
          ],
        ),
      ),
    );
    if (accepted == true) {
      await widget.store.createKhatmah(
        name: name.text,
        dailyGoalPages: int.tryParse(goal.text),
        targetDate: targetDate,
      );
      _reload();
    }
    name.dispose();
    goal.dispose();
  }

  /// Ends and permanently deletes the active khatmah after an explicit
  /// confirmation. Completed-khatmah history is never touched, so the
  /// screen returns to its empty (create) state afterwards.
  Future<void> _abandon(String khatmahId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إنهاء وحذف الختمة'),
        content: const Text(
          'سيُحذف هذا الختم وكل صفحاته المسجلة نهائيًا، ولن يمكن التراجع. '
          'الختمات المكتملة لن تتأثر.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final deleter = widget.khatmahDeleter;
    if (deleter != null) {
      await deleter(khatmahId);
    } else {
      await widget.store.deleteActiveKhatmah();
    }
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final body = FutureBuilder(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('تعذر تحميل بيانات الختمة.'),
                const SizedBox(height: 12),
                FilledButton.tonal(
                  onPressed: _reload,
                  child: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final (active, history, position) = snapshot.requireData;
        if (active == null) {
          return ListView(
            key: const PageStorageKey<String>('quran-khatmah-scroll'),
            padding: const EdgeInsets.all(32),
            children: [
              const SizedBox(height: 56),
              const Icon(Icons.auto_stories_outlined, size: 56),
              const SizedBox(height: 16),
              const Text(
                'ابدأ ختمة وسجّل الصفحات التي قرأتها فعلًا.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Center(
                child: FilledButton.icon(
                  onPressed: _create,
                  icon: const Icon(Icons.add),
                  label: const Text('ختمة جديدة'),
                ),
              ),
              if (history.isNotEmpty) ...[
                const SizedBox(height: 32),
                _KhatmahHistory(history: history),
              ],
            ],
          );
        }
        // The hero card always shows the khatmah's own progress point —
        // never the reader's Last Read page. A differing Last Read is offered
        // only as a clearly separate secondary row without a confirm action.
        final khatmahPage = active.nextPage ?? 1;
        final completed = active.completedPages.contains(khatmahPage);
        final lastReadPage = position?.pageNumber;
        final showsLastReadRow =
            lastReadPage != null && lastReadPage != khatmahPage;
        // Every progress figure on screen derives from this single value, so
        // the completed count, the percentage, and the bar can never
        // disagree with each other.
        final completedCount = active.completedPages.length;
        final progressFraction = completedCount / 604;
        return ListView(
          key: const PageStorageKey<String>('quran-khatmah-scroll'),
          padding: const EdgeInsets.all(20),
          children: [
            Text(active.name, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text('بدأت في: ${_formatDate(active.startedAt)}'),
            if (active.targetDate case final target?)
              Text('التاريخ المستهدف: ${_formatDate(target)}'),
            if (active.dailyGoalPages case final goal?)
              Text('الهدف اليومي: ${ArabicNumerals.integer(goal)} صفحة'),
            const SizedBox(height: 20),
            Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                // Tapping the hero card still opens the khatmah page.
                onTap: () => _openPage(khatmahPage),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'الصفحة التالية في ختمتك',
                        style: Theme.of(context).textTheme.labelLarge
                            ?.copyWith(
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'الصفحة ${ArabicNumerals.integer(khatmahPage)}',
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 16),
                      Semantics(
                        label:
                            'تقدم الختمة ${ArabicNumerals.integer(completedCount)} من ٦٠٤ صفحة',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'أنجزت ${ArabicNumerals.integer(completedCount)} من ٦٠٤ صفحة · ${(progressFraction * 100).toStringAsFixed(1)}٪',
                            ),
                            const SizedBox(height: 8),
                            LinearProgressIndicator(
                              value: progressFraction,
                              minHeight: 10,
                              borderRadius: BorderRadius.circular(20),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        onPressed: () async {
                          final handler = widget.pageCompletionHandler;
                          if (handler != null) {
                            await handler(active.id, khatmahPage, !completed);
                          } else {
                            await widget.store.setKhatmahPageCompleted(
                              active.id,
                              khatmahPage,
                              !completed,
                            );
                          }
                          _reload();
                        },
                        icon: Icon(completed ? Icons.undo_rounded : Icons.check_rounded),
                        label: Text(
                          completed ? 'تراجع عن إتمام الصفحة' : 'تمت قراءة الصفحة',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (showsLastReadRow) ...[
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  onTap: () => _openPage(lastReadPage),
                  leading: const Icon(Icons.history_rounded),
                  title: Text(
                    'آخر موضع قراءة: صفحة ${ArabicNumerals.integer(lastReadPage)}',
                  ),
                  subtitle: const Text('لا يُحتسب ضمن الختمة'),
                  trailing: const Icon(Icons.chevron_left_rounded),
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: () => _abandon(active.id),
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('إنهاء وحذف الختمة'),
            ),
            if (history.isNotEmpty) ...[
              const SizedBox(height: 32),
              _KhatmahHistory(history: history),
            ],
          ],
        );
      },
    );
    return Directionality(
      textDirection: TextDirection.rtl,
      child: widget.embedded
          ? body
          : Scaffold(
              backgroundColor: Colors.transparent,
              appBar: AppBar(
                backgroundColor: Colors.transparent,
                title: const Text('الختمة القرآنية'),
              ),
              body: body,
            ),
    );
  }
}

final class _KhatmahHistory extends StatelessWidget {
  const _KhatmahHistory({required this.history});
  final List<QuranKhatmah> history;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('الختمات المكتملة', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      for (final khatmah in history)
        ListTile(
          leading: const Icon(Icons.task_alt_rounded),
          title: Text(khatmah.name),
          subtitle: Text(
            '٦٠٤ من ٦٠٤ صفحة${khatmah.completedAt == null ? '' : ' · ${_formatDate(khatmah.completedAt!)}'}',
          ),
        ),
    ],
  );
}

String _formatDate(DateTime date) =>
    '${ArabicNumerals.integer(date.day)}/'
    '${ArabicNumerals.integer(date.month)}/'
    '${ArabicNumerals.integer(date.year)}';
