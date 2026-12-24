part of '../home_screen.dart';

class _QuickAccessSection extends StatelessWidget {
  const _QuickAccessSection({
    required this.items,
    required this.selectedFeatures,
    required this.onSave,
  });

  final List<HomeFeatureItem> items;
  final List<HomeFeature> selectedFeatures;
  final Future<void> Function(List<HomeFeature> features) onSave;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final byFeature = {for (final item in items) item.feature: item};
    final selectedItems = [
      for (final feature in selectedFeatures) ?byFeature[feature],
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 4, bottom: 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'الوصول السريع',
                  style: TextStyle(
                    fontFamily: AppFonts.primary,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () => _customize(context),
                icon: const Icon(Icons.tune_rounded, size: 18),
                label: const Text('تخصيص'),
              ),
            ],
          ),
        ),
        if (selectedItems.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'اضغط «تخصيص» لإضافة اختصاراتك المفضلة',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: colors.textSecondary),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              const columns = 4;
              final gap = constraints.maxWidth < 350 ? 6.0 : 10.0;
              final itemWidth =
                  (constraints.maxWidth - gap * (columns - 1)) / columns;
              return Wrap(
                spacing: gap,
                runSpacing: 10,
                children: [
                  for (final item in selectedItems.take(8))
                    SizedBox(
                      width: itemWidth,
                      child: _QuickAccessTile(item: item),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }

  Future<void> _customize(BuildContext context) async {
    final result = await showModalBottomSheet<List<HomeFeature>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _QuickAccessCustomizationSheet(
        items: items,
        initialFeatures: selectedFeatures,
      ),
    );
    if (result != null) await onSave(result);
  }
}

class _QuickAccessCustomizationSheet extends StatefulWidget {
  const _QuickAccessCustomizationSheet({
    required this.items,
    required this.initialFeatures,
  });

  final List<HomeFeatureItem> items;
  final List<HomeFeature> initialFeatures;

  @override
  State<_QuickAccessCustomizationSheet> createState() =>
      _QuickAccessCustomizationSheetState();
}

class _QuickAccessCustomizationSheetState
    extends State<_QuickAccessCustomizationSheet> {
  late final List<HomeFeature> _selected = [...widget.initialFeatures];

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final byFeature = {for (final item in widget.items) item.feature: item};
    final available = widget.items
        .where(
          (item) =>
              item.quickAccessEligible && !_selected.contains(item.feature),
        )
        .toList();
    return Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 42,
                          height: 4,
                          decoration: BoxDecoration(
                            color: colors.outlineStrong,
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'تخصيص الوصول السريع',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontFamily: AppFonts.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'اسحب لإعادة الترتيب، أو احذف وأضف الاختصارات التي تحتاجها.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'اختصاراتك',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 8),
                      _selected.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Text(
                                'لم تختر أي اختصار بعد',
                                style: TextStyle(color: colors.textSecondary),
                              ),
                            )
                          : ReorderableListView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              buildDefaultDragHandles: false,
                              itemCount: _selected.length,
                              onReorderItem: (oldIndex, newIndex) {
                                setState(() {
                                  final feature = _selected.removeAt(oldIndex);
                                  _selected.insert(newIndex, feature);
                                });
                              },
                              itemBuilder: (context, index) {
                                final feature = _selected[index];
                                final item = byFeature[feature];
                                return ListTile(
                                  key: ValueKey(feature),
                                  contentPadding: EdgeInsets.zero,
                                  leading: item == null
                                      ? null
                                      : _QuickAccessIcon(item: item, size: 42),
                                  title: Text(item?.label ?? 'اختصار غير متاح'),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        tooltip:
                                            'حذف ${item?.label ?? 'الاختصار'}',
                                        onPressed: () => setState(
                                          () => _selected.remove(feature),
                                        ),
                                        icon: const Icon(Icons.close_rounded),
                                      ),
                                      ReorderableDragStartListener(
                                        index: index,
                                        child: const Padding(
                                          padding: EdgeInsets.all(12),
                                          child: Icon(
                                            Icons.drag_handle_rounded,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                      if (available.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          'إضافة اختصار',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final item in available)
                              ActionChip(
                                avatar: const Icon(Icons.add_rounded, size: 18),
                                label: Text(item.label),
                                onPressed: () =>
                                    setState(() => _selected.add(item.feature)),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, _selected),
                  child: const Text('حفظ التخصيص'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickAccessTile extends StatelessWidget {
  const _QuickAccessTile({required this.item});

  final HomeFeatureItem item;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: item.label,
    excludeSemantics: true,
    child: InkWell(
      onTap: item.onTap,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _QuickAccessIcon(item: item),
            const SizedBox(height: 8),
            Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: context.appColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _QuickAccessIcon extends StatelessWidget {
  const _QuickAccessIcon({required this.item, this.size = 56});

  final HomeFeatureItem item;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final brightness = Theme.of(context).brightness;
    final cardSurface = colors.isRafiqi
        ? brightness == Brightness.light
              ? AppPalette.rafiqiLightCardSurface
              : AppPalette.rafiqiDarkCardSurface
        : colors.surfaceElevated.withValues(alpha: .88);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: cardSurface,
        border: Border.all(color: colors.outline.withValues(alpha: .6)),
      ),
      child: item.icon != null
          ? RafiqiSvgIcon(item.icon!, size: size * .43, color: colors.primary)
          : Icon(item.fallbackIcon, size: size * .43, color: colors.primary),
    );
  }
}
