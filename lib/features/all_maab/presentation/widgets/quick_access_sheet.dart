import 'package:flutter/material.dart';
import 'package:tasbeh/features/all_maab/presentation/all_maab_style.dart';

/// Long press on a card: put it on the home page, or take it off.
/// Completes with true when the user chose to.
Future<bool> showQuickAccessSheet(
  BuildContext context, {
  required String name,
  required bool pinned,
}) async {
  final style = AllMaabStyle.of(context);
  final chosen = await showModalBottomSheet<bool>(
    context: context,
    useSafeArea: true,
    backgroundColor: style.sheet,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
    ),
    builder: (context) => Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(name, style: AllMaabStyle.serif(24, style.text)),
              const SizedBox(height: 18),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                  shape: const StadiumBorder(),
                  backgroundColor: style.action.first,
                  foregroundColor: style.onAction,
                  textStyle: AllMaabStyle.sans(
                    15.5,
                    style.onAction,
                  ).copyWith(fontWeight: FontWeight.w700),
                ),
                onPressed: () => Navigator.pop(context, true),
                child: Text(
                  pinned ? 'إزالة من الوصول السريع' : 'إضافة إلى الوصول السريع',
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  return chosen ?? false;
}
