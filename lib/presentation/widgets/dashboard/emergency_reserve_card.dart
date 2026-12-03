import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/analytics_providers.dart';
import '../../../domain/analytics_models.dart';
import '../../../domain/money.dart';
import '../../theme/app_icons.dart';
import 'chart_empty_state.dart';
import 'financial_chart_card.dart';

/// Card de cobertura da reserva de emergência (§5.2).
///
/// Mostra a reserva explicitamente designada (ou os ativos líquidos
/// elegíveis como fallback), duas bases de despesa de referência (gastos
/// essenciais e padrão de consumo), horizontes configuráveis (6/12 meses) e a
/// métrica em meses quando a despesa de referência é positiva.
class EmergencyReserveCard extends ConsumerWidget {
  const EmergencyReserveCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reserve = ref.watch(emergencyReserveProvider);
    final horizon = ref.watch(reserveHorizonProvider);

    return FinancialChartCard(
      title: 'Reserva de emergência',
      description: 'Cobertura da reserva designada sobre as despesas de referência',
      height: 220,
      trailing: SegmentedButton<int>(
        segments: const [
          ButtonSegment(value: 6, label: Text('6m')),
          ButtonSegment(value: 12, label: Text('12m')),
        ],
        selected: {horizon},
        onSelectionChanged: (selection) =>
            ref.read(reserveHorizonProvider.notifier).set(selection.first),
        showSelectedIcon: false,
        style: const ButtonStyle(visualDensity: VisualDensity.compact),
      ),
      child: reserve.when(
        data: (data) => _content(context, data),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const ChartEmptyState(
          title: 'Erro ao carregar',
          message: 'Não foi possível consultar a reserva.',
          icon: Icons.error_outline,
        ),
      ),
    );
  }

  Widget _content(BuildContext context, EmergencyReserve data) {
    final sourceLabel = data.reserveSource == 'designada'
        ? 'reserva designada'
        : 'ativos líquidos elegíveis';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PhosphorIcon(
              PhosphorIconsDuotone.piggyBank,
              size: 24,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    formatMoney('${data.reserveCents}'),
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sourceLabel,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).disabledColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        for (final reference in data.references)
          _referenceRow(context, reference),
      ],
    );
  }

  Widget _referenceRow(BuildContext context, ReserveReference reference) {
    final months = reference.coverageMonths;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              reference.label,
              style: const TextStyle(fontSize: 13),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            reference.monthlyCents == null
                ? 'referência indisponível'
                : '${formatMoney('${reference.monthlyCents}')}/mês',
            style: const TextStyle(fontSize: 12),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 96,
            child: Text(
              months == null
                  ? 'não calculável'
                  : '${months.toStringAsFixed(1)} meses',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: months == null
                    ? Theme.of(context).disabledColor
                    : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
