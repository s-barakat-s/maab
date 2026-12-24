import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/application/mushaf/qpc_v4_tajweed_pack_source.dart';
import 'package:tasbeh/features/quran/application/tafsir/quran_tafsir_provider.dart';
import 'package:tasbeh/features/quran/application/text/quran_copy_text_provider.dart';
import 'package:tasbeh/features/quran/application/translation/quran_translation_controller.dart';
import 'package:tasbeh/features/quran/data/annotations/quran_annotation_store.dart';
import 'package:tasbeh/features/quran/domain/mushaf/qpc_v4_tajweed_pack.dart';
import 'package:tasbeh/features/quran/domain/navigation/quran_navigation.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'package:tasbeh/features/quran/domain/search/quran_search.dart';
import 'package:tasbeh/features/quran/presentation/quran_reader_screen.dart';
import 'package:tasbeh/features/quran/presentation/quran_routes.dart';
import 'package:tasbeh/shared/widgets/app_glass_surface.dart';

final class QuranSearchScreen extends StatefulWidget {
  const QuranSearchScreen({
    required this.searchRepository,
    required this.navigation,
    required this.quranRepository,
    this.qpcPackSource,
    this.qpcPackManifest,
    this.copyTextProvider,
    this.tafsirProvider,
    this.translationController,
    this.annotationStore,
    this.onRequestQuickJump,
    super.key,
  });

  final QuranSearchRepository searchRepository;
  final QuranNavigation navigation;
  final QuranRepository quranRepository;
  final QpcV4TajweedPackSource? qpcPackSource;
  final QpcV4TajweedManifest? qpcPackManifest;
  final QuranCopyTextProvider? copyTextProvider;
  final QuranTafsirProvider? tafsirProvider;
  final QuranTranslationController? translationController;
  final QuranAnnotationStore? annotationStore;
  final Future<QuranNavigationTarget?> Function()? onRequestQuickJump;

  @override
  State<QuranSearchScreen> createState() => _QuranSearchScreenState();
}

class _QuranSearchScreenState extends State<QuranSearchScreen> {
  final _query = TextEditingController();
  Timer? _debounce;
  List<QuranSearchResult> _results = const [];
  bool _searching = false;
  bool _hasSearched = false;
  String? _error;
  int _requestVersion = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    if (value.trim().isEmpty) {
      setState(() {
        _results = const [];
        _hasSearched = false;
        _searching = false;
        _error = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 250), () => _search(value));
  }

