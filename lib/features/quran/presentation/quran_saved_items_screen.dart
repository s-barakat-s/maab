import 'package:flutter/material.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/data/annotations/quran_annotation_store.dart';
import 'package:tasbeh/features/quran/domain/annotations/quran_annotation.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/navigation/quran_navigation.dart';
import 'package:tasbeh/features/quran/domain/mushaf/mushaf_models.dart';
import 'package:tasbeh/features/quran/domain/personal/quran_personal_models.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'package:tasbeh/features/quran/presentation/quran_ribbon_theme.dart';
import 'package:tasbeh/shared/widgets/app_glass_surface.dart';

@immutable
final class QuranSavedNavigationRequest {
  const QuranSavedNavigationRequest({
    required this.target,
    this.activeReferenceId,
  });

  final QuranNavigationTarget target;
  final String? activeReferenceId;
}

final class QuranSavedItemsScreen extends StatefulWidget {
  const QuranSavedItemsScreen({
    required this.store,
    required this.repository,
    required this.navigation,
    this.dataLoader,
    this.referenceLoader,
    this.referenceDeleter,
    this.onOpenRequest,
    this.embedded = false,
    this.activation = 0,
    super.key,
  });

  final QuranAnnotationStore store;
  final QuranRepository repository;
  final QuranNavigation navigation;
  final Future<(List<AyahKey>, List<QuranPageBookmark>, List<QuranAnnotation>)>
  Function()?
  dataLoader;
  final Future<List<QuranRibbonReference>> Function()? referenceLoader;
  final Future<bool> Function(String id, int expectedRevision)?
  referenceDeleter;
  final Future<void> Function(QuranSavedNavigationRequest request)?
  onOpenRequest;
  final bool embedded;

  /// Bumped by the hosting Hub whenever this screen's tab is activated
  /// again (tab switch or return from a pushed route). A changed value
  /// triggers exactly one silent reload of personal data.
  final int activation;

  @override
  State<QuranSavedItemsScreen> createState() => _QuranSavedItemsScreenState();
}

class _QuranSavedItemsScreenState extends State<QuranSavedItemsScreen> {
  late Future<_SavedData> _data = _load();
  final Set<String> _pendingReferenceDeletes = <String>{};

  Future<_SavedData> _load() async {
    final referenceLoader = widget.referenceLoader;
    final references = referenceLoader != null
        ? await referenceLoader()
        : widget.dataLoader != null
        ? const <QuranRibbonReference>[]
        : await widget.store.loadRibbonReferences();
    final referenceItems = <_RibbonReferenceItem>[];
    for (final reference in references) {
      final target = reference.ayahKey == null
          ? await widget.navigation.resolvePage(
              MushafPageKey(widget.navigation.edition.id, reference.pageNumber),
            )
          : await widget.navigation.resolveAyah(reference.ayahKey!);
      if (target == null) continue;
      final surah = await widget.repository.getSurah(
        reference.ayahKey?.surahNumber ?? target.ayahKey.surahNumber,
      );
      referenceItems.add(
        _RibbonReferenceItem(
          reference: reference,
          target: target,
          surahName: surah?.nameArabic ?? 'سورة غير معروفة',
        ),
      );
    }
    if (widget.dataLoader case final loader?) {
      final (ayahs, pages, annotations) = await loader();
      return _SavedData(
        ayahs: [
          for (final key in ayahs)
            QuranAyahBookmark(ayahKey: key, createdAt: DateTime.utc(1970)),
        ],
        ranges: const [],
        pages: pages,
        annotations: annotations,
        references: referenceItems,
      );
    }
    return _SavedData(
      ayahs: await widget.store.loadAyahBookmarks(),
      ranges: await widget.store.loadRangeBookmarks(),
      pages: await widget.store.loadPageBookmarks(),
      annotations: await widget.store.load(),
      references: referenceItems,
    );
  }

  void _reload() {
    final nextData = _load();
    if (!mounted) return;
    setState(() {
      _data = nextData;
    });
  }

  @override
  void didUpdateWidget(covariant QuranSavedItemsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.activation != oldWidget.activation) _reload();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openAyah(AyahKey key) async {
    final target = await widget.navigation.resolveAyah(key);
    if (mounted && target != null) {
      await _dispatchOpen(QuranSavedNavigationRequest(target: target));
    }
  }

