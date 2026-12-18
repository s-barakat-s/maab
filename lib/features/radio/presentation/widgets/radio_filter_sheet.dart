import 'package:flutter/material.dart';
import 'package:tasbeh/features/radio/domain/radio_category.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';

class RadioFilterSelection {
  const RadioFilterSelection({
    this.category,
    this.reciterCode,
    this.riwayahCode,
  });

  final RadioCategory? category;
  final String? reciterCode;
  final String? riwayahCode;

  bool get isEmpty =>
      category == null && reciterCode == null && riwayahCode == null;
}

Future<RadioFilterSelection?> showRadioFilterSheet({
  required BuildContext context,
  required List<RadioStation> stations,
  required RadioFilterSelection initial,
}) => showModalBottomSheet<RadioFilterSelection>(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  builder: (_) => _RadioFilterSheet(stations: stations, initial: initial),
);

class _RadioFilterSheet extends StatefulWidget {
  const _RadioFilterSheet({required this.stations, required this.initial});

  final List<RadioStation> stations;
  final RadioFilterSelection initial;

  @override
  State<_RadioFilterSheet> createState() => _RadioFilterSheetState();
}

class _RadioFilterSheetState extends State<_RadioFilterSheet> {
  late RadioCategory? _category = widget.initial.category;
  late String? _reciterCode = widget.initial.reciterCode;
  late String? _riwayahCode = widget.initial.riwayahCode;

  @override
  Widget build(BuildContext context) {
    final categories = {
      for (final station in widget.stations) station.category,
    }.where((category) => category != RadioCategory.unclassified).toList();
    final reciters = <String, String>{};
    final riwayahs = <String, String>{};
    for (final station in widget.stations) {
      final reciterCode = station.reciterCode;
      final reciterName = station.reciterName;
      if (reciterCode != null &&
          reciterCode.isNotEmpty &&
          reciterName != null &&
          reciterName.isNotEmpty) {
        reciters.putIfAbsent(reciterCode, () => reciterName);
      }
      final riwayahCode = station.riwayahCode;
      final riwayahName = station.riwayahName;
      if (riwayahCode != null &&
          riwayahCode.isNotEmpty &&
          riwayahName != null &&
          riwayahName.isNotEmpty) {
        riwayahs.putIfAbsent(riwayahCode, () => riwayahName);
      }
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        18,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'تصفية الإذاعات',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 18),
          DropdownButtonFormField<RadioCategory?>(
            initialValue: _category,
            decoration: const InputDecoration(labelText: 'القسم'),
            items: [
              const DropdownMenuItem(value: null, child: Text('كل الأقسام')),
              for (final category in categories)
                DropdownMenuItem(
                  value: category,
                  child: Text(category.arabicLabel),
                ),
            ],
            onChanged: (value) => setState(() => _category = value),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            initialValue: _reciterCode,
            decoration: const InputDecoration(labelText: 'القارئ'),
            items: [
              const DropdownMenuItem(value: null, child: Text('كل القراء')),
              for (final entry in reciters.entries)
                DropdownMenuItem(value: entry.key, child: Text(entry.value)),
            ],
            onChanged: (value) => setState(() => _reciterCode = value),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            initialValue: _riwayahCode,
            decoration: const InputDecoration(labelText: 'الرواية'),
            items: [
              const DropdownMenuItem(value: null, child: Text('كل الروايات')),
              for (final entry in riwayahs.entries)
                DropdownMenuItem(value: entry.key, child: Text(entry.value)),
            ],
            onChanged: (value) => setState(() => _riwayahCode = value),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () =>
                      Navigator.pop(context, const RadioFilterSelection()),
                  child: const Text('إعادة الضبط'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.pop(
                    context,
                    RadioFilterSelection(
                      category: _category,
                      reciterCode: _reciterCode,
                      riwayahCode: _riwayahCode,
                    ),
                  ),
                  child: const Text('تطبيق'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
