import 'package:flutter/material.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/domain/annotations/quran_annotation.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/presentation/uthmanic_ayah_text.dart';

@immutable
final class QuranAyahAnnotationEdit {
  const QuranAyahAnnotationEdit({
    required this.colorId,
    required this.colorChanged,
    required this.note,
    required this.highlightOpacity,
  });

  final QuranHighlightColorId? colorId;
  final bool colorChanged;
  final String? note;
  final double highlightOpacity;
}

Future<QuranAyahAnnotationEdit?> showQuranAyahAnnotationSheet(
  BuildContext context, {
  required List<QuranAyah> ayahs,
  required Map<int, String> surahNames,
  QuranHighlightColorId? initialColor,
  bool mixedInitialColors = false,
  String? initialNote,
  double initialOpacity = .32,
}) => showModalBottomSheet<QuranAyahAnnotationEdit>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Theme.of(context).colorScheme.surface,
  builder: (_) => _QuranAyahAnnotationSheet(
    ayahs: ayahs,
    surahNames: surahNames,
    initialColor: initialColor,
    mixedInitialColors: mixedInitialColors,
    initialNote: initialNote,
    initialOpacity: initialOpacity,
  ),
);

final class _QuranAyahAnnotationSheet extends StatefulWidget {
  const _QuranAyahAnnotationSheet({
    required this.ayahs,
    required this.surahNames,
    required this.initialColor,
    required this.mixedInitialColors,
    required this.initialNote,
    required this.initialOpacity,
  });

  final List<QuranAyah> ayahs;
  final Map<int, String> surahNames;
  final QuranHighlightColorId? initialColor;
  final bool mixedInitialColors;
  final String? initialNote;
  final double initialOpacity;

  @override
  State<_QuranAyahAnnotationSheet> createState() =>
      _QuranAyahAnnotationSheetState();
}