  Future<void> _openPage(int page) async {
    final target = await widget.navigation.resolvePage(
      MushafPageKey(widget.navigation.edition.id, page),
    );
    if (mounted && target != null) {
      await _dispatchOpen(QuranSavedNavigationRequest(target: target));
    }
  }

  Future<void> _dispatchOpen(QuranSavedNavigationRequest request) async {
    final onOpenRequest = widget.onOpenRequest;
    if (onOpenRequest != null) {
      await onOpenRequest(request);
      if (mounted) _reload();
      return;
    }
    if (mounted) Navigator.pop(context, request);
  }

  Future<void> _openReference(_RibbonReferenceItem item) async {
    final request = QuranSavedNavigationRequest(
      target: item.target,
      activeReferenceId: item.reference.id,
    );
    await _dispatchOpen(request);
  }

  Future<void> _manageReference(
    _RibbonReferenceItem item,
    String action,
  ) async {
    final reference = item.reference;
    if (action == 'delete') {
      await _deleteReference(reference);
      return;
    }
    if (action == 'rename') {
      final name = await _requestName(reference.name);
      if (name == null || name.trim().isEmpty) return;
      await widget.store.updateRibbonReferenceDetails(
        id: reference.id,
        expectedRevision: reference.revision,
        name: name,
        colorId: reference.colorId,
      );
      _reload();
      return;
    }
    if (action.startsWith('color:')) {
      await widget.store.updateRibbonReferenceDetails(
        id: reference.id,
        expectedRevision: reference.revision,
        name: reference.name,
        colorId: action.substring('color:'.length),
      );
      _reload();
    }
  }

  Future<void> _deleteReference(QuranRibbonReference reference) async {
    if (!_pendingReferenceDeletes.add(reference.id)) return;
    if (mounted) setState(() {});

    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('حذف المرجع؟'),
          content: Text('سيُحذف «${reference.name}» فقط دون أي محفوظات أخرى.'),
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
      );
      if (!mounted || confirmed != true) return;

      final deleter = widget.referenceDeleter;
      final deleted = deleter == null
          ? await widget.store.deleteRibbonReference(
              reference.id,
              expectedRevision: reference.revision,
            )
          : await deleter(reference.id, reference.revision);
      if (!mounted) return;
      if (!deleted) {
        _showMessage('تعذر حذف المرجع لأنه تغيّر أو حُذف بالفعل.');
        return;
      }

