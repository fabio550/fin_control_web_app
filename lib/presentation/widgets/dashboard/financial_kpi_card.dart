import 'package:flutter/material.dart';

import '../../../domain/analytics_models.dart';
import '../../theme/app_icons.dart';
import 'chart_empty_state.dart';
import 'dashboard_shared.dart';

/// Card de indicador financeiro (KPI) do dashboard (§3.3).
///
/// Distingue posição de fluxo: a posição usa o rótulo "Posição em
/// dd/mm/aaaa" e nunca recebe variação percentual (§5.2).
class FinancialKpiCard extends StatelessWidget {
  const FinancialKpiCard({
    super.key,
    required this.title,
    required this.icon,
    required this.value,
    this.valueColor,
    this.footnotes = const [],
    this.coverage,
    this.rateLabel,
    this.ratePercent,
  });

  final String title;
  final Object icon;
  final String value;
  final Color? valueColor;
  final List<String> footnotes;
  final CoverageInfo? coverage;
  final String? rateLabel;
  final double? ratePercent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                PhosphorIcon(icon, size: 20, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: valueColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (rateLabel != null) ...[
              const SizedBox(height: 8),
              Text(
                ratePercent == null
                    ? '$rateLabel: não calculável'
                    : '$rateLabel: ${ratePercent!.toStringAsFixed(1)}%',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: ratePercent == null
                      ? theme.disabledColor
                      : (ratePercent! < 0 ? negativeColor : positiveColor),
                ),
              ),
            ],
            if (footnotes.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (final note in footnotes)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    note,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.disabledColor,
                    ),
                  ),
                ),
            ],
            if (coverage != null) ...[
              const SizedBox(height: 8),
              CoverageBadge(coverage: coverage!),
            ],
          ],
        ),
      ),
    );
  }
}

/// Linha responsiva de KPIs (§3.1): distribui os cards em 1–4 colunas conforme
/// a largura disponível, em vez de largura fixa (desktop 12 colunas → 4 KPIs de
/// 3 colunas; mobile 1–2 colunas).
class FinancialKpiRow extends StatelessWidget {
  const FinancialKpiRow({
    super.key,
    required this.children,
    this.spacing = 16,
  });

  final List<Widget> children;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= 1200
            ? 4
            : width >= 900
                ? 3
                : width >= 560
                    ? 2
                    : 1;
        final cardWidth = (width - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final child in children)
              SizedBox(width: cardWidth, child: child),
          ],
        );
      },
    );
  }
}
