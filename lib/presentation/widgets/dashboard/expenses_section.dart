import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/analytics_providers.dart';
import '../../../application/finance_store.dart';
import '../../../domain/analytics_models.dart';
import '../../../domain/money.dart';
import '../../theme/app_icons.dart';
import 'chart_empty_state.dart';
import 'chart_legend.dart';
import 'dashboard_shared.dart';
import 'financial_bar_chart.dart';
import 'financial_chart_card.dart';
import 'financial_combined_chart.dart';
import 'financial_kpi_card.dart';
import 'financial_line_chart.dart';
import 'outliers_section.dart';

/// Cores consistentes por série de categoria (§7.3) — paleta canônica central.
Color _categoryColor(int index) => DashboardColors.category(index);

/// Aba Despesas (§7) — concentração por categoria, evolução, composição
/// (absoluto/100%), orçado × realizado, ranking de estabelecimentos e despesas
/// atípicas (§19.1, Fase 7).
class ExpensesSection extends ConsumerStatefulWidget {
  const ExpensesSection({super.key, this.store});

  final FinanceStore? store;

  @override
  ConsumerState<ExpensesSection> createState() => _ExpensesSectionState();
}

class _ExpensesSectionState extends ConsumerState<ExpensesSection> {
  bool _percentMode = false;

