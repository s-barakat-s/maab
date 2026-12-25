import 'package:flutter/material.dart';
import 'package:tasbeh/features/all_maab/presentation/all_maab_style.dart';
import 'package:tasbeh/features/all_maab/presentation/widgets/pressable.dart';
import 'package:tasbeh/shared/widgets/rafiqi_svg_icon.dart';

/// Back, title and search. The search field takes the title's place.
class AllMaabHeader extends StatelessWidget {
  const AllMaabHeader({
    required this.searching,
    required this.controller,
    required this.onBack,
    required this.onSearch,
    required this.onClose,
    super.key,
  });

  final bool searching;
  final TextEditingController controller;
  final VoidCallback onBack, onSearch, onClose;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 220),
    switchInCurve: Curves.easeOut,
    switchOutCurve: Curves.easeIn,
    child: searching
        ? _SearchField(
            key: const ValueKey('search'),
            controller: controller,
            onClose: onClose,
          )
        : Row(
            key: const ValueKey('title'),
            children: [
              _RoundButton(
                icon: 'assets/icons/svg/all_maab_chevron.svg',
                label: 'رجوع',
                onTap: onBack,
              ),
              Expanded(
                child: Text(
                  'كل مآب',
                  textAlign: TextAlign.center,
                  style: AllMaabStyle.serif(21, AllMaabStyle.of(context).text),
                ),
              ),
              _RoundButton(
                icon: 'assets/icons/svg/all_maab_search.svg',
                label: 'بحث',
                onTap: onSearch,
              ),
            ],
          ),
  );
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final String icon, label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = AllMaabStyle.of(context);
    return Pressable(
      label: label,
      onTap: onTap,
      child: Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: style.fill),
        child: RafiqiSvgIcon(icon, size: 20, color: style.text),
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.onClose,
    super.key,
  });

  final TextEditingController controller;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final style = AllMaabStyle.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsetsDirectional.only(start: 16),
      decoration: BoxDecoration(
        color: style.fill,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          RafiqiSvgIcon(
            'assets/icons/svg/all_maab_search.svg',
            size: 20,
            color: style.muted,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              autofocus: true,
              textInputAction: TextInputAction.search,
              cursorColor: style.accent,
              style: AllMaabStyle.sans(15, style.text),
              decoration: InputDecoration(
                isCollapsed: true,
                filled: false,
                // The app theme outlines fields; this one is already a pill.
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintText: 'إلى أين؟',
                hintStyle: AllMaabStyle.sans(15, style.muted),
              ),
            ),
          ),
          Pressable(
            label: 'إغلاق البحث',
            onTap: onClose,
            child: SizedBox.square(
              dimension: 48,
              child: Center(
                child: RafiqiSvgIcon(
                  'assets/icons/svg/all_maab_close.svg',
                  size: 18,
                  color: style.text,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
