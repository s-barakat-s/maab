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
    final result = await showDialog<_CreateKhatmahResult>(
      context: context,
      builder: (context) => const _CreateKhatmahDialog(),
    );
    if (result != null) {
      await widget.store.createKhatmah(
        name: result.name,
        dailyGoalPages: result.dailyGoalPages,
        targetDate: result.targetDate,
      );
      _reload();
    }
  }

  /// Ends and permanently deletes the active khatmah after an explicit
  /// confirmation. Completed-khatmah history is never touched, so the
  /// screen returns to its empty (create) state afterwards.
  Future<void> _abandon(String khatmahId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => const _DeleteKhatmahDialog(),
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
        return ListView(
          key: const PageStorageKey<String>('quran-khatmah-scroll'),
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          children: [
            const _KhatmatHeader(),
            const SizedBox(height: 20),
            if (active == null)
              _EmptyKhatmah(onCreate: _create)
            else
              _ActiveKhatmahCard(
                active: active,
                position: position,
                onOpenPage: _openPage,
                onTogglePage: (page, completed) async {
                  final handler = widget.pageCompletionHandler;
                  if (handler != null) {
                    await handler(active.id, page, completed);
                  } else {
                    await widget.store.setKhatmahPageCompleted(
                      active.id,
                      page,
                      completed,
                    );
                  }
                  _reload();
                },
                onDelete: () => _abandon(active.id),
              ),
            if (history.isNotEmpty) ...[
              const SizedBox(height: 28),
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

/// Clear screen title + short description, in the app-home identity.
final class _KhatmatHeader extends StatelessWidget {
  const _KhatmatHeader();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                Icons.auto_stories_rounded,
                color: theme.colorScheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'ختماتي',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'تابع تقدّمك في ختم المصحف صفحةً صفحة، وسجّل ما قرأته فعلًا.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            height: 1.5,
          ),
        ),
      ],
    );
  }
}

/// Soft glass-style card surface shared by every khatmah state.
final class _GlassCard extends StatelessWidget {
  const _GlassCard({required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(24);
    final content = Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow.withValues(alpha: 0.82),
        borderRadius: radius,
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.55),
        ),
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, borderRadius: radius, child: content),
    );
  }
}