      _reload();
      _showMessage('تم حذف المرجع.');
    } catch (_) {
      _showMessage('تعذر حذف المرجع. حاول مرة أخرى.');
    } finally {
      _pendingReferenceDeletes.remove(reference.id);
      if (mounted) setState(() {});
    }
  }

  Future<String?> _requestName(String? current) => showDialog<String?>(
    context: context,
    builder: (context) => _NameDialog(
      title: 'تسمية الحفظ',
      hintText: 'اسم اختياري',
      initialText: current,
    ),
  );

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: widget.embedded
        ? _buildEmbeddedContent()
        : _buildStandaloneContent(),
  );

  Widget _buildStandaloneContent() => DefaultTabController(
    length: 5,
    child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('المحفوظات'),
        bottom: const TabBar(
          isScrollable: true,
          tabs: [
            Tab(text: 'الآيات المحفوظة'),
            Tab(text: 'المرجعيات'),
            Tab(text: 'علامات الصفحات'),
            Tab(text: 'الآيات المميزة'),
            Tab(text: 'ملاحظاتي'),
          ],
        ),
      ),
      body: FutureBuilder<_SavedData>(
        future: _data,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('تعذر تحميل المحفوظات.'),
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
          final data = snapshot.requireData;
          return TabBarView(
            children: [
              _SavedAyahList(
                keys: data.ayahs,
                ranges: data.ranges,
                repository: widget.repository,
                onOpen: _openAyah,
                onRemove: (key) async {
                  await widget.store.removeSavedAyah(key);
                  _reload();
                },
                onRemoveRange: (id) async {
                  await widget.store.removeRangeBookmark(id);
                  _reload();
                },
                onRename: (bookmark) async {
                  final name = await _requestName(bookmark.title);
                  if (name == null) return;
                  await widget.store.renameAyahBookmark(bookmark.ayahKey, name);
                  _reload();
                },
                onRenameRange: (bookmark) async {
                  final name = await _requestName(bookmark.title);
                  if (name == null) return;
                  await widget.store.renameRangeBookmark(bookmark.id, name);
                  _reload();
                },
              ),
              _RibbonReferenceList(
                items: data.references,
                pendingDeleteIds: _pendingReferenceDeletes,
                onOpen: _openReference,
                onManage: _manageReference,
              ),
              _SavedPageList(
                pages: data.pages,
                onOpen: _openPage,
                onRemove: (page) async {
                  await widget.store.removeSavedPage(page);
                  _reload();
                },
                onRename: (bookmark) async {
                  final name = await _requestName(bookmark.title);
                  if (name == null) return;
                  await widget.store.renamePageBookmark(
                    bookmark.pageNumber,
                    name,
                  );
                  _reload();
                },
              ),
              _AnnotationList(
                annotations: data.annotations
                    .where((annotation) => annotation.hasHighlight)
                    .toList(),
                repository: widget.repository,
                onOpen: _openAyah,
              ),
              _AnnotationList(
                annotations: data.annotations
                    .where((annotation) => annotation.hasNote)
                    .toList(),
                repository: widget.repository,
                onOpen: _openAyah,
                showNotes: true,
              ),
            ],
          );
        },
      ),
    ),
  );

  Widget _buildEmbeddedContent() => FutureBuilder<_SavedData>(
    future: _data,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return _SavedLoadError(onRetry: _reload);
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final data = snapshot.requireData;
      return ListView(
        key: const PageStorageKey<String>('quran-references-scroll'),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          const _SavedSectionHeader(
            icon: Icons.bookmark_outline_rounded,
            title: 'المرجعيات',
            subtitle: 'شرائط القراءة المتحركة المسماة',
          ),
          _RibbonReferenceList(
            items: data.references,
            pendingDeleteIds: _pendingReferenceDeletes,
            onOpen: _openReference,
            onManage: _manageReference,
            embedded: true,
          ),
          const SizedBox(height: 24),
          const _SavedSectionHeader(
            icon: Icons.bookmarks_outlined,
            title: 'الآيات والصفحات المحفوظة',
            subtitle: 'محفوظات ثابتة لا تحرّك شريط القراءة',
          ),
          _SavedAyahList(
            keys: data.ayahs,
            ranges: data.ranges,
            repository: widget.repository,
            onOpen: _openAyah,
            onRemove: (key) async {
              await widget.store.removeSavedAyah(key);
              _reload();
            },
            onRemoveRange: (id) async {
              await widget.store.removeRangeBookmark(id);
              _reload();
            },
            onRename: (bookmark) async {
              final name = await _requestName(bookmark.title);
              if (name == null) return;
              await widget.store.renameAyahBookmark(bookmark.ayahKey, name);
              _reload();
            },
            onRenameRange: (bookmark) async {
              final name = await _requestName(bookmark.title);
              if (name == null) return;
              await widget.store.renameRangeBookmark(bookmark.id, name);
              _reload();
            },
            embedded: true,
          ),
          _SavedPageList(
            pages: data.pages,
            onOpen: _openPage,
            onRemove: (page) async {
              await widget.store.removeSavedPage(page);
              _reload();
            },
            onRename: (bookmark) async {
              final name = await _requestName(bookmark.title);
              if (name == null) return;
              await widget.store.renamePageBookmark(bookmark.pageNumber, name);
              _reload();
            },
            embedded: true,
          ),
        ],
      );
    },
  );
}

final class _SavedLoadError extends StatelessWidget {
  const _SavedLoadError({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('تعذر تحميل المحفوظات.'),
        const SizedBox(height: 12),
        FilledButton.tonal(
          onPressed: onRetry,
          child: const Text('إعادة المحاولة'),
        ),
      ],
    ),
  );
}

final class _SavedSectionHeader extends StatelessWidget {
  const _SavedSectionHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
  });
  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: context.appColors.primaryContainer,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: context.appColors.primary, size: 22),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontFamily: AppFonts.thmanyahSans,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: context.appColors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontFamily: AppFonts.thmanyahSans,
                  fontSize: 13,
                  color: context.appColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

final class _SavedData {
  const _SavedData({
    required this.ayahs,
    required this.pages,
    required this.annotations,
    required this.ranges,
    required this.references,
  });
  final List<QuranAyahBookmark> ayahs;
  final List<QuranRangeBookmark> ranges;
  final List<QuranPageBookmark> pages;
  final List<QuranAnnotation> annotations;
  final List<_RibbonReferenceItem> references;
}

