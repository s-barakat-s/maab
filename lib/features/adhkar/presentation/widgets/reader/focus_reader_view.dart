part of '../../screens/wird_reader_screen.dart';

enum _FocusAction { audio, restart, undo, repeat, list, reading, haptic }

class _FocusOptions extends StatelessWidget {
  const _FocusOptions({
    required this.canUndo,
    required this.reviewing,
    required this.haptic,
    required this.color,
    required this.onColor,
  });
  final bool canUndo, reviewing, haptic;
  final TasbeehBeadStyle color;
  final ValueChanged<TasbeehBeadStyle> onColor;

  @override
  Widget build(BuildContext context) {
    Widget action(
      _FocusAction value,
      IconData icon,
      String label, {
      bool enabled = true,
    }) => ListTile(
      leading: Icon(icon),
      title: Text(label),
      enabled: enabled,
      onTap: enabled ? () => Navigator.pop(context, value) : null,
    );
    return SafeArea(
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              action(_FocusAction.audio, Icons.volume_up_outlined, 'الاستماع'),
              action(_FocusAction.restart, Icons.replay, 'إعادة الورد'),
              action(
                _FocusAction.undo,
                Icons.undo,
                'تراجع خطوة',
                enabled: canUndo,
              ),
              if (reviewing)
                action(_FocusAction.repeat, Icons.replay, 'إعادة هذا الذكر'),
              action(
                _FocusAction.list,
                Icons.list_rounded,
                WirdReaderMode.list.label,
              ),
              action(
                _FocusAction.reading,
                Icons.menu_book_outlined,
                WirdReaderMode.reading.label,
              ),
              SwitchListTile(
                secondary: const Icon(Icons.vibration),
                title: const Text('الاهتزاز'),
                value: haptic,
                onChanged: (_) => Navigator.pop(context, _FocusAction.haptic),
              ),
              const Divider(),
              const Text('لون الحبات'),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  for (final style in TasbeehBeadStyle.values)
                    IconButton(
                      tooltip: style.label,
                      isSelected: style == color,
                      style: IconButton.styleFrom(
                        side: BorderSide(
                          color: style == color
                              ? context.appColors.primary
                              : Colors.transparent,
                        ),
                      ),
                      onPressed: () => onColor(style),
                      icon: TasbeehBeadSwatch(style, size: 31),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
