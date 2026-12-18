import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';

class RadioSearchBar extends StatelessWidget {
  const RadioSearchBar({
    this.controller,
    this.onTap,
    this.onFilter,
    this.autofocus = false,
    super.key,
  });

  final TextEditingController? controller;
  final VoidCallback? onTap;
  final VoidCallback? onFilter;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceElevated.withValues(alpha: .96),
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: colors.outline.withValues(alpha: .64)),
      ),
      child: TextField(
        controller: controller,
        readOnly: controller == null,
        autofocus: autofocus,
        onTap: onTap,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'ابحث عن إذاعة أو قارئ أو رواية',
          prefixIcon: Icon(Icons.search_rounded, color: colors.primary),
          suffixIcon: onFilter == null
              ? controller?.text.isNotEmpty == true
                    ? IconButton(
                        tooltip: 'مسح البحث',
                        onPressed: controller!.clear,
                        icon: const Icon(Icons.close_rounded),
                      )
                    : null
              : IconButton(
                  tooltip: 'تصفية النتائج',
                  onPressed: onFilter,
                  icon: const Icon(Icons.tune_rounded),
                ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 16,
          ),
        ),
      ),
    );
  }
}
