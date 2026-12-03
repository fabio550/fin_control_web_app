import 'package:flutter/material.dart';

/// Cabeçalho do dashboard: título, subtítulo e rótulo de cobertura (§3.1).
///
/// Os filtros essenciais (período e regime) e avançados ficam no componente
/// `DashboardFilters` (§4.4), abaixo do cabeçalho.
class DashboardHeader extends StatelessWidget {
  const DashboardHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.coverageLabel,
  });

  final String title;
  final String subtitle;
  final String? coverageLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(subtitle, style: theme.textTheme.bodyMedium),
        if (coverageLabel != null && coverageLabel!.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            coverageLabel!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.disabledColor,
            ),
          ),
        ],
      ],
    );
  }
}
