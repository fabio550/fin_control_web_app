import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/analytics_providers.dart';
import '../../../domain/analytics_models.dart';
import '../../../domain/money.dart';
import '../../theme/app_icons.dart';
import 'chart_empty_state.dart';
import 'chart_legend.dart';
import 'dashboard_shared.dart';
import 'financial_bar_chart.dart';
import 'financial_chart_card.dart';
import 'financial_kpi_card.dart';
import 'financial_line_chart.dart';

/// Aba Patrimônio (§8) — ativos × passivos × patrimônio líquido, composições
/// e variação patrimonial.
class NetWorthSection extends ConsumerWidget {
  const NetWorthSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(netWorthSummaryProvider);
    final evolution = ref.watch(netWorthEvolutionProvider);
    final variation = ref.watch(netWorthVariationProvider);
    final assets = ref.watch(assetCompositionProvider);
    final liabilities = ref.watch(liabilityCompositionProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _kpiRow(summary),
        const SizedBox(height: 24),
        _evolutionCard(evolution),
        const SizedBox(height: 24),
        _compositionRow(assets, liabilities),
        const SizedBox(height: 24),
        _variationCard(variation),
      ],
    );
  }

  // ---------------- KPIs (§8.1) ----------------

  Widget _kpiRow(AsyncValue<NetWorthSummary> summary) {
    final data = summary.value;
    return FinancialKpiRow(
      children: [
        FinancialKpiCard(
          title: 'Ativos totais',
          icon: PhosphorIconsDuotone.trendUp,
          value: _money(summary, (d) => d.totalAssetsCents),
        ),
        FinancialKpiCard(
          title: 'Passivos totais',
          icon: PhosphorIconsDuotone.creditCard,
          value: _money(summary, (d) => d.totalLiabilitiesCents),
          valueColor: data == null || data.totalLiabilitiesCents == 0
              ? null
              : negativeColor,
        ),
        FinancialKpiCard(
          title: 'Patrimônio líquido',
          icon: PhosphorIconsDuotone.piggyBank,
          value: _money(summary, (d) => d.netWorthCents),
          valueColor: data == null
              ? null
              : (data.netWorthCents < 0
                  ? negativeColor
                  : (data.netWorthCents > 0 ? positiveColor : null)),
        ),
        FinancialKpiCard(
          title: 'Relação passivos/ativos',
          icon: PhosphorIconsDuotone.coins,
          value: summary.when(
            data: (d) => d.liabilitiesToAssetsPercent == null
                ? 'não calculável'
                : '${d.liabilitiesToAssetsPercent!.toStringAsFixed(1)}%',
            loading: () => '…',
            error: (_, __) => '—',
          ),
          footnotes: data != null && data.netWorthVariationCents != null
              ? [
                  'Variação do PL (mês): ${formatMoney('${data.netWorthVariationCents}')}',
                ]
              : const [],
        ),
        if (summary.hasError) _errorCard('Erro ao carregar indicadores'),
      ],
    );
  }

  // ---------------- §8.2 Evolução patrimonial ----------------

  Widget _evolutionCard(AsyncValue<NetWorthEvolution> evolution) {
    return SeriesToggleChartCard(
      title: 'Evolução patrimonial',
      description: 'Ativos, passivos e patrimônio líquido (posição no fechamento)',
      height: 280,
      legendItems: const [
        ChartLegendItem(label: 'Ativos', color: positiveColor),
        ChartLegendItem(label: 'Passivos', color: negativeColor),
        ChartLegendItem(label: 'Patrimônio líquido', color: DashboardColors.info),
      ],
      chartBuilder: (visible) => evolution.when(
        data: (data) => data.series.isEmpty
            ? const ChartEmptyState(
                title: 'Sem dados',
                message: 'Sem posição patrimonial para o período.',
              )
            : FinancialLineChart(
                xLabels: [
                  for (final p in data.series)
                    formatPeriodLabel(p.period, data.granularity),
                ],
                series: [
                  FinancialLineSeries(
                    label: 'Ativos',
                    color: positiveColor,
                    visible: visible[0],
                    valuesCents: [
                      for (final p in data.series) p.assetsCents ?? 0,
                    ],
                  ),
                  FinancialLineSeries(
                    label: 'Passivos',
                    color: negativeColor,
                    visible: visible[1],
                    valuesCents: [
                      for (final p in data.series) p.liabilitiesCents ?? 0,
                    ],
                  ),
                  FinancialLineSeries(
                    label: 'Patrimônio líquido',
                    color: DashboardColors.info,
                    visible: visible[2],
                    valuesCents: [
                      for (final p in data.series) p.netWorthCents ?? 0,
                    ],
                  ),
                ],
                showZeroLine: true,
              ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const ChartEmptyState(
          title: 'Erro ao carregar',
          message: 'Não foi possível consultar a evolução patrimonial.',
          icon: Icons.error_outline,
        ),
      ),
    );
  }

  // ---------------- §8.3 / §8.4 Composições ----------------

  Widget _compositionRow(
    AsyncValue<List<AssetCompositionItem>> assets,
    AsyncValue<List<AssetCompositionItem>> liabilities,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;
        final assetsCard = _compositionCard(
          'Composição dos ativos',
          'Participação por classe patrimonial (posição atual)',
          assets,
          positiveColor,
        );
        final liabilitiesCard = _compositionCard(
          'Distribuição das obrigações',
          'Saldo devedor por tipo de dívida (posição atual)',
          liabilities,
          negativeColor,
        );
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: assetsCard),
              const SizedBox(width: 16),
              Expanded(child: liabilitiesCard),
            ],
          );
        }
        return Column(
          children: [
            assetsCard,
            const SizedBox(height: 24),
            liabilitiesCard,
          ],
        );
      },
    );
  }

  Widget _compositionCard(
    String title,
    String description,
    AsyncValue<List<AssetCompositionItem>> items,
    Color barColor,
  ) {
    return FinancialChartCard(
      title: title,
      description: description,
      height: 240,
      child: items.when(
        data: (data) => data.isEmpty
            ? const ChartEmptyState(
                title: 'Sem dados',
                message: 'Nenhuma classe patrimonial cadastrada.',
              )
            : _bars(data, barColor),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const ChartEmptyState(
          title: 'Erro ao carregar',
          message: 'Não foi possível consultar a composição.',
          icon: Icons.error_outline,
        ),
      ),
    );
  }

  Widget _bars(List<AssetCompositionItem> items, Color barColor) {
    final total = items.fold<int>(0, (sum, i) => sum + i.valueCents);
    return FinancialBarChart(
      items: [
        for (final item in items)
          (
            item.label,
            item.valueCents,
            total == 0 ? 0.0 : item.valueCents * 100.0 / total,
          ),
      ],
    );
  }

  // ---------------- §8.5 Variação do patrimônio líquido ----------------

  Widget _variationCard(AsyncValue<NetWorthVariation> variation) {
    return FinancialChartCard(
      title: 'Variação mensal do patrimônio líquido',
      description: 'Diferença entre o fechamento atual e o fechamento anterior',
      height: 260,
      child: variation.when(
        data: (data) => data.series.isEmpty
            ? const ChartEmptyState(
                title: 'Sem dados',
                message: 'Sem variação patrimonial para o período.',
              )
            : _DivergingColumns(
                xLabels: [
                  for (final p in data.series)
                    formatPeriodLabel(p.period, data.granularity),
                ],
                valuesCents: [
                  for (final p in data.series) p.variationCents ?? 0,
                ],
              ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const ChartEmptyState(
          title: 'Erro ao carregar',
          message: 'Não foi possível consultar a variação patrimonial.',
          icon: Icons.error_outline,
        ),
      ),
    );
  }

  Widget _errorCard(String message) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        message,
        style: const TextStyle(color: negativeColor, fontSize: 13),
      ),
    );
  }

  String _money(AsyncValue<NetWorthSummary> summary, int Function(NetWorthSummary) select) {
    return summary.when(
      data: (d) => formatMoney('${select(d)}'),
      loading: () => '…',
      error: (_, __) => '—',
    );
  }
}