final class _QuranAyahAnnotationSheetState
    extends State<_QuranAyahAnnotationSheet> {
  final _formKey = GlobalKey<FormState>();
  final _scrollController = ScrollController();
  late final TextEditingController _noteController;
  late QuranHighlightColorId? _selectedColor;
  var _colorTouched = false;
  var _closingAfterConfirmation = false;
  late double _highlightOpacity;

  bool get _isSingleAyah => widget.ayahs.length == 1;

  bool get _isDirty =>
      _colorTouched ||
      _highlightOpacity != widget.initialOpacity ||
      (_isSingleAyah && _noteController.text != (widget.initialNote ?? ''));

  @override
  void initState() {
    super.initState();
    _selectedColor = widget.initialColor;
    _highlightOpacity = widget.initialOpacity;
    _noteController = TextEditingController(text: widget.initialNote);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _requestClose() async {
    if (!_isDirty) {
      Navigator.of(context).pop();
      return;
    }
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تجاهل التغييرات؟'),
        content: const Text('لن تُحفظ التعديلات التي أجريتها.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('متابعة التحرير'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('تجاهل'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      _closingAfterConfirmation = true;
      Navigator.of(context).pop();
    }
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final rawNote = _isSingleAyah ? _noteController.text : '';
    Navigator.of(context).pop(
      QuranAyahAnnotationEdit(
        colorId: _selectedColor,
        colorChanged: _colorTouched || !widget.mixedInitialColors,
        note: rawNote.trim().isEmpty ? null : rawNote,
        highlightOpacity: _highlightOpacity,
      ),
    );
  }

  String get _selectionTitle {
    final first = widget.ayahs.first.key;
    final last = widget.ayahs.last.key;
    final firstName = widget.surahNames[first.surahNumber] ?? 'سورة';
    if (first == last) {
      return '$firstName · الآية '
          '${ArabicNumerals.integer(first.ayahNumber, groupThousands: false)}';
    }
    final lastName = widget.surahNames[last.surahNumber] ?? firstName;
    return '$firstName '
        '${ArabicNumerals.integer(first.ayahNumber, groupThousands: false)} – '
        '$lastName ${ArabicNumerals.integer(last.ayahNumber, groupThousands: false)}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final viewInsets = MediaQuery.viewInsetsOf(context).bottom;
    final availableHeight = (MediaQuery.sizeOf(context).height - viewInsets)
        .clamp(240.0, MediaQuery.sizeOf(context).height)
        .toDouble();
    return PopScope(
      canPop: !_isDirty || _closingAfterConfirmation,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _requestClose();
      },
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: AnimatedPadding(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.only(bottom: viewInsets),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: availableHeight * .9),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 12, 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'ملاحظة وتمييز',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  fontFamily: AppFonts.thmanyahSans,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'إغلاق',
                          onPressed: _requestClose,
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: SingleChildScrollView(
                      key: const ValueKey('ayah-annotation-scroll'),
                      controller: _scrollController,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            _selectionTitle,
                            style: TextStyle(
                              fontFamily: AppFonts.thmanyahSans,
                              fontWeight: FontWeight.w700,
                              color: colors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: colors.surfaceSoft,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: colors.outline),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              child: FutureBuilder<void>(
                                future: KfgqpcUthmanicHafsFont.load(),
                                builder: (context, snapshot) => Column(
                                  children: [
                                    for (final ayah in widget.ayahs)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 4,
                                        ),
                                        child: UthmanicAyahText(
                                          text: ayah.textUthmani,
                                          ayahNumber: ayah.key.ayahNumber,
                                          style: const TextStyle(
                                            fontSize: 23,
                                            height: 1.6,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (_selectedColor != null) ...[
                            const SizedBox(height: 18),
                            Text(
                              'شدة اللون',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    fontFamily: AppFonts.thmanyahSans,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            Slider(
                              key: const ValueKey('annotation-opacity-slider'),
                              value: _highlightOpacity.clamp(.12, .65),
                              min: .12,
                              max: .65,
                              divisions: 10,
                              label: '${(_highlightOpacity * 100).round()}٪',
                              onChanged: (value) =>
                                  setState(() => _highlightOpacity = value),
                            ),
                          ],
                          const SizedBox(height: 22),
                          Text(
                            'تمييز الآية',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  fontFamily: AppFonts.thmanyahSans,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 10),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              const spacing = 8.0;
                              final columns = constraints.maxWidth >= 520
                                  ? 3
                                  : 2;
                              final itemWidth =
                                  (constraints.maxWidth -
                                      spacing * (columns - 1)) /
                                  columns;
                              return Wrap(
                                alignment: WrapAlignment.center,
                                spacing: spacing,
                                runSpacing: spacing,
                                children: [
                                  SizedBox(
                                    width: itemWidth,
                                    child: _ColorChoice(
                                      key: const ValueKey(
                                        'annotation-color-none',
                                      ),
                                      label: 'بدون تمييز',
                                      color: null,
                                      selected:
                                          !widget.mixedInitialColors &&
                                          _selectedColor == null,
                                      onSelected: () => setState(() {
                                        _selectedColor = null;
                                        _colorTouched = true;
                                      }),
                                    ),
                                  ),
                                  for (final choice in _ayahHighlightChoices)
                                    SizedBox(
                                      width: itemWidth,
                                      child: _ColorChoice(
                                        key: ValueKey(
                                          'annotation-color-${choice.id.name}',
                                        ),
                                        label: choice.label,
                                        color: choice.color,
                                        selected: _selectedColor == choice.id,
                                        onSelected: () => setState(() {
                                          _selectedColor = choice.id;
                                          _colorTouched = true;
                                        }),
                                      ),
                                    ),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 22),
                          Text(
                            'ملاحظتي',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  fontFamily: AppFonts.thmanyahSans,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 8),
                          if (_isSingleAyah)
                            TextFormField(
                              key: const ValueKey('ayah-note-field'),
                              controller: _noteController,
                              textDirection: TextDirection.rtl,
                              minLines: 3,
                              maxLines: 8,
                              maxLength: 2000,
                              scrollPadding: EdgeInsets.only(
                                bottom: viewInsets + 96,
                              ),
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(
                                hintText: 'اكتب تأملك أو ملاحظتك على الآية...',
                                border: OutlineInputBorder(),
                              ),
                            )
                          else
                            Text(
                              'لإضافة ملاحظة، حدّد آية واحدة. سيُطبّق اللون '
                              'المختار على جميع الآيات المحددة.',
                              style: TextStyle(
                                fontFamily: AppFonts.thmanyahSans,
                                height: 1.5,
                                color: colors.textSecondary,
                              ),
                            ),
                          const SizedBox(height: 18),
                          FilledButton.icon(
                            key: const ValueKey('save-ayah-annotation'),
                            onPressed: _submit,
                            icon: const Icon(Icons.check_rounded),
                            label: const Text('حفظ'),
                            style: const ButtonStyle(
                              minimumSize: WidgetStatePropertyAll(
                                Size.fromHeight(50),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

final class _ColorChoice extends StatelessWidget {
  const _ColorChoice({
    super.key,
    required this.label,
    required this.color,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final Color? color;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) => ChoiceChip(
    label: Text(label),
    selected: selected,
    onSelected: (_) => onSelected(),
    avatar: color == null
        ? const Icon(Icons.block_rounded, size: 17)
        : DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color!.withValues(alpha: .55),
            ),
            child: const SizedBox.square(dimension: 18),
          ),
    selectedColor: color?.withValues(alpha: .25),
    checkmarkColor: Theme.of(context).colorScheme.onSurface,
    labelStyle: const TextStyle(fontFamily: AppFonts.thmanyahSans),
  );
}

final class _HighlightChoice {
  const _HighlightChoice(this.id, this.label, this.color);
  final QuranHighlightColorId id;
  final String label;
  final Color color;
}

const _ayahHighlightChoices = [
  _HighlightChoice(
    QuranHighlightColorId.yellow,
    'أصفر هادئ',
    Color(0xFFE9C75A),
  ),
  _HighlightChoice(QuranHighlightColorId.green, 'أخضر هادئ', Color(0xFF86B58A)),
  _HighlightChoice(QuranHighlightColorId.blue, 'أزرق هادئ', Color(0xFF7EAAC7)),
  _HighlightChoice(QuranHighlightColorId.pink, 'وردي هادئ', Color(0xFFD9A0AD)),
];