  @override
  Widget build(BuildContext context) {
    final query = ref.watch(flowQueryProvider);
    final composition = ref.watch(expenseCompositionProvider(query));
    final nature = ref.watch(expenseByNatureProvider(query));
    final budget = ref.watch(budgetVsActualProvider(query));
    final counterparties = ref.watch(expenseByCounterpartyProvider(query));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _kpiRow(composition, nature),
        const SizedBox(height: 24),
        _categoryRankingCard(composition),
        const SizedBox(height: 24),
        _evolutionCard(composition),
        const SizedBox(height: 24),
        _compositionCard(composition),
        const SizedBox(height: 24),
        _budgetCard(budget),
        const SizedBox(height: 24),
        _counterpartyCard(counterparties),
        const SizedBox(height: 24),
        OutliersSection(store: widget.store),
      ],
    );
  }

  // ---------------- KPIs (§7.1) ----------------

  Widget _kpiRow(
    AsyncValue<CategoryComposition> composition,
    AsyncValue<ExpenseNature> nature,
  ) {
    final comp = composition.value;
    final nat = nature.value;
    final totalExpense =
        comp == null ? null : comp.series.fold<int>(0, (s, p) => s + p.totalCents);
    final monthCount = comp == null || comp.series.isEmpty
        ? 0
        : comp.series.length;
    final topCategory = comp == null || comp.categories.isEmpty
        ? null
        : comp.categories.first.categoryName;
    final fixedTotal =
        nat == null ? null : nat.series.fold<int>(0, (s, p) => s + p.fixedCents);
    final variableTotal =
        nat == null ? null : nat.series.fold<int>(0, (s, p) => s + p.variableCents);
    final fixedPercent = fixedTotal != null &&
            variableTotal != null &&
            (fixedTotal + variableTotal) > 0
        ? (fixedTotal * 100 / (fixedTotal + variableTotal)).toStringAsFixed(1)
        : null;

    return FinancialKpiRow(
      children: [
        FinancialKpiCard(
          title: 'Total de despesas',
          icon: PhosphorIconsDuotone.arrowUpRight,
          value: totalExpense == null ? '…' : formatMoney('$totalExpense'),
          valueColor: expenseColor,
        ),
        FinancialKpiCard(
          title: 'Média mensal',
          icon: PhosphorIconsDuotone.calendarBlank,
          value: totalExpense == null || monthCount == 0
              ? '…'
              : formatMoney('${(totalExpense / monthCount).round()}'),
        ),
        FinancialKpiCard(
          title: 'Maior categoria',
          icon: PhosphorIconsDuotone.shapes,
          value: topCategory ?? '—',
        ),
        FinancialKpiCard(
          title: 'Despesas fixas',
          icon: PhosphorIconsDuotone.calendarDots,
          value: fixedPercent == null ? '—' : '$fixedPercent%',
        ),
      ],
    );
  }

  // ---------------- §7.2 Ranking por categoria ----------------

  Widget _categoryRankingCard(AsyncValue<CategoryComposition> composition) {
    return FinancialChartCard(
      title: 'Despesas por categoria',
      description: 'Ranking por valor no período selecionado',
      height: 320,
      child: composition.when(
        data: (data) => data.categories.isEmpty
            ? const ChartEmptyState(
                title: 'Sem despesas',
                message: 'Importe lançamentos para ver o ranking.',
              )
            : FinancialBarChart(
                items: [
                  for (final c in data.categories.take(10))
                    (
                      c.categoryName,
                      c.totalCents,
                      _percentOf(c.totalCents, data),
                    ),
                ],
              ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const ChartEmptyState(
          title: 'Erro ao carregar',
          message: 'Não foi possível consultar as categorias.',
          icon: Icons.error_outline,
        ),
      ),
    );
  }

  double _percentOf(int cents, CategoryComposition data) {
    final total = data.series.fold<int>(0, (s, p) => s + p.totalCents);
    if (total == 0) return 0;
    return cents * 100.0 / total;
  }

  // ---------------- §7.3 Evolução por categoria ----------------

  Widget _evolutionCard(AsyncValue<CategoryComposition> composition) {
    return FinancialChartCard(
      title: 'Evolução das despesas por categoria',
      description: 'Top 5 categorias ao longo do período',
      height: 300,
      child: composition.when(
        data: (data) {
          if (data.series.isEmpty || data.categories.isEmpty) {
            return const ChartEmptyState(
              title: 'Sem dados',
              message: 'Sem despesas no período.',
            );
          }
          final top = data.categories.take(5).toList();
          return FinancialLineChart(
            xLabels: [
              for (final p in data.series)
                formatPeriodLabel(p.period, data.granularity),
            ],
            series: [
              for (var i = 0; i < top.length; i++)
                FinancialLineSeries(
                  label: top[i].categoryName,
                  color: _categoryColor(i),
                  valuesCents: [
                    for (final p in data.series)
                      _categoryValue(p, top[i].categoryName),
                  ],
                ),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const ChartEmptyState(
          title: 'Erro ao carregar',
          message: 'Não foi possível consultar a evolução.',
          icon: Icons.error_outline,
        ),
      ),
    );
  }

  int _categoryValue(CompositionPoint point, String categoryName) {
    for (final item in point.items) {
      if (item.categoryName == categoryName) return item.totalCents;
    }
    return 0;
  }

  // ---------------- §7.4 Composição (absoluto/100%) ----------------

  Widget _compositionCard(AsyncValue<CategoryComposition> composition) {
    return FinancialChartCard(
      title: 'Composição das despesas por categoria',
      description: 'Um gráfico, dois modos: absoluto (R\$) ou participação (100%)',
      height: 340,
      trailing: SegmentedButton<bool>(
        segments: const [
          ButtonSegment(value: false, label: Text('R\$')),
          ButtonSegment(value: true, label: Text('100%')),
        ],
        selected: {_percentMode},
        onSelectionChanged: (selection) =>
            setState(() => _percentMode = selection.first),
      ),
      child: composition.when(
        data: (data) => data.series.isEmpty
            ? const ChartEmptyState(
                title: 'Sem dados',
                message: 'Sem despesas no período.',
              )
            : _stackedComposition(data),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const ChartEmptyState(
          title: 'Erro ao carregar',
          message: 'Não foi possível consultar a composição.',
          icon: Icons.error_outline,
        ),
      ),
    );
  }

  Widget _stackedComposition(CategoryComposition data) {
    final top = data.categories.take(8).toList();
    return ListView.separated(
      itemCount: data.series.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final point = data.series[index];
        final total = point.totalCents;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 72,
                  child: Text(
                    formatPeriodLabel(point.period, data.granularity),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: SizedBox(
                      height: 18,
                      child: Row(
                        children: [
                          for (var i = 0; i < top.length; i++)
                            _segment(point, top[i].categoryName, i, total),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 84,
                  child: Text(
                    _percentMode
                        ? '100%'
                        : formatMoney('$total'),
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _segment(CompositionPoint point, String categoryName, int index,
      int total) {
    final value = _categoryValue(point, categoryName);
    if (_percentMode) {
      final fraction = total == 0 ? 0.0 : value / total;
      if (fraction <= 0) return const SizedBox.shrink();
      return Expanded(
        flex: (fraction * 1000).round().clamp(1, 100000),
        child: ColoredBox(color: _categoryColor(index)),
      );
    }
    // Modo absoluto: largura proporcional ao maior total do período.
    if (value <= 0) return const SizedBox.shrink();
    return Expanded(
      flex: value.clamp(1, 100000000),
      child: ColoredBox(color: _categoryColor(index)),
    );
  }

  // ---------------- §7.5 Orçado × realizado ----------------

  Widget _budgetCard(AsyncValue<List<BudgetVsActual>> budget) {
    return SeriesToggleChartCard(
      title: 'Orçado × realizado',
      description: 'Acompanhamento do orçamento por categoria',
      height: 320,
      legendItems: const [
        ChartLegendItem(label: 'Orçado', color: DashboardColors.info),
        ChartLegendItem(label: 'Realizado', color: expenseColor),
      ],
      chartBuilder: (visible) => budget.when(
        data: (data) {
          if (data.isEmpty) {
            return const ChartEmptyState(
              title: 'Sem orçamentos',
              message: 'Cadastre orçamentos para acompanhar o realizado.',
            );
          }
          return Column(
            children: [
              Expanded(
                child: FinancialCombinedChart(
                  xLabels: [for (final b in data) b.categoryName],
                  bars: [
                    FinancialBarSeries(
                      label: 'Orçado',
                      color: DashboardColors.info,
                      visible: visible[0],
                      valuesCents: [for (final b in data) b.limitCents],
                    ),
                    FinancialBarSeries(
                      label: 'Realizado',
                      color: expenseColor,
                      visible: visible[1],
                      valuesCents: [for (final b in data) b.actualCents],
                    ),
                  ],
                  line: FinancialOverlayLine(
                    label: 'Diferença',
                    color: neutralColor,
                    valuesCents: [for (final b in data) b.differenceCents],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              for (final b in data.take(3))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          b.categoryName,
                          style: const TextStyle(fontSize: 11),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        b.executionPercent == null
                            ? 'sem limite'
                            : '${b.executionPercent!.toStringAsFixed(0)}% usado',
                        style: TextStyle(
                          fontSize: 11,
                          color: b.executionPercent != null &&
                                  b.executionPercent! >= b.alertThresholdPercent
                              ? negativeColor
                              : Theme.of(context).disabledColor,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const ChartEmptyState(
          title: 'Erro ao carregar',
          message: 'Não foi possível consultar o orçamento.',
          icon: Icons.error_outline,
        ),
      ),
    );
  }

  // ---------------- §7.6 Ranking de estabelecimentos ----------------

  Widget _counterpartyCard(AsyncValue<List<CounterpartyRanking>> counterparties) {
    return FinancialChartCard(
      title: 'Estabelecimentos com maiores despesas',
      description: 'Total, compras e ticket médio',
      height: 320,
      child: counterparties.when(
        data: (data) => data.isEmpty
            ? const ChartEmptyState(
                title: 'Sem estabelecimentos',
                message: 'Sem despesas com contraparte no período.',
              )
            : ListView.separated(
                itemCount: data.length,
                separatorBuilder: (_, __) => const Divider(height: 16),
                itemBuilder: (context, index) {
                  final row = data[index];
                  final max = data.first.totalCents;
                  final fraction = max == 0 ? 0.0 : row.totalCents / max;
                  return Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              row.counterpartyName,
                              style: const TextStyle(fontSize: 13),
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '${row.transactionCount} compra(s) · '
                              'ticket ${formatMoney('${row.avgTicketCents}')}',
                              style: TextStyle(
                                fontSize: 11,
                                color: Theme.of(context).disabledColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: fraction,
                            minHeight: 8,
                            backgroundColor: DashboardColors.gridLine,
                            color: DashboardColors.info,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 88,
                        child: Text(
                          formatMoney('${row.totalCents}'),
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const ChartEmptyState(
          title: 'Erro ao carregar',
          message: 'Não foi possível consultar os estabelecimentos.',
          icon: Icons.error_outline,
        ),
      ),
    );
  }
}