/// Colunas divergentes simples (§8.5): positivas (verde) e negativas (vermelha).
class _DivergingColumns extends StatelessWidget {
  const _DivergingColumns({required this.xLabels, required this.valuesCents});

  final List<String> xLabels;
  final List<int> valuesCents;

  @override
  Widget build(BuildContext context) {
    if (xLabels.isEmpty) return const SizedBox.shrink();
    final maxAbs = valuesCents.fold<int>(0, (m, v) => v.abs() > m ? v.abs() : m);
    return Column(
      children: [
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < xLabels.length; i++)
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (valuesCents[i] >= 0)
                        _bar(valuesCents[i], maxAbs, positiveColor, context)
                      else ...[
                        _bar(-valuesCents[i], maxAbs, negativeColor, context),
                      ],
                      const SizedBox(height: 4),
                      Flexible(
                        child: Text(
                          xLabels[i],
                          style: const TextStyle(fontSize: 10),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            _dot(positiveColor),
            const SizedBox(width: 4),
            const Text('Aumento', style: TextStyle(fontSize: 11)),
            const SizedBox(width: 12),
            _dot(negativeColor),
            const SizedBox(width: 4),
            const Text('Redução', style: TextStyle(fontSize: 11)),
          ],
        ),
      ],
    );
  }

  Widget _bar(int absValue, int maxAbs, Color color, BuildContext context) {
    final fraction = maxAbs == 0 ? 0.0 : absValue / maxAbs;
    return Container(
      height: 90 * fraction,
      width: 16,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }

  Widget _dot(Color color) => Container(
    width: 10,
    height: 10,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}
