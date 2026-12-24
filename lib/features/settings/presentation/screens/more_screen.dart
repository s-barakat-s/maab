import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/home/data/repositories/quick_access_preferences_repository.dart';
import 'package:tasbeh/features/home/domain/home_feature.dart';
import 'package:tasbeh/features/home/presentation/models/home_feature_item.dart';
import 'package:tasbeh/features/settings/data/launcher_preferences.dart';
import 'package:tasbeh/shared/widgets/rafiqi_svg_icon.dart';

part 'launcher_sheets.dart';

class MoreScreen extends StatefulWidget {
  const MoreScreen({
    required this.features,
    this.quickAccess,
    this.active = true,
    super.key,
  });

  final List<HomeFeatureItem> features;
  final QuickAccessPreferencesRepository? quickAccess;
  final bool active;

  @override
  State<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends State<MoreScreen> {
  final _search = TextEditingController();
  LauncherPreferences? _preferences;
  bool _expanded = false;
  LauncherFolder? _returnFolder;

  List<HomeFeatureItem> get _apps =>
      widget.features.where((item) => item.category != null).toList();
  Map<String, HomeFeatureItem> get _byId => {
    for (final app in _apps) app.feature.persistenceId: app,
  };

  @override
  void initState() {
    super.initState();
    LauncherPreferences.load().then((value) {
      if (mounted) setState(() => _preferences = value);
    });
  }

  @override
  void didUpdateWidget(MoreScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final folder = _returnFolder;
    if (widget.active && !oldWidget.active && folder != null) {
      _returnFolder = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.active) _openFolder(folder);
      });
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _save({
    List<LauncherFolder>? folders,
    bool? alphabetical,
    bool? hintDismissed,
  }) async {
    final current = _preferences!;
    final next = LauncherPreferences(
      folders: folders ?? current.folders,
      alphabetical: alphabetical ?? current.alphabetical,
      hintDismissed: hintDismissed ?? current.hintDismissed,
    );
    setState(() => _preferences = next);
    await next.save();
  }

  void _launch(HomeFeatureItem app) {
    FocusScope.of(context).unfocus();
    app.onTap();
  }

