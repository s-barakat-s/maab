import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';

class RadioScreenShell extends StatelessWidget {
  const RadioScreenShell({
    required this.title,
    required this.body,
    this.subtitle,
    this.actions = const [],
    this.showBack = true,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget body;
  final List<Widget> actions;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        automaticallyImplyLeading: false,
        toolbarHeight: subtitle == null ? 66 : 76,
        titleSpacing: 20,
        title: Row(
          children: [
            if (showBack) ...[
              IconButton.outlined(
                tooltip: 'رجوع',
                onPressed: () => Navigator.maybePop(context),
                icon: const Icon(Icons.arrow_forward_rounded),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppFonts.display,
                      color: colors.textPrimary,
                      fontSize: 25,
                      height: 1.05,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (subtitle case final value?) ...[
                    const SizedBox(height: 3),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        actions: actions,
      ),
      body: SafeArea(top: false, child: body),
    );
  }
}