  Future<void> _search(String value) async {
    final version = ++_requestVersion;
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final results = await widget.searchRepository.search(value);
      if (!mounted || version != _requestVersion) return;
      setState(() {
        _results = results;
        _hasSearched = true;
      });
    } on QuranSearchQueryException catch (error) {
      if (!mounted || version != _requestVersion) return;
      setState(() {
        _results = const [];
        _hasSearched = true;
        _error = error.message;
      });
    } on Object {
      if (!mounted || version != _requestVersion) return;
      setState(() {
        _results = const [];
        _hasSearched = true;
        _error = 'تعذر البحث في البيانات المحلية.';
      });
    } finally {
      if (mounted && version == _requestVersion) {
        setState(() => _searching = false);
      }
    }
  }

  Future<void> _openResult(QuranSearchResult result) async {
    final target = await widget.navigation.resolveAyah(result.ayahKey);
    if (!mounted) return;
    if (target == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر إسقاط الآية على المصحف المحدد.')),
      );
      return;
    }
    await Navigator.of(context).push<void>(
      quranFadeRoute(
        (_) => QuranReaderScreen(
          repository: widget.quranRepository,
          target: target,
          qpcPackSource: widget.qpcPackSource,
          qpcPackManifest: widget.qpcPackManifest,
          copyTextProvider: widget.copyTextProvider,
          tafsirProvider: widget.tafsirProvider,
          translationController: widget.translationController,
          annotationStore: widget.annotationStore,
          trackReadingProgress: false,
          initialMode: widget.qpcPackSource == null
              ? QuranReadingMode.text
              : QuranReadingMode.paper,
          onOpenSearch: () => Navigator.of(context).pop(),
          onRequestQuickJump: widget.onRequestQuickJump,
        ),
        readerSurface: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: 0,
        title: Text(
          'البحث في القرآن',
          style: TextStyle(
            fontFamily: AppFonts.thmanyahSans,
            fontSize: 21,
            fontWeight: FontWeight.w800,
            color: colors.textPrimary,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: colors.primaryContainer,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          Icons.manage_search_rounded,
                          color: colors.primary,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'ابحث في آيات القرآن الكريم',
                              style: TextStyle(
                                fontFamily: AppFonts.thmanyahSans,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: colors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'بحث محلي دون اتصال بالإنترنت، مع الحركات أو بدونها.',
                              style: TextStyle(
                                fontFamily: AppFonts.thmanyahSans,
                                fontSize: 12.5,
                                height: 1.45,
                                color: colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                  child: TextField(
                    controller: _query,
                    onChanged: _onQueryChanged,
                    onSubmitted: _search,
                    textInputAction: TextInputAction.search,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontFamily: AppFonts.thmanyahSans,
                      fontSize: 16,
                      color: colors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: 'اكتب كلمة أو أكثر من الآية…',
                      hintStyle: TextStyle(
                        fontFamily: AppFonts.thmanyahSans,
                        fontSize: 15,
                        color: colors.textSecondary,
                      ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: colors.primary,
                      ),
                      suffixIcon: _query.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'مسح البحث',
                              onPressed: () {
                                _query.clear();
                                _onQueryChanged('');
                              },
                              icon: const Icon(Icons.close_rounded),
                            ),
                      filled: true,
                      fillColor: colors.surface.withValues(alpha: .96),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 16,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: BorderSide(color: colors.outline),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: BorderSide(color: colors.outline),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: BorderSide(
                          color: colors.primary,
                          width: 1.6,
                        ),
                      ),
                    ),
                  ),
                ),
                if (_searching)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: LinearProgressIndicator(
                      minHeight: 3,
                      borderRadius: BorderRadius.circular(99),
                      color: colors.primary,
                      backgroundColor: colors.primaryContainer,
                    ),
                  ),
                Expanded(child: _buildResults()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildResults() {
    if (_error != null) {
      return _SearchMessage(
        icon: Icons.error_outline_rounded,
        title: 'تعذر تنفيذ البحث',
        message: _error!,
      );
    }
    if (!_hasSearched) {
      return const _SearchMessage(
        icon: Icons.manage_search_rounded,
        title: 'ابدأ بكتابة كلمة من الآية',
        message: 'يمكن البحث مع الحركات أو بدونها، ويظل نص العرض دون تغيير.',
      );
    }
    if (_results.isEmpty) {
      return const _SearchMessage(
        icon: Icons.search_off_rounded,
        title: 'لا توجد نتائج',
        message: 'جرّب كلمة أقصر أو احذف علامات الترقيم.',
      );
    }
    final colors = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  '${ArabicNumerals.integer(_results.length, groupThousands: false)} نتيجة',
                  style: TextStyle(
                    fontFamily: AppFonts.thmanyahSans,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: colors.primary,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'اضغط أي نتيجة للانتقال إلى موضعها في المصحف',
                  style: TextStyle(
                    fontFamily: AppFonts.thmanyahSans,
                    fontSize: 12.5,
                    color: colors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            itemCount: _results.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final result = _results[index];
              final ayahLabel =
                  'الآية ${ArabicNumerals.integer(result.ayahKey.ayahNumber, groupThousands: false)}';
              return Semantics(
                button: true,
                label: '${result.surahNameArabic}، $ayahLabel',
                child: AppGlassSurface(
                  borderRadius: BorderRadius.circular(20),
                  level: AppGlassSurfaceLevel.reader,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => _openResult(result),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  result.surahNameArabic,
                                  style: TextStyle(
                                    fontFamily: AppFonts.thmanyahSans,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: colors.textPrimary,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.surfaceSoft,
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  ayahLabel,
                                  style: TextStyle(
                                    fontFamily: AppFonts.thmanyahSans,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: colors.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Icon(
                                Icons.chevron_left_rounded,
                                size: 20,
                                color: colors.textSecondary,
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: colors.surfaceSoft.withValues(alpha: .65),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(
                              result.displayText,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: AppFonts.quranText,
                                fontSize: 19,
                                height: 1.65,
                                color: colors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

final class _SearchMessage extends StatelessWidget {
  const _SearchMessage({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
          decoration: BoxDecoration(
            color: colors.surfaceSoft.withValues(alpha: .55),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: colors.surface.withValues(alpha: .9),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 34, color: colors.primary),
              ),
              const SizedBox(height: 18),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppFonts.thmanyahSans,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppFonts.thmanyahSans,
                  fontSize: 14,
                  height: 1.65,
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
