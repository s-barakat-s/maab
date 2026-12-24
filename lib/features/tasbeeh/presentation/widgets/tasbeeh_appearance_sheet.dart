import 'package:flutter/material.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/tasbeeh/data/repositories/tasbeeh_appearance_repository.dart';
import 'package:tasbeh/features/tasbeeh/presentation/widgets/tasbeeh_strand.dart';

Future<void> showTasbeehAppearance(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => const _AppearanceSheet(),
    );

class _AppearanceSheet extends StatefulWidget {
  const _AppearanceSheet();
  @override
  State<_AppearanceSheet> createState() => _AppearanceSheetState();
}

class _AppearanceSheetState extends State<_AppearanceSheet> {
  final _store = TasbeehAppearanceRepository.instance;
  late TasbeehBeadStyle _style = _store.style;
  late int _count = _store.beadCount;
  bool _saving = false;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'شكل السبحة',
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontFamily: AppFonts.primary),
            ),
            SizedBox(
              height: 125,
              child: TasbeehStrand(
                count: _count ~/ 2,
                arcTop: .32,
                beadCount: _count,
                style: _style,
              ),
            ),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 16,
              runSpacing: 12,
              children: [
                for (final style in TasbeehBeadStyle.values)
                  Semantics(
                    selected: style == _style,
                    child: OutlinedButton(
                      key: ValueKey('bead-style-${style.name}'),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(
                          color: style == _style
                              ? context.appColors.primary
                              : Colors.transparent,
                          width: 2,
                        ),
                        padding: const EdgeInsets.all(12),
                      ),
                      onPressed: _saving
                          ? null
                          : () => setState(() => _style = style),
                      child: Column(
                        children: [
                          TasbeehBeadSwatch(style, size: 48),
                          const SizedBox(height: 8),
                          Text(style.label),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            const Text('عدد الحبات'),
            const SizedBox(height: 10),
            SegmentedButton<int>(
              segments: [
                for (final value in [33, 99, 100])
                  ButtonSegment(
                    value: value,
                    label: Text(ArabicNumerals.integer(value)),
                  ),
              ],
              selected: {_count},
              onSelectionChanged: _saving
                  ? null
                  : (values) => setState(() => _count = values.single),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const ValueKey('save-bead-appearance'),
                onPressed: _saving
                    ? null
                    : () async {
                        setState(() => _saving = true);
                        try {
                          await _store.setAppearance(_style, _count);
                          if (context.mounted) Navigator.pop(context);
                        } catch (_) {
                          if (!context.mounted) return;
                          setState(() => _saving = false);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('تعذر حفظ شكل السبحة'),
                            ),
                          );
                        }
                      },
                child: const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('حفظ'),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