final class _EmptyKhatmah extends StatelessWidget {
  const _EmptyKhatmah({required this.onCreate});
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _GlassCard(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 36, 24, 32),
        child: Column(
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: theme.colorScheme.primaryContainer.withValues(
                  alpha: 0.65,
                ),
              ),
              child: Icon(
                Icons.menu_book_rounded,
                size: 42,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'لا توجد ختمة نشطة بعد',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'ابدأ ختمة وسجّل الصفحات التي قرأتها فعلًا، '
              'وسنحفظ لك موضعك وتقدّمك يومًا بيوم.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add_rounded),
              label: const Text('ختمة جديدة'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final class _ActiveKhatmahCard extends StatelessWidget {
  const _ActiveKhatmahCard({
    required this.active,
    required this.position,
    required this.onOpenPage,
    required this.onTogglePage,
    required this.onDelete,
  });
  final QuranKhatmah active;
  final QuranReadingPosition? position;
  final Future<void> Function(int page) onOpenPage;
  final Future<void> Function(int page, bool completed) onTogglePage;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // The hero card always shows the khatmah's own progress point — never
    // the reader's Last Read page. A differing Last Read is offered only
    // as a clearly separate secondary row without a confirm action.
    final khatmahPage = active.nextPage ?? 1;
    final completed = active.completedPages.contains(khatmahPage);
    final lastReadPage = position?.pageNumber;
    final showsLastReadRow =
        lastReadPage != null && lastReadPage != khatmahPage;
    // Every progress figure derives from this single value, so the count,
    // percentage, bar, and remaining pages can never disagree.
    final completedCount = active.completedPages.length;
    final progressFraction = completedCount / 604;
    final remaining = 604 - completedCount;
    final percent = (progressFraction * 100).toStringAsFixed(1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _GlassCard(
          onTap: () => onOpenPage(khatmahPage),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            active.name,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'بدأت في: ${_formatDate(active.startedAt)}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _StateChip(
                      label: completedCount == 0 ? 'جديدة' : 'قيد التقدم',
                      icon: Icons.spa_rounded,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'الصفحة التالية في ختمتك',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'الصفحة ${ArabicNumerals.integer(khatmahPage)}',
                            style: theme.textTheme.headlineMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'الجزء ${ArabicNumerals.integer(_juzOfPage(khatmahPage))} من ٣٠',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '$percent٪',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: scheme.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Semantics(
                  label:
                      'تقدم الختمة ${ArabicNumerals.integer(completedCount)} من ٦٠٤ صفحة',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: LinearProgressIndicator(
                          value: progressFraction,
                          minHeight: 12,
                          backgroundColor: scheme.surfaceContainerHighest,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'أنجزت ${ArabicNumerals.integer(completedCount)} من ٦٠٤ صفحة',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _InfoChip(
                      icon: Icons.flag_outlined,
                      label:
                          'المتبقي ${ArabicNumerals.integer(remaining)} صفحة',
                    ),
                    if (active.dailyGoalPages case final goal?)
                      _InfoChip(
                        icon: Icons.today_outlined,
                        label:
                            'الهدف اليومي: ${ArabicNumerals.integer(goal)} صفحة',
                      ),
                    if (active.targetDate case final target?)
                      _InfoChip(
                        icon: Icons.event_outlined,
                        label: 'المستهدف: ${_formatDate(target)}',
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () => onTogglePage(khatmahPage, !completed),
                  icon: Icon(
                    completed ? Icons.undo_rounded : Icons.check_rounded,
                  ),
                  label: Text(
                    completed ? 'تراجع عن إتمام الصفحة' : 'تمت قراءة الصفحة',
                  ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (showsLastReadRow) ...[
          const SizedBox(height: 12),
          _GlassCard(
            onTap: () => onOpenPage(lastReadPage),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 4,
              ),
              leading: Icon(Icons.history_rounded, color: scheme.primary),
              title: Text(
                'آخر موضع قراءة: صفحة ${ArabicNumerals.integer(lastReadPage)}',
              ),
              subtitle: const Text('لا يُحتسب ضمن الختمة'),
              trailing: const Icon(Icons.chevron_left_rounded),
            ),
          ),
        ],
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('إنهاء وحذف الختمة'),
            style: TextButton.styleFrom(foregroundColor: scheme.error),
          ),
        ),
      ],
    );
  }
}

final class _StateChip extends StatelessWidget {
  const _StateChip({required this.label, required this.icon});
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: scheme.onPrimaryContainer),
          const SizedBox(width: 5),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: scheme.onPrimaryContainer,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

final class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: scheme.onSurfaceVariant),
          const SizedBox(width: 5),
          Text(label, style: Theme.of(context).textTheme.labelMedium),
        ],
      ),
    );
  }
}