  Future<void> _actions(HomeFeatureItem app) async {
    final shortcuts = widget.quickAccess;
    if (shortcuts == null || !app.quickAccessEligible) return;
    await shortcuts.initialize();
    if (!mounted) return;
    final pinned = shortcuts.features.contains(app.feature);
    final confirm = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      builder: (context) => _LauncherSheet(
        title: app.label,
        children: [
          ListTile(
            leading: Icon(
              pinned ? Icons.remove_circle_outline : Icons.push_pin_outlined,
            ),
            title: Text(
              pinned ? 'إزالة من الوصول السريع' : 'إضافة إلى الوصول السريع',
            ),
            onTap: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (confirm == true && mounted) await shortcuts.toggle(app.feature);
  }

  Future<void> _editFolder([
    LauncherFolder? folder,
    bool addingApps = false,
  ]) async {
    final result = await showModalBottomSheet<LauncherFolder>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: context.appColors.background,
      builder: (_) =>
          _FolderEditor(folder: folder, apps: _byId, addingApps: addingApps),
    );
    if (result == null || !mounted) return;
    final folders = [..._preferences!.folders];
    final index = folder == null ? -1 : folders.indexOf(folder);
    if (index < 0) {
      folders.add(result);
      if (folders.length > 8) _expanded = true;
    } else {
      folders[index] = result;
    }
    await _save(folders: folders);
  }

  Future<void> _deleteFolder(LauncherFolder folder) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text('حذف «${folder.name}»؟'),
          content: const Text(
            'سيُحذف المجلد فقط. ستبقى تطبيقاته في «كل التطبيقات».',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('حذف'),
            ),
          ],
        ),
      ),
    );
    if (mounted && confirmed == true) {
      await _save(folders: [..._preferences!.folders]..remove(folder));
    }
  }

  Future<void> _openFolder(LauncherFolder folder) async {
    final apps = _byId;
    final folderApps = [for (final id in folder.apps) ?apps[id]];
    final result = await showDialog<Object>(
      context: context,
      barrierColor: context.appColors.textPrimary.withValues(alpha: .36),
      builder: (context) => _FolderPopup(
        title: folder.name,
        apps: folderApps,
        onEdit: () => Navigator.pop(context, 'edit'),
        onAdd: () => Navigator.pop(context, 'add'),
        onDelete: () => Navigator.pop(context, 'delete'),
        children: [
          _LauncherGrid(
            children: [
              for (final app in folderApps)
                _appTile(
                  app,
                  onTap: () {
                    if (app.tabIndex != null) {
                      Navigator.pop(context, app);
                    } else {
                      _launch(app);
                    }
                  },
                ),
            ],
          ),
          if (folderApps.isEmpty)
            const ListTile(title: Text('لا توجد تطبيقات متاحة في هذا المجلد')),
        ],
      ),
    );
    if (!mounted) return;
    if (result is HomeFeatureItem) {
      _returnFolder = folder;
      _launch(result);
    } else if (result == 'edit' || result == 'add') {
      await _editFolder(folder, result == 'add');
    } else if (result == 'delete') {
      await _deleteFolder(folder);
    }
  }

  Future<void> _customize() async {
    final folders = await showModalBottomSheet<List<LauncherFolder>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _FolderOrderSheet(folders: _preferences!.folders),
    );
    if (!mounted || folders == null) return;
    if (folders.isEmpty && _preferences!.folders.isEmpty) {
      await _editFolder();
    } else {
      await _save(folders: folders);
    }
  }

  Widget _appTile(HomeFeatureItem app, {VoidCallback? onTap}) => _LauncherTile(
    label: app.label,
    onTap: onTap ?? () => _launch(app),
    onLongPress: widget.quickAccess != null && app.quickAccessEligible
        ? () => _actions(app)
        : null,
    icon: _AppIcon(app: app),
  );

  @override
  Widget build(BuildContext context) {
    final prefs = _preferences;
    final apps = _apps;
    final byId = _byId;
    final settings = widget.features
        .where((item) => item.feature == HomeFeature.appearance)
        .firstOrNull;
    final query = normalizeLauncherSearch(_search.text);
    final results = [
      ...apps,
      ?settings,
    ].where((app) => app.matches(query)).toList();
    final sorted = [...apps]
      ..sort((a, b) {
        String sortKey(HomeFeatureItem app) {
          final label = normalizeLauncherSearch(app.label);
          return label.startsWith('ال') ? label.substring(2) : label;
        }

        return sortKey(a).compareTo(sortKey(b));
      });
    final groups = <String, List<HomeFeatureItem>>{
      'القرآن والعلم': [],
      'الصلاة والعبادات': [],
      'يومك ومتابعتك': [],
      'الاستماع والمساعدة': [],
    };
    for (final app in apps) {
      groups[app.category]!.add(app);
    }
    return SafeArea(
      bottom: false,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'تطبيقات مَآب',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const Text('مجموعتك الشخصية'),
                    ],
                  ),
                ),
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    backgroundColor: context.appColors.surfaceElevated,
                    foregroundColor: context.appColors.primary,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  onPressed: prefs == null ? null : _customize,
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: const Text('تخصيص'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'ابحث عن تطبيق',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'مسح البحث',
                        onPressed: () => setState(_search.clear),
                        icon: const Icon(Icons.close),
                      ),
                isDense: true,
                filled: true,
                fillColor: context.appColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(32),
                  borderSide: BorderSide(color: context.appColors.outline),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(32),
                  borderSide: BorderSide(color: context.appColors.outline),
                ),
              ),
            ),
            if (query.isNotEmpty) ...[
              const _LauncherHeading('نتائج البحث'),
              if (results.isEmpty)
                const ListTile(
                  title: Text('لا توجد نتائج'),
                  subtitle: Text('جرّب اسم التطبيق أو مرادفًا له.'),
                ),
              for (final app in results)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: _AppIcon(app: app, size: 42),
                  title: Text(app.label),
                  subtitle: Text(app.category ?? 'الإعدادات'),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => _launch(app),
                  onLongPress: () => _actions(app),
                ),
            ] else ...[
              if (prefs != null) ...[
                if (!prefs.hintDismissed && widget.quickAccess != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: _LauncherPanel(
                      child: Row(
                        children: [
                          _IconSurface(
                            size: 34,
                            strong: true,
                            child: Icon(
                              Icons.touch_app_outlined,
                              size: 18,
                              color: context.appColors.onPrimary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'اضغط مطولًا على تطبيق لإضافته إلى الوصول السريع أو إزالته.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                          const SizedBox(width: 6),
                          FilledButton(
                            onPressed: () => _save(hintDismissed: true),
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                            ),
                            child: const Text('فهمت'),
                          ),
                        ],
                      ),
                    ),
                  ),
                _LauncherHeading(
                  'مجلداتك',
                  count: prefs.folders.length,
                  unit: 'مجلد',
                ),
                if (prefs.folders.isEmpty)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.create_new_folder_outlined),
                      title: const Text('أنشئ أول مجلد'),
                      subtitle: const Text(
                        'جمّع تطبيقاتك بالطريقة التي تناسبك',
                      ),
                      onTap: _editFolder,
                    ),
                  )
                else ...[
                  _LauncherGrid(
                    children: [
                      for (final folder
                          in _expanded ? prefs.folders : prefs.folders.take(8))
                        _LauncherTile(
                          label: folder.name,
                          onTap: () => _openFolder(folder),
                          onLongPress: () => _editFolder(folder),
                          icon: _FolderPreview(
                            apps: [for (final id in folder.apps) ?byId[id]],
                          ),
                        ),
                      _LauncherTile(
                        label: 'مجلد جديد',
                        onTap: _editFolder,
                        icon: const _NewFolderIcon(),
                      ),
                    ],
                  ),
                  if (prefs.folders.length > 8)
                    TextButton(
                      onPressed: () => setState(() => _expanded = !_expanded),
                      child: Text(
                        _expanded ? 'طيّ المجلدات' : 'عرض كل المجلدات',
                      ),
                    ),
                ],
              ],
              _LauncherHeading(
                'كل التطبيقات',
                count: apps.length,
                unit: 'تطبيق',
              ),
              _LauncherSort(
                alphabetical: prefs?.alphabetical ?? false,
                onChanged: prefs == null
                    ? null
                    : (value) => _save(alphabetical: value),
              ),
              if (prefs?.alphabetical ?? false)
                _LauncherGrid(children: sorted.map(_appTile).toList())
              else
                for (final group in groups.entries)
                  if (group.value.isNotEmpty) ...[
                    _LauncherHeading(
                      group.key,
                      small: true,
                      count: group.value.length,
                      unit: 'تطبيق',
                    ),
                    _LauncherGrid(children: group.value.map(_appTile).toList()),
                  ],
              if (settings != null) ...[
                const _LauncherHeading('الإعدادات'),
                Card(
                  child: ListTile(
                    leading: _AppIcon(app: settings, size: 40),
                    title: Text(settings.label),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () => _launch(settings),
                    onLongPress: () => _actions(settings),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _LauncherHeading extends StatelessWidget {
  const _LauncherHeading(
    this.label, {
    this.small = false,
    this.count,
    this.unit,
  });
  final String label;
  final bool small;
  final int? count;
  final String? unit;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(top: small ? 14 : 20, bottom: 8),
      child: Row(
        children: [
          Flexible(
            child: Text(
              label,
              style: (small ? text.titleSmall : text.titleMedium)?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (count != null) ...[
            if (!small) const Spacer(),
            const SizedBox(width: 8),
            Text(
              '${_arabicNumber(count!)} $unit',
              style: text.labelSmall?.copyWith(
                color: context.appColors.textSecondary,
              ),
            ),
            if (small)
              const Expanded(
                child: Padding(
                  padding: EdgeInsetsDirectional.only(start: 8),
                  child: Divider(),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

String _arabicNumber(int number) => number.toString().replaceAllMapped(
  RegExp(r'[0-9]'),
  (match) => '٠١٢٣٤٥٦٧٨٩'[int.parse(match[0]!)],
);

class _LauncherPanel extends StatelessWidget {
  const _LauncherPanel({required this.child, this.raised = false});
  final Widget child;
  final bool raised;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: raised ? colors.surfaceElevated : colors.surfaceSoft,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: colors.outline.withValues(alpha: .65)),
        boxShadow: raised
            ? [
                BoxShadow(
                  color: colors.textPrimary.withValues(alpha: .08),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: child,
    );
  }
}

class _LauncherSort extends StatelessWidget {
  const _LauncherSort({required this.alphabetical, required this.onChanged});
  final bool alphabetical;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceSoft,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Row(
          children: [
            for (final (value, label) in const [
              (false, 'حسب الأقسام'),
              (true, 'أبجدي'),
            ])
              Expanded(
                child: Semantics(
                  selected: value == alphabetical,
                  child: TextButton(
                    onPressed: onChanged == null
                        ? null
                        : () => onChanged!(value),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      backgroundColor: value == alphabetical
                          ? colors.surfaceElevated
                          : null,
                      foregroundColor: value == alphabetical
                          ? colors.primary
                          : colors.textSecondary,
                    ),
                    child: Text(label, textAlign: TextAlign.center),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NewFolderIcon extends StatelessWidget {
  const _NewFolderIcon();

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _DashedFolderBorder(context.appColors.outlineStrong),
    child: SizedBox.square(
      dimension: 56,
      child: Icon(Icons.add, color: context.appColors.primary),
    ),
  );
}

class _DashedFolderBorder extends CustomPainter {
  const _DashedFolderBorder(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(.5),
          const Radius.circular(16),
        ),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke;
    for (final metric in path.computeMetrics()) {
      for (var offset = 0.0; offset < metric.length; offset += 6) {
        canvas.drawPath(metric.extractPath(offset, offset + 3), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedFolderBorder oldDelegate) =>
      oldDelegate.color != color;
}

class _LauncherGrid extends StatelessWidget {
  const _LauncherGrid({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final minWidth = MediaQuery.textScalerOf(
        context,
      ).scale(62).clamp(62, 124);
      final columns = (constraints.maxWidth / minWidth).floor().clamp(1, 4);
      return Wrap(
        runSpacing: 10,
        children: [
          for (final child in children)
            SizedBox(width: constraints.maxWidth / columns, child: child),
        ],
      );
    },
  );
}

class _LauncherTile extends StatelessWidget {
  const _LauncherTile({
    required this.label,
    required this.onTap,
    required this.icon,
    this.onLongPress,
    this.selected,
  });
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Widget icon;
  final bool? selected;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
          child: Column(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  icon,
                  if (selected == true)
                    PositionedDirectional(
                      end: -5,
                      top: -5,
                      child: CircleAvatar(
                        radius: 9,
                        backgroundColor: context.appColors.primary,
                        child: Icon(
                          Icons.check,
                          size: 12,
                          color: context.appColors.onPrimary,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _IconSurface extends StatelessWidget {
  const _IconSurface({
    required this.child,
    this.size = 56,
    this.folder = false,
    this.strong = false,
    this.tint,
    this.selected = false,
  });
  final Widget child;
  final double size;
  final bool folder;
  final bool strong;
  final Color? tint;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final base = strong
        ? colors.primary
        : folder
        ? colors.surfaceSoft
        : Color.alphaBlend(
            (tint ?? colors.primary).withValues(alpha: .16),
            colors.surfaceElevated,
          );
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            base,
            Color.alphaBlend(
              colors.surfaceElevated.withValues(alpha: .12),
              base,
            ),
          ],
        ),
        borderRadius: BorderRadius.circular(size * .29),
        border: Border.all(
          color: selected
              ? colors.primary
              : colors.outline.withValues(alpha: .45),
          width: selected ? 2 : 1,
        ),
        boxShadow: size >= 40
            ? [
                BoxShadow(
                  color: colors.textPrimary.withValues(alpha: .10),
                  blurRadius: 9,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: child,
    );
  }
}

class _AppIcon extends StatelessWidget {
  const _AppIcon({required this.app, this.size = 56, this.selected = false});
  final HomeFeatureItem app;
  final double size;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final strong = switch (app.feature) {
      HomeFeature.quran || HomeFeature.dailyWird => true,
      _ => false,
    };
    final tint = switch (app.feature) {
      HomeFeature.adhkar || HomeFeature.dailyDhikr => colors.accent,
      HomeFeature.radio ||
      HomeFeature.tasbeeh ||
      HomeFeature.calendar => colors.secondary,
      _ => colors.primary,
    };
    final color = strong ? colors.onPrimary : colors.primary;
    return _IconSurface(
      size: size,
      strong: strong,
      tint: tint,
      selected: selected,
      child: app.icon == null
          ? Icon(app.fallbackIcon, size: size * .46, color: color)
          : RafiqiSvgIcon(app.icon!, size: size * .46, color: color),
    );
  }
}

class _FolderPreview extends StatelessWidget {
  const _FolderPreview({required this.apps, this.size = 56});
  final List<HomeFeatureItem> apps;
  final double size;

  @override
  Widget build(BuildContext context) => _IconSurface(
    folder: true,
    size: size,
    child: apps.isEmpty
        ? Icon(
            Icons.grid_view_rounded,
            color: context.appColors.primary,
            size: size * .57,
          )
        : SizedBox(
            width: size * .78,
            child: Wrap(
              spacing: 2,
              runSpacing: 2,
              children: [
                for (final app in apps.take(4))
                  _AppIcon(app: app, size: size * .35),
              ],
            ),
          ),
  );
}