final class _RibbonReferenceItem {
  const _RibbonReferenceItem({
    required this.reference,
    required this.target,
    required this.surahName,
  });
  final QuranRibbonReference reference;
  final QuranNavigationTarget target;
  final String surahName;
}


final class _SavedCard extends StatelessWidget {
  const _SavedCard({required this.child, this.onTap, this.cardKey});
  final Widget child;
  final VoidCallback? onTap;
  final Key? cardKey;
  @override
  Widget build(BuildContext context) => Padding(
    key: cardKey,
    padding: const EdgeInsets.only(bottom: 10),
    child: AppGlassSurface(
      borderRadius: BorderRadius.circular(20),
      level: AppGlassSurfaceLevel.reader,
      padding: EdgeInsets.zero,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: child,
          ),
        ),
      ),
    ),
  );
}

final class _LocationChip extends StatelessWidget {
  const _LocationChip(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(
      color: context.appColors.primaryContainer,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      label,
      style: TextStyle(
        fontFamily: AppFonts.thmanyahSans,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: context.appColors.primary,
      ),
    ),
  );
}

TextStyle _savedTitle(BuildContext c) => TextStyle(
  fontFamily: AppFonts.thmanyahSans,
  fontSize: 16,
  fontWeight: FontWeight.w700,
  color: c.appColors.textPrimary,
);
TextStyle _savedSub(BuildContext c) => TextStyle(
  fontFamily: AppFonts.thmanyahSans,
  fontSize: 13,
  height: 1.45,
  color: c.appColors.textSecondary,
);

final class _RibbonReferenceList extends StatelessWidget {
  const _RibbonReferenceList({
    required this.items,
    required this.pendingDeleteIds,
    required this.onOpen,
    required this.onManage,
    this.embedded = false,
  });
  final List<_RibbonReferenceItem> items;
  final Set<String> pendingDeleteIds;
  final ValueChanged<_RibbonReferenceItem> onOpen;
  final void Function(_RibbonReferenceItem, String) onManage;
  final bool embedded;

  @override
  Widget build(BuildContext context) => items.isEmpty
      ? const _EmptySaved(
          icon: Icons.bookmark_add_outlined,
          title: 'لا مرجعيات بعد',
          message:
              'المرجع شريط قراءة ملوّن يتحرك معك داخل المصحف. اسحب الشريط داخل المصحف لإنشاء أول مرجع، ثم سمّه ولوّنه من هنا.',
        )
      : ListView.builder(
          key: const ValueKey('quran-ribbon-reference-list'),
          padding: embedded ? EdgeInsets.zero : const EdgeInsets.all(16),
          itemCount: items.length,
          shrinkWrap: embedded,
          physics: embedded ? const NeverScrollableScrollPhysics() : null,
          itemBuilder: (context, index) {
            final item = items[index];
            final reference = item.reference;
            final deletePending = pendingDeleteIds.contains(reference.id);
            return _SavedCard(
              cardKey: ValueKey('quran-ribbon-reference-${reference.id}'),
              onTap: deletePending ? null : () => onOpen(item),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _RibbonSwatch(color: quranRibbonColor(reference.colorId)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          reference.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _savedTitle(context),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _LocationChip(item.surahName),
                            if (reference.ayahKey != null)
                              _LocationChip(
                                'الآية ${ArabicNumerals.integer(reference.ayahKey!.ayahNumber)}',
                              ),
                            _LocationChip(
                              'الصفحة ${ArabicNumerals.integer(reference.pageNumber)}',
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'اضغط للانتقال إلى موضع الشريط',
                          style: _savedSub(context),
                        ),
                      ],
                    ),
                  ),
                  if (deletePending)
                    const SizedBox.square(
                      dimension: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    PopupMenuButton<String>(
                      tooltip: 'إدارة المرجع',
                      onSelected: (action) => onManage(item, action),
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: 'rename',
                          child: Text('إعادة التسمية'),
                        ),
                        for (final choice in quranRibbonColors)
                          PopupMenuItem(
                            value: 'color:${choice.id}',
                            child: Row(
                              children: [
                                _RibbonSwatch(
                                  color: choice.color,
                                  compact: true,
                                ),
                                const SizedBox(width: 8),
                                Text(choice.label),
                              ],
                            ),
                          ),
                        const PopupMenuDivider(),
                        const PopupMenuItem(
                          value: 'delete',
                          child: Text('حذف المرجع'),
                        ),
                      ],
                    ),
                ],
              ),
            );
          },
        );
}