final class _KhatmahHistory extends StatelessWidget {
  const _KhatmahHistory({required this.history});
  final List<QuranKhatmah> history;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.emoji_events_outlined, color: scheme.primary),
            const SizedBox(width: 8),
            Text(
              'الختمات المكتملة',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 8),
            _InfoChip(
              icon: Icons.check_circle_outline_rounded,
              label: ArabicNumerals.integer(history.length),
            ),
          ],
        ),
        const SizedBox(height: 12),
        for (final khatmah in history) ...[
          _GlassCard(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: scheme.primaryContainer.withValues(
                            alpha: 0.75,
                          ),
                        ),
                        child: Icon(
                          Icons.task_alt_rounded,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              khatmah.name,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '٦٠٤ من ٦٠٤ صفحة${khatmah.completedAt == null ? '' : ' · اكتملت ${_formatDate(khatmah.completedAt!)}'}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const _StateChip(
                        label: 'مكتملة',
                        icon: Icons.verified_rounded,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: LinearProgressIndicator(
                      value: 1,
                      minHeight: 8,
                      backgroundColor: scheme.surfaceContainerHighest,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

final class _CreateKhatmahResult {
  const _CreateKhatmahResult({
    required this.name,
    required this.dailyGoalPages,
    required this.targetDate,
  });
  final String name;
  final int? dailyGoalPages;
  final DateTime? targetDate;
}

/// The dialog owns its text controllers and disposes them with its State,
/// so they can never outlive (or be disposed before) the dialog route.
final class _CreateKhatmahDialog extends StatefulWidget {
  const _CreateKhatmahDialog();

  @override
  State<_CreateKhatmahDialog> createState() => _CreateKhatmahDialogState();
}

class _CreateKhatmahDialogState extends State<_CreateKhatmahDialog> {
  final _name = TextEditingController();
  final _goal = TextEditingController();
  DateTime? _targetDate;

  @override
  void dispose() {
    _name.dispose();
    _goal.dispose();
    super.dispose();
  }

  InputDecoration _field(String label, IconData icon) => InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon),
    filled: true,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide.none,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      icon: Icon(Icons.auto_stories_rounded, color: theme.colorScheme.primary),
      title: const Text('بدء ختمة جديدة'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'كل الحقول اختيارية؛ يمكنك البدء الآن وتعديل خطتك لاحقًا.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            textInputAction: TextInputAction.next,
            decoration: _field('اسم الختمة (اختياري)', Icons.edit_note_rounded),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _goal,
            keyboardType: TextInputType.number,
            decoration: _field(
              'الهدف اليومي بالصفحات (اختياري)',
              Icons.today_outlined,
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              final selected = await showDatePicker(
                context: context,
                firstDate: DateTime.now(),
                lastDate: DateTime.now().add(const Duration(days: 3650)),
                initialDate: _targetDate ?? DateTime.now(),
              );
              if (selected != null && mounted) {
                setState(() => _targetDate = selected);
              }
            },
            icon: const Icon(Icons.event_outlined),
            label: Text(
              _targetDate == null
                  ? 'تاريخ مستهدف (اختياري)'
                  : _formatDate(_targetDate!),
            ),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.pop(
            context,
            _CreateKhatmahResult(
              name: _name.text,
              dailyGoalPages: int.tryParse(_goal.text),
              targetDate: _targetDate,
            ),
          ),
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('بدء'),
        ),
      ],
    );
  }
}

final class _DeleteKhatmahDialog extends StatelessWidget {
  const _DeleteKhatmahDialog();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      icon: Icon(Icons.delete_outline_rounded, color: theme.colorScheme.error),
      title: const Text('إنهاء وحذف الختمة'),
      content: const Text(
        'سيُحذف هذا الختم وكل صفحاته المسجلة نهائيًا، ولن يمكن التراجع. '
        'الختمات المكتملة لن تتأثر.',
        style: TextStyle(height: 1.6),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('إلغاء'),
        ),
        FilledButton.tonal(
          onPressed: () => Navigator.pop(context, true),
          style: FilledButton.styleFrom(
            foregroundColor: theme.colorScheme.onErrorContainer,
            backgroundColor: theme.colorScheme.errorContainer,
          ),
          child: const Text('حذف'),
        ),
      ],
    );
  }
}

/// Standard Madani mushaf juz start pages (display only).
const _juzStartPages = <int>[
  1,
  22,
  42,
  62,
  82,
  102,
  121,
  142,
  162,
  182,
  201,
  222,
  242,
  262,
  282,
  302,
  322,
  342,
  362,
  382,
  402,
  422,
  442,
  462,
  482,
  502,
  522,
  542,
  562,
  582,
];

int _juzOfPage(int page) {
  var juz = 1;
  for (var i = 0; i < _juzStartPages.length; i++) {
    if (page >= _juzStartPages[i]) juz = i + 1;
  }
  return juz;
}

String _formatDate(DateTime date) =>
    '${ArabicNumerals.integer(date.day)}/'
    '${ArabicNumerals.integer(date.month)}/'
    '${ArabicNumerals.integer(date.year)}';
