import 'package:flutter/material.dart';

import '../../theme/app_icons.dart';

/// Keeps the heading and actions visible while long forms scroll.
class FinanceFormDialog extends StatelessWidget {
  const FinanceFormDialog({
    super.key,
    required this.title,
    required this.description,
    required this.icon,
    required this.child,
    required this.actions,
    this.maxWidth = 640,
    this.page = false,
  });

  final String title;
  final String description;
  final Object icon;
  final Widget child;
  final List<Widget> actions;
  final double maxWidth;
  final bool page;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (page) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Voltar',
            onPressed: () => Navigator.maybePop(context),
            icon: const PhosphorIcon(PhosphorIconsRegular.arrowLeft),
          ),
          title: Text(title),
          actions: actions,
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (description.isNotEmpty) ...[
                  Text(description, style: theme.textTheme.bodySmall),
                  const SizedBox(height: 16),
                ],
                child,
              ]),
            ),
          ),
        ),
      );
    }
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(24),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: PhosphorIcon(icon, color: colors.onPrimaryContainer),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: theme.textTheme.titleLarge),
                        if (description.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(description, style: theme.textTheme.bodySmall),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Theme(
                  data: theme.copyWith(
                    inputDecorationTheme: theme.inputDecorationTheme.copyWith(
                      filled: true,
                      fillColor: colors.surfaceContainerLowest,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      helperMaxLines: 2,
                      errorMaxLines: 3,
                    ),
                  ),
                  child: child,
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 12,
                runSpacing: 8,
                children: actions,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