final class _RibbonSwatch extends StatelessWidget {
  const _RibbonSwatch({required this.color, this.compact = false});
  final Color color;
  final bool compact;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'لون المرجع',
    child: Container(
      width: compact ? 18 : 34,
      height: compact ? 24 : 52,
      decoration: BoxDecoration(
        color: color,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(6),
          bottom: Radius.circular(3),
        ),
      ),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Icon(
          Icons.bookmark,
          size: compact ? 16 : 24,
          color: Colors.white,
        ),
      ),
    ),
  );
}

final class _SavedAyahList extends StatelessWidget {
  const _SavedAyahList({
    required this.keys,
    required this.ranges,
    required this.repository,
    required this.onOpen,
    required this.onRemove,
    required this.onRemoveRange,
    required this.onRename,
    required this.onRenameRange,
    this.embedded = false,
  });
  final List<QuranAyahBookmark> keys;
  final List<QuranRangeBookmark> ranges;
  final QuranRepository repository;
  final ValueChanged<AyahKey> onOpen;
  final ValueChanged<AyahKey> onRemove;
  final ValueChanged<String> onRemoveRange;
  final ValueChanged<QuranAyahBookmark> onRename;
  final ValueChanged<QuranRangeBookmark> onRenameRange;
  final bool embedded;

  PopupMenuButton<String> _menu(VoidCallback rename, VoidCallback remove) =>
      PopupMenuButton<String>(
        tooltip: 'إدارة المحفوظ',
        onSelected: (a) => a == 'rename' ? rename() : remove(),
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'rename', child: Text('إعادة تسمية')),
          PopupMenuItem(value: 'remove', child: Text('إزالة')),
        ],
      );

  @override
  Widget build(BuildContext context) => keys.isEmpty && ranges.isEmpty
      ? const _EmptySaved(
          icon: Icons.format_quote_rounded,
          title: 'لا آيات محفوظة بعد',
          message: 'احفظ آية أو نطاقًا من داخل المصحف وسيظهر هنا للوصول السريع.',
        )
      : ListView.builder(
          padding: embedded ? EdgeInsets.zero : const EdgeInsets.all(16),
          itemCount: keys.length + ranges.length,
          shrinkWrap: embedded,
          physics: embedded ? const NeverScrollableScrollPhysics() : null,
          itemBuilder: (context, index) {
            if (index >= keys.length) {
              final range = ranges[index - keys.length];
              return _SavedCard(
                onTap: () => onOpen(range.start),
                child: Row(
                  children: [
                    Icon(Icons.format_quote_rounded,
                        color: context.appColors.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            range.title ??
                                '${range.start.serialize()} – ${range.end.serialize()}',
                            style: _savedTitle(context),
                          ),
                          Text('نطاق آيات محفوظ', style: _savedSub(context)),
                        ],
                      ),
                    ),
                    _menu(() => onRenameRange(range),
                        () => onRemoveRange(range.id)),
                  ],
                ),
              );
            }
            final bookmark = keys[index];
            final key = bookmark.ayahKey;
            return FutureBuilder<(QuranSurah?, QuranAyah?)>(
              future: _loadAyah(repository, key),
              builder: (context, snapshot) => _SavedCard(
                onTap: () => onOpen(key),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            bookmark.title ??
                                '${snapshot.data?.$1?.nameArabic ?? 'سورة'} · الآية ${ArabicNumerals.integer(key.ayahNumber)}',
                            style: _savedTitle(context),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            snapshot.data?.$2?.textUthmani ?? key.serialize(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: _savedSub(context),
                          ),
                        ],
                      ),
                    ),
                    _menu(() => onRename(bookmark), () => onRemove(key)),
                  ],
                ),
              ),
            );
          },
        );
}

Future<(QuranSurah?, QuranAyah?)> _loadAyah(
  QuranRepository repository,
  AyahKey key,
) async =>
    (await repository.getSurah(key.surahNumber), await repository.getAyah(key));

