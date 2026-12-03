import 'package:flutter/material.dart';

import '../../../domain/analytics_models.dart';
import 'dashboard_shared.dart';

/// Selo do estado de cobertura/erro de uma métrica (§11.4, §12.7).
class CoverageBadge extends StatelessWidget {
  const CoverageBadge({super.key, required this.coverage});

  final CoverageInfo coverage;

  @override
  Widget build(BuildContext context) {
    final color = switch (coverage.state) {
      CoverageState.comDados => neutralColor,
      CoverageState.zeroConfirmado => neutralColor,
      CoverageState.semInformacao => DashboardColors.alertStrong,
      CoverageState.parcial => Colors.orange.shade800,
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(coverageIcon(coverage.state), size: 14, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            coverageLabel(coverage.state),
            style: TextStyle(fontSize: 11, color: color),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

/// Estado vazio/erro de um gráfico ou card, sem renderizar dados fictícios
/// (§11.4): distingue erro, sem informação, zero confirmado e ausência.
class ChartEmptyState extends StatelessWidget {
  const ChartEmptyState({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.insights_outlined,
  });

  final String title;
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: Theme.of(context).disabledColor),
            const SizedBox(height: 12),
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).disabledColor,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// Mensagem orientativa conforme o estado de cobertura (§11.4).
String coverageEmptyMessage(CoverageState state) => switch (state) {
  CoverageState.semInformacao =>
    'Não há informações neste período. Cadastre ou importe lançamentos para começar.',
  CoverageState.zeroConfirmado =>
    'Nenhum lançamento neste período (zero confirmado).',
  CoverageState.parcial =>
    'Alguns lançamentos podem estar fora da cobertura. Revise as contas envolvidas.',
  CoverageState.comDados => 'Sem dados para exibir.',
};
