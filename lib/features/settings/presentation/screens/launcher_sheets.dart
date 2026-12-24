part of 'more_screen.dart';

class _FolderPopup extends StatelessWidget {
  const _FolderPopup({
    required this.title,
    required this.apps,
    required this.children,
    required this.onEdit,
    required this.onAdd,
    required this.onDelete,
  });

  final String title;
  final List<HomeFeatureItem> apps;
  final List<Widget> children;
  final VoidCallback onEdit;
  final VoidCallback onAdd;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Positioned.fill(
        child: IgnorePointer(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
            child: const SizedBox.expand(),
          ),
        ),
      ),
      Directionality(
        textDirection: TextDirection.rtl,
        child: Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 24,
          ),
          backgroundColor: context.appColors.background,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 326),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _FolderPreview(apps: apps, size: 46),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              '${_arabicNumber(apps.length)} تطبيقات',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ],
                        ),
                      ),
                      PopupMenuButton<String>(
                        tooltip: 'خيارات المجلد',
                        onSelected: (_) => onDelete(),
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'delete',
                            child: Text('حذف المجلد'),
                          ),
                        ],
                      ),
                      const _LauncherClose(),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(children: children),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonal(
                          onPressed: onAdd,
                          child: const Text(
                            'إضافة تطبيقات',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton(
                          onPressed: onEdit,
                          child: const Text(
                            'تعديل المجلد',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

class _LauncherClose extends StatelessWidget {
  const _LauncherClose();

  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
    tooltip: 'إغلاق',
    onPressed: () => Navigator.pop(context),
    icon: const Icon(Icons.close, size: 18),
  );
}

class _LauncherSheet extends StatelessWidget {
  const _LauncherSheet({
    required this.title,
    required this.children,
    this.footer,
  });

  final String title;
  final List<Widget> children;
  final Widget? footer;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          10,
          20,
          12 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                        const _LauncherClose(),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ...children,
                  ],
                ),
              ),
            ),
            if (footer != null) ...[const SizedBox(height: 8), footer!],
          ],
        ),
      ),
    ),
  );
}

void _move<T>(List<T> items, int index, int delta) {
  final item = items.removeAt(index);
  items.insert(index + delta, item);
}

class _MoveButtons extends StatelessWidget {
  const _MoveButtons({
    required this.label,
    required this.index,
    required this.length,
    required this.onMove,
  });
  final String label;
  final int index;
  final int length;
  final ValueChanged<int> onMove;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(
        tooltip: 'نقل $label لأعلى',
        onPressed: index > 0 ? () => onMove(-1) : null,
        icon: const Icon(Icons.keyboard_arrow_up),
      ),
      IconButton(
        tooltip: 'نقل $label لأسفل',
        onPressed: index < length - 1 ? () => onMove(1) : null,
        icon: const Icon(Icons.keyboard_arrow_down),
      ),
    ],
  );
}

class _FolderEditor extends StatefulWidget {
  const _FolderEditor({
    required this.folder,
    required this.apps,
    required this.addingApps,
  });
  final LauncherFolder? folder;
  final Map<String, HomeFeatureItem> apps;
  final bool addingApps;

  @override
  State<_FolderEditor> createState() => _FolderEditorState();
}

class _FolderEditorState extends State<_FolderEditor> {
  late final _name = TextEditingController(text: widget.folder?.name);
  late final _apps = [...?widget.folder?.apps];
  bool _showOrder = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = _name.text.trim();
    final creating = widget.folder == null;
    final selectedApps = [for (final id in _apps) ?widget.apps[id]];
    return _LauncherSheet(
      title: creating
          ? 'مجلد جديد'
          : widget.addingApps
          ? 'إضافة تطبيقات'
          : 'تعديل المجلد',
      footer: Row(
        children: [
          FilledButton.tonal(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton(
              onPressed: name.isEmpty
                  ? null
                  : () =>
                        Navigator.pop(context, (name: name, apps: [..._apps])),
              child: Text(creating ? 'إنشاء المجلد' : 'حفظ التعديلات'),
            ),
          ),
        ],
      ),
      children: [
        _LauncherPanel(
          raised: true,
          child: Row(
            children: [
              _FolderPreview(apps: selectedApps, size: 48),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _name,
                  maxLength: 40,
                  decoration: const InputDecoration(
                    labelText: 'اسم المجلد',
                    counterText: '',
                    border: InputBorder.none,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ),
        ),
        _LauncherHeading(
          'المختارة',
          small: true,
          count: _apps.length,
          unit: 'تطبيقات',
        ),
        _LauncherPanel(
          raised: true,
          child: Row(
            children: [
              if (selectedApps.isNotEmpty) ...[
                _FolderPreview(apps: selectedApps, size: 38),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  _apps.isEmpty
                      ? 'لم تختر تطبيقات بعد'
                      : selectedApps.isEmpty
                      ? 'التطبيقات المختارة غير متاحة حاليًا'
                      : selectedApps.map((app) => app.label).join('، '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ),
              if (_apps.isNotEmpty)
                FilledButton.tonal(
                  onPressed: () => setState(() => _showOrder = !_showOrder),
                  child: Text(_showOrder ? 'تم' : 'ترتيبها'),
                ),
            ],
          ),
        ),
        if (_showOrder)
          for (final (index, id) in _apps.indexed)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: IconButton(
                tooltip:
                    'إزالة ${widget.apps[id]?.label ?? 'التطبيق'} من المجلد',
                onPressed: () => setState(() => _apps.removeAt(index)),
                icon: const Icon(Icons.remove_circle_outline),
              ),
              title: Text(widget.apps[id]?.label ?? 'تطبيق غير متاح'),
              trailing: _MoveButtons(
                label: widget.apps[id]?.label ?? 'التطبيق',
                index: index,
                length: _apps.length,
                onMove: (delta) => setState(() => _move(_apps, index, delta)),
              ),
            ),
        const SizedBox(height: 15),
        const _LauncherHeading('اختر التطبيقات', small: true),
        _LauncherGrid(
          children: [
            for (final entry in widget.apps.entries)
              _LauncherTile(
                label: entry.value.label,
                icon: _AppIcon(
                  app: entry.value,
                  selected: _apps.contains(entry.key),
                ),
                selected: _apps.contains(entry.key),
                onTap: () => setState(() {
                  if (!_apps.remove(entry.key)) {
                    _apps.add(entry.key);
                  }
                }),
              ),
          ],
        ),
      ],
    );
  }
}

class _FolderOrderSheet extends StatefulWidget {
  const _FolderOrderSheet({required this.folders});
  final List<LauncherFolder> folders;

  @override
  State<_FolderOrderSheet> createState() => _FolderOrderSheetState();
}

class _FolderOrderSheetState extends State<_FolderOrderSheet> {
  late final _folders = [...widget.folders];

  @override
  Widget build(BuildContext context) => _LauncherSheet(
    title: 'تخصيص',
    footer: FilledButton(
      onPressed: () => Navigator.pop(context, _folders),
      child: Text(_folders.isEmpty ? 'أنشئ أول مجلد' : 'حفظ الترتيب'),
    ),
    children: [
      const _LauncherHeading('ترتيب مجلداتك', small: true),
      if (_folders.isEmpty) const Text('لم تُنشئ أي مجلد بعد.'),
      for (final (index, folder) in _folders.indexed)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.folder_outlined),
          title: Text(folder.name),
          trailing: _MoveButtons(
            label: folder.name,
            index: index,
            length: _folders.length,
            onMove: (delta) => setState(() => _move(_folders, index, delta)),
          ),
        ),
    ],
  );
}