final class _SavedPageList extends StatelessWidget {
  const _SavedPageList({
    required this.pages,
    required this.onOpen,
    required this.onRemove,
    required this.onRename,
    this.embedded = false,
  });
  final List<QuranPageBookmark> pages;
  final ValueChanged<int> onOpen;
  final ValueChanged<int> onRemove;
  final ValueChanged<QuranPageBookmark> onRename;
  final bool embedded;
  @override
  Widget build(BuildContext context) => pages.isEmpty
      ? const _EmptySaved(
          icon: Icons.menu_book_outlined,
          title: 'لا صفحات محفوظة بعد',
          message: 'احفظ صفحة من داخل المصحف وستظهر هنا.',
        )
      : ListView.builder(
          padding: embedded ? EdgeInsets.zero : const EdgeInsets.all(16),
          itemCount: pages.length,
          shrinkWrap: embedded,
          physics: embedded ? const NeverScrollableScrollPhysics() : null,
          itemBuilder: (context, index) {
            final page = pages[index];
            return _SavedCard(
              onTap: () => onOpen(page.pageNumber),
              child: Row(
                children: [
                  Icon(Icons.menu_book_outlined,
                      color: context.appColors.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          page.title ??
                              'صفحة ${ArabicNumerals.integer(page.pageNumber)}',
                          style: _savedTitle(context),
                        ),
                        if (page.title != null)
                          Text(
                            'الصفحة ${ArabicNumerals.integer(page.pageNumber)}',
                            style: _savedSub(context),
                          ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'إدارة الصفحة المحفوظة',
                    onSelected: (a) => a == 'rename'
                        ? onRename(page)
                        : onRemove(page.pageNumber),
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                          value: 'rename', child: Text('إعادة تسمية')),
                      PopupMenuItem(value: 'remove', child: Text('إزالة')),
                    ],
                  ),
                ],
              ),
            );
          },
        );
}

final class _AnnotationList extends StatelessWidget {
  const _AnnotationList({
    required this.annotations,
    required this.repository,
    required this.onOpen,
    this.showNotes = false,
  });
  final List<QuranAnnotation> annotations;
  final QuranRepository repository;
  final ValueChanged<AyahKey> onOpen;
  final bool showNotes;
  @override
  Widget build(BuildContext context) => annotations.isEmpty
      ? _EmptySaved(
          icon: showNotes
              ? Icons.edit_note_rounded
              : Icons.format_color_fill_rounded,
          title: showNotes ? 'لا ملاحظات بعد' : 'لا آيات مميزة بعد',
          message: showNotes
              ? 'لا توجد ملاحظات محفوظة.'
              : 'لا توجد آيات مميزة.',
        )
      : ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: annotations.length,
          itemBuilder: (context, index) {
            final annotation = annotations[index];
            final key = annotation.ayahStart ?? annotation.wordStart!.ayahKey;
            return FutureBuilder(
              future: repository.getSurah(key.surahNumber),
              builder: (context, snapshot) => _SavedCard(
                onTap: () => onOpen(key),
                child: Row(
                  children: [
                    Icon(
                      showNotes
                          ? Icons.edit_note_rounded
                          : Icons.format_color_fill_rounded,
                      color: context.appColors.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${snapshot.data?.nameArabic ?? 'سورة'} · الآية ${ArabicNumerals.integer(key.ayahNumber)}',
                            style: _savedTitle(context),
                          ),
                          if (showNotes)
                            Text(annotation.comment ?? '',
                                style: _savedSub(context)),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_left_rounded),
                  ],
                ),
              ),
            );
          },
        );
}

final class _EmptySaved extends StatelessWidget {
  const _EmptySaved({
    required this.message,
    this.title,
    this.icon = Icons.bookmarks_outlined,
  });
  final String message;
  final String? title;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: AppGlassSurface(
      borderRadius: BorderRadius.circular(22),
      level: AppGlassSurfaceLevel.reader,
      padding: const EdgeInsets.fromLTRB(22, 26, 22, 26),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              color: context.appColors.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 30, color: context.appColors.primary),
          ),
          const SizedBox(height: 14),
          if (title != null) ...[
            Text(
              title!,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppFonts.thmanyahSans,
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: context.appColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
          ],
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppFonts.thmanyahSans,
              fontSize: 13.5,
              height: 1.6,
              color: context.appColors.textSecondary,
            ),
          ),
        ],
      ),
    ),
  );
}

/// Owns its [TextEditingController] so it is disposed with the dialog
/// route (after the exit animation), not when the dialog future resolves.
class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.title,
    required this.hintText,
    this.initialText,
  });

  final String title;
  final String hintText;
  final String? initialText;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialText,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _controller,
      maxLength: 80,
      autofocus: true,
      decoration: InputDecoration(hintText: widget.hintText),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('إلغاء'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _controller.text.trim()),
        child: const Text('حفظ'),
      ),
    ],
  );
}
