import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/analytics_providers.dart';
import '../../application/finance_store.dart';
import '../../domain/analytics_models.dart';
import '../../domain/dashboard_filters.dart';
import '../../domain/money.dart';
import '../theme/app_icons.dart';
import '../widgets/dashboard/chart_empty_state.dart';
import '../widgets/dashboard/chart_legend.dart';
import '../widgets/dashboard/dashboard_filters.dart';
import '../widgets/dashboard/dashboard_header.dart';
import '../widgets/dashboard/dashboard_shared.dart';
import '../widgets/dashboard/dashboard_tab_bar.dart';
import '../widgets/dashboard/debt_cards_section.dart';
import '../widgets/dashboard/emergency_reserve_card.dart';
import '../widgets/dashboard/expenses_section.dart';
import '../widgets/dashboard/financial_bar_chart.dart';
import '../widgets/dashboard/financial_chart_card.dart';
import '../widgets/dashboard/financial_combined_chart.dart';
import '../widgets/dashboard/financial_kpi_card.dart';
import '../widgets/dashboard/financial_line_chart.dart';
import '../widgets/dashboard/net_worth_section.dart';
import '../widgets/dashboard/transactions_drilldown.dart';

/// Dashboard — abas "Visão Geral" e "Fluxo de Caixa" (Fases 1 e 2).
///
/// Exibe somente as abas prontas (§0.2, §15). A Fase 2 adiciona os filtros
/// essenciais/avançados (§4), granularidades, comparação temporal (§4.3),
/// drill-down até transações (§11) e o saldo por conta (§6.3).
class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key, required this.onImport, this.store});

  final VoidCallback onImport;

  /// Fonte de escrita para o override de atipicidade (§19.1). Opcional para
  /// testes; quando ausente, o painel de outliers é somente leitura.
  final FinanceStore? store;

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  int _tab = 0;

  static const _overviewGranularities = [
    TimeGranularity.day,
    TimeGranularity.week,
    TimeGranularity.month,
    TimeGranularity.year,
  ];

  static const _cashflowGranularities = [
    TimeGranularity.day,
    TimeGranularity.week,
    TimeGranularity.month,
    TimeGranularity.quarter,
    TimeGranularity.year,
  ];

  String get _tabTitle => switch (_tab) {
    0 => 'Visão Geral',
    1 => 'Fluxo de Caixa',
    2 => 'Dívidas e Cartões',
    3 => 'Despesas',
    _ => 'Patrimônio',
  };

  String get _tabSubtitle => switch (_tab) {
    0 => 'Sua situação financeira em um relance',
    1 => 'Entradas, saídas, resultado e saldo ao longo do tempo',
    2 => 'Empréstimos, cartões, parcelas e comprometimento da renda',
    3 => 'Composição, evolução e concentração dos gastos',
    _ => 'Ativos, passivos, patrimônio líquido e reserva',
  };

  List<TimeGranularity> get _allowedGranularities => switch (_tab) {
    0 => _overviewGranularities,
    _ => _cashflowGranularities,
  };

  @override
  Widget build(BuildContext context) {
    final flowQuery = ref.watch(flowQueryProvider);
    final balanceQuery = ref.watch(balanceQueryProvider);
    final balance = ref.watch(balanceProvider);
    final flows = ref.watch(flowsProvider(flowQuery));
    final quality = ref.watch(qualitySummaryProvider);
    final since = _firstSince([balance, flows]);

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        DashboardHeader(
          title: _tabTitle,
          subtitle: _tabSubtitle,
          coverageLabel:
              since == null ? null : 'dados desde ${formatDateBR(since)}',
        ),
        const SizedBox(height: 16),
        DashboardFilters(allowedGranularities: _allowedGranularities),
        const SizedBox(height: 16),
        DashboardTabBar(
          tabs: const [
            (0, 'Visão Geral'),
            (1, 'Fluxo de Caixa'),
            (2, 'Dívidas e Cartões'),
            (3, 'Despesas'),
            (4, 'Patrimônio'),
          ],
          selected: _tab,
          onSelected: (index) => setState(() => _tab = index),
        ),
        const SizedBox(height: 24),
        if (_tab == 0)
          _overview(flowQuery, balanceQuery, balance, flows, quality)
        else if (_tab == 1)
          _cashflow(flowQuery, balanceQuery)
        else if (_tab == 2)
          const DebtCardsSection()
        else if (_tab == 3)
          ExpensesSection(store: widget.store)
        else
          const NetWorthSection(),
      ],
    );
  }

  // ---------------- Visão Geral ----------------

  Widget _overview(
    FlowQuery flowQuery,
    BalanceQuery balanceQuery,
    AsyncValue<BalancePosition> balance,
    AsyncValue<FlowSummary> flows,
    AsyncValue<QualitySummary> quality,
  ) {
    final evolution = ref.watch(flowEvolutionProvider(flowQuery));
    final categories = ref.watch(expenseByCategoryProvider(flowQuery));
    final balanceSeries = ref.watch(balanceSeriesProvider(balanceQuery));
    final upcoming = ref.watch(upcomingDueProvider);
    final alerts = ref.watch(alertsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _kpiRow(balance, flows),
        const SizedBox(height: 24),
        _qualityBanner(quality),
        if (quality.value?.material != null && quality.value!.material > 0) ...[
          const SizedBox(height: 24),
        ],
        _evolutionChart(evolution),
        const SizedBox(height: 24),
        _operationalCards(upcoming, alerts),
        const SizedBox(height: 24),
        const EmergencyReserveCard(),
        const SizedBox(height: 24),
        _lowerCharts(categories, balanceSeries),
      ],
    );
  }

  // ---------------- §5.5 Próximos vencimentos · §5.6 Alertas ----------------

  Widget _operationalCards(
    AsyncValue<List<UpcomingDue>> upcoming,
    AsyncValue<List<AlertOccurrence>> alerts,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;
        final upcomingCard = _upcomingCard(upcoming);
        final alertsCard = _alertsCard(alerts);
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: upcomingCard),
              const SizedBox(width: 16),
              Expanded(child: alertsCard),
            ],
          );
        }
        return Column(
          children: [
            upcomingCard,
            const SizedBox(height: 24),
            alertsCard,
          ],
        );
      },
    );
  }

  Widget _upcomingCard(AsyncValue<List<UpcomingDue>> upcoming) {
    return FinancialChartCard(
      title: 'Próximos vencimentos',
      description: 'Próximos 30 dias',
      height: 260,
      child: upcoming.when(
        data: (data) => data.isEmpty
            ? const ChartEmptyState(
                title: 'Sem vencimentos',
                message: 'Nenhuma obrigação programada nos próximos 30 dias.',
              )
            : ListView.separated(
                itemCount: data.length.clamp(0, 6),
                separatorBuilder: (_, __) => const Divider(height: 12),
                itemBuilder: (context, index) {
                  final row = data[index];
                  return Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              row.description,
                              style: const TextStyle(fontSize: 13),
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '${formatDateBR(row.dueDate)} · ${_dueTypeLabel(row.type)}',
                              style: TextStyle(
                                fontSize: 11,
                                color: Theme.of(context).disabledColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        formatMoney('${row.amountCents}'),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          fontFeatures: moneyFontFeatures,
                        ),
                      ),
                    ],
                  );
                },
              ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const ChartEmptyState(
          title: 'Erro ao carregar',
          message: 'Não foi possível consultar os vencimentos.',
          icon: Icons.error_outline,
        ),
      ),
    );
  }

  String _dueTypeLabel(String type) => switch (type) {
    'fatura' => 'Fatura',
    'parcela_emprestimo' => 'Parcela de empréstimo',
    'parcela_compra' => 'Parcela de compra',
    'recorrente' => 'Recorrente',
    _ => type,
  };

  Widget _alertsCard(AsyncValue<List<AlertOccurrence>> alerts) {
    return FinancialChartCard(
      title: 'Alertas',
      description: 'Alertas financeiros detectados',
      height: 260,
      child: alerts.when(
        data: (data) => data.isEmpty
            ? const ChartEmptyState(
                title: 'Sem alertas',
                message: 'Nenhum alerta financeiro no momento.',
              )
            : ListView.separated(
                itemCount: data.length.clamp(0, 6),
                separatorBuilder: (_, __) => const Divider(height: 12),
                itemBuilder: (context, index) {
                  final row = data[index];
                  return Row(
                    children: [
                      Icon(
                        row.severity == 'error'
                            ? Icons.error_outline
                            : Icons.warning_amber_rounded,
                        size: 18,
                        color: row.severity == 'error'
                            ? negativeColor
                            : DashboardColors.alertStrong,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          row.message.isEmpty ? row.ruleType : row.message,
                          style: const TextStyle(fontSize: 13),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  );
                },
              ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const ChartEmptyState(
          title: 'Erro ao carregar',
          message: 'Não foi possível consultar os alertas.',
          icon: Icons.error_outline,
        ),
      ),
    );
  }

  Widget _kpiRow(
    AsyncValue<BalancePosition> balance,
    AsyncValue<FlowSummary> flows,
  ) {
    final balanceData = balance.value;
    final flowsData = flows.value;
    return FinancialKpiRow(
      children: [
        FinancialKpiCard(
          title: 'Saldo disponível',
          icon: PhosphorIconsDuotone.wallet,
          value: balance.when(
            data: (data) => formatMoney('${data.balanceCents}'),
            loading: () => '…',
            error: (_, __) => '—',
          ),
          footnotes: balanceData == null
              ? const []
              : [
                  'Posição em ${formatDateBR(balanceData.referenceDate)}',
                  '${balanceData.accountCount} '
                      '${balanceData.accountCount == 1 ? 'conta' : 'contas'}',
                ],
          coverage: balanceData?.coverage,
        ),
        FinancialKpiCard(
          title: 'Receitas',
          icon: PhosphorIconsDuotone.arrowDownLeft,
          value: _flowValue(flows, (f) => f.incomeCents),
          valueColor: incomeColor,
          footnotes: _comparisonFootnotes(flowsData, isIncome: true),
          coverage: flowsData?.coverage,
        ),
        FinancialKpiCard(
          title: 'Despesas',
          icon: PhosphorIconsDuotone.arrowUpRight,
          value: _flowValue(flows, (f) => f.expenseCents),
          valueColor: expenseColor,
          footnotes: _comparisonFootnotes(flowsData, isIncome: false),
          coverage: flowsData?.coverage,
        ),
        FinancialKpiCard(
          title: 'Resultado',
          icon: PhosphorIconsDuotone.trendUp,
          value: _flowValue(flows, (f) => f.resultCents),
          valueColor: flowsData == null
              ? null
              : (flowsData.resultCents < 0 ? negativeColor : positiveColor),
          rateLabel: flowsData?.rate.label,
          ratePercent: flowsData?.rate.percent,
          coverage: flowsData?.coverage,
        ),
        if (flows.hasError) _errorCard(flows.error.toString()),
      ],
    );
  }

  List<String> _comparisonFootnotes(FlowSummary? flows, {required bool isIncome}) {
    final comparison = flows?.comparison;
    if (comparison == null) return const [];
    final mode = comparison.mode == 'previous_year'
        ? 'ano anterior'
        : 'período anterior';
    final variation = isIncome
        ? comparison.incomeVariationPercent
        : comparison.expenseVariationPercent;
    if (variation == null) {
      return ['vs $mode: indisponível'];
    }
    final sign = variation >= 0 ? '+' : '';
    return ['vs $mode: $sign${variation.toStringAsFixed(1)}%'];
  }

  String _flowValue(AsyncValue<FlowSummary> flows, int Function(FlowSummary) pick) =>
      flows.when(
        data: (data) => formatMoney('${pick(data)}'),
        loading: () => '…',
        error: (_, __) => '—',
      );

  Widget _qualityBanner(AsyncValue<QualitySummary> quality) {
    final data = quality.value;
    if (quality.isLoading || data == null || data.material == 0) {
      return const SizedBox.shrink();
    }
    return Card(
      color: DashboardColors.alertSurface,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(Icons.warning_amber_rounded,
                color: DashboardColors.alertStrong),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '${data.material} ocorrência(s) de qualidade precisam de '
                'revisão (${data.errorCount} erro(s), '
                '${data.warningCount} aviso(s)).',
                style: TextStyle(color: DashboardColors.alertStrong),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _evolutionChart(AsyncValue<List<FlowSeriesPoint>> evolution) {
    final granularity = ref.watch(dashboardFiltersProvider).granularity;
    return SeriesToggleChartCard(
      title: 'Evolução de receitas e despesas',
      description: 'Por ${granularity.label.toLowerCase()} no período selecionado',
      legendItems: const [
        ChartLegendItem(label: 'Receitas', color: incomeColor),
        ChartLegendItem(label: 'Despesas', color: expenseColor),
      ],
      chartBuilder: (visible) => evolution.when(
        data: (data) => data.isEmpty
            ? const ChartEmptyState(
                title: 'Sem dados',
                message: 'Importe lançamentos para ver a evolução.',
              )
            : FinancialLineChart(
                xLabels: [
                  for (final p in data) formatPeriodLabel(p.period, granularity),
                ],
                series: [
                  FinancialLineSeries(
                    label: 'Receitas',
                    color: incomeColor,
                    visible: visible[0],
                    valuesCents: [for (final p in data) p.incomeCents],
                  ),
                  FinancialLineSeries(
                    label: 'Despesas',
                    color: expenseColor,
                    visible: visible[1],
                    valuesCents: [for (final p in data) p.expenseCents],
                  ),
                ],
                extraTooltipRows: (index) => [
                  'Resultado: ${formatMoney('${data[index].resultCents}')}',
                ],
              ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => const ChartEmptyState(
          title: 'Erro ao carregar',
          message: 'Não foi possível consultar a evolução.',
          icon: Icons.error_outline,
        ),
      ),
    );
  }

  Widget _lowerCharts(
    AsyncValue<List<CategoryBreakdown>> categories,
    AsyncValue<BalanceSeries> balanceSeries,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;
        final categoryCard = FinancialChartCard(
          title: 'Principais categorias de despesas',
          description: 'Período selecionado (regime de competência)',
          height: wide ? 260 : 300,
          child: categories.when(
            data: (data) => data.isEmpty
                ? ChartEmptyState(
                    title: 'Sem despesas',
                    message: coverageEmptyMessage(CoverageState.zeroConfirmado),
                  )
                : FinancialBarChart(
                    items: [
                      for (final c in data.take(5))
                        (c.categoryName, c.totalCents, c.percent),
                    ],
                    onItemTap: (label) => _openCategoryDrillDown(data, label),
                  ),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => const ChartEmptyState(
              title: 'Erro ao carregar',
              message: 'Não foi possível consultar as categorias.',
              icon: Icons.error_outline,
            ),
          ),
        );
        final balanceCard = _consolidatedBalanceCard(balanceSeries);
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: categoryCard),
              const SizedBox(width: 16),
              Expanded(child: balanceCard),
            ],
          );
        }
        return Column(
          children: [
            categoryCard,
            const SizedBox(height: 24),
            balanceCard,
          ],
        );
      },
    );
  }

  void _openCategoryDrillDown(
    List<CategoryBreakdown> data,
    String label,
  ) {
    final category = data.where((c) => c.categoryName == label).firstOrNull;
    final filters = ref.read(dashboardFiltersProvider);
    TransactionsDrilldown.open(
      context,
      title: 'Transações — $label',
      start: filters.start,
      end: filters.end,
      categoryId: category == null ? null : '${category.categoryId}',
    );
  }

  // ---------------- Fluxo de Caixa ----------------

  Widget _cashflow(FlowQuery flowQuery, BalanceQuery balanceQuery) {
    final flowSeries = ref.watch(flowSeriesProvider(flowQuery));
    final balanceSeries = ref.watch(balanceSeriesProvider(balanceQuery));
    final incomeComposition = ref.watch(incomeCompositionProvider(flowQuery));
    final expenseNature = ref.watch(expenseByNatureProvider(flowQuery));
    final forecast = ref.watch(cashFlowForecastProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _flowCompositionChart(flowSeries),
        const SizedBox(height: 24),
        _balanceByAccountCard(balanceSeries),
        const SizedBox(height: 24),
        _incomeCompositionCard(incomeComposition),
        const SizedBox(height: 24),
        _expenseNatureCard(expenseNature),
        const SizedBox(height: 24),
        _forecastCard(forecast),
      ],
    );
  }

  // ---------------- §6.4 Receitas por origem ----------------

  Widget _incomeCompositionCard(AsyncValue<CategoryComposition> income) {
    return FinancialChartCard(
      title: 'Composição das receitas',
      description: 'Receitas por origem (categoria)',
      height: 280,
      child: income.when(
        data: (data) => data.series.isEmpty
            ? const ChartEmptyState(
                title: 'Sem receitas',
                message: 'Sem receitas no período.',
              )
            : _stackedSeries(data),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const ChartEmptyState(
          title: 'Erro ao carregar',
          message: 'Não foi possível consultar as receitas.',
          icon: Icons.error_outline,
        ),
      ),
    );
  }

  // ---------------- §6.5 Despesas fixas × variáveis ----------------

  Widget _expenseNatureCard(AsyncValue<ExpenseNature> nature) {
    return SeriesToggleChartCard(
      title: 'Composição das despesas por natureza',
      description: 'Despesas fixas × variáveis',
      height: 280,
      legendItems: const [
        ChartLegendItem(label: 'Fixas', color: DashboardColors.info),
        ChartLegendItem(label: 'Variáveis', color: expenseColor),
      ],
      chartBuilder: (visible) => nature.when(
        data: (data) => data.series.isEmpty
            ? const ChartEmptyState(
                title: 'Sem despesas',
                message: 'Sem despesas no período.',
              )
            : FinancialCombinedChart(
                xLabels: [
                  for (final p in data.series)
                    formatPeriodLabel(p.period, data.granularity),
                ],
                bars: [
                  FinancialBarSeries(
                    label: 'Fixas',
                    color: DashboardColors.info,
                    visible: visible[0],
                    valuesCents: [for (final p in data.series) p.fixedCents],
                  ),
                  FinancialBarSeries(
                    label: 'Variáveis',
                    color: expenseColor,
                    visible: visible[1],
                    valuesCents: [for (final p in data.series) p.variableCents],
                  ),
                ],
                line: FinancialOverlayLine(
                  label: 'Total',
                  color: neutralColor,
                  valuesCents: [
                    for (final p in data.series) p.fixedCents + p.variableCents,
                  ],
                ),
              ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const ChartEmptyState(
          title: 'Erro ao carregar',
          message: 'Não foi possível consultar a natureza das despesas.',
          icon: Icons.error_outline,
        ),
      ),
    );
  }

  // ---------------- §6.6 Fluxo de caixa projetado ----------------

  Widget _forecastCard(AsyncValue<CashFlowForecast> forecast) {
    final horizon = ref.watch(forecastHorizonProvider);
    return FinancialChartCard(
      title: 'Previsão de saldo',
      description: 'Série realizada (sólida) × projeção (tracejada)',
      height: 300,
      trailing: SegmentedButton<int>(
        segments: const [
          ButtonSegment(value: 30, label: Text('30d')),
          ButtonSegment(value: 60, label: Text('60d')),
          ButtonSegment(value: 90, label: Text('90d')),
          ButtonSegment(value: 180, label: Text('180d')),
        ],
        selected: {horizon},
        onSelectionChanged: (selection) =>
            ref.read(forecastHorizonProvider.notifier).set(selection.first),
        showSelectedIcon: false,
        style: const ButtonStyle(
          visualDensity: VisualDensity.compact,
        ),
      ),
      child: forecast.when(
        data: (data) => data.series.isEmpty
            ? ChartEmptyState(
                title: data.premises == null || data.premises!.isEmpty
                    ? 'Projeção sem premissas'
                    : 'Sem projeção',
                message: data.premises == null || data.premises!.isEmpty
                    ? 'Cadastre receitas ou despesas recorrentes para projetar '
                        'o saldo futuro.'
                    : 'Sem dados para projetar o saldo no horizonte.',
              )
            : _forecastChart(data),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const ChartEmptyState(
          title: 'Erro ao carregar',
          message: 'Não foi possível projetar o saldo.',
          icon: Icons.error_outline,
        ),
      ),
    );
  }

  Widget _forecastChart(CashFlowForecast data) {
    final hasHistory = data.historicalSeries.isNotEmpty;
    final histLen = data.historicalSeries.length;
    final labels = <String>[
      if (hasHistory)
        for (final h in data.historicalSeries) formatDateBR(h.date),
      for (var i = hasHistory ? 1 : 0; i < data.series.length; i++)
        formatDateBR(data.series[i].date),
    ];
    final series = <FinancialLineSeries>[
      if (hasHistory)
        FinancialLineSeries(
          label: 'Realizado',
          color: Theme.of(context).colorScheme.primary,
          valuesCents: [
            for (final h in data.historicalSeries) h.balanceCents,
          ],
          startIndex: 0,
          dashed: false,
        ),
      FinancialLineSeries(
        label: 'Projetado',
        color: data.minimumBalanceCents < 0
            ? negativeColor
            : Theme.of(context).colorScheme.primary,
        valuesCents: [for (final p in data.series) p.balanceCents],
        startIndex: hasHistory ? histLen - 1 : 0,
        dashed: true,
      ),
    ];
    final step = labels.length <= 10 ? 1 : (labels.length / 10).ceil();
    final thinLabels = [
      for (var i = 0; i < labels.length; i++)
        (i % step == 0 || i == labels.length - 1) ? labels[i] : '',
    ];
    final negative = data.minimumBalanceCents < 0;
    return Column(
      children: [
        Expanded(
          child: FinancialLineChart(
            xLabels: thinLabels,
            series: series,
            showZeroLine: negative,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(
              negative ? Icons.warning_amber : Icons.info_outline,
              size: 14,
              color: negative
                  ? negativeColor
                  : Theme.of(context).disabledColor,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                negative
                    ? 'Alerta: saldo projetado negativo (mínimo '
                        '${formatMoney('${data.minimumBalanceCents}')} em '
                        '${data.horizonDays} dias).'
                    : 'Estimativa (cenário ${data.scenarioName}): mínimo '
                        '${formatMoney('${data.minimumBalanceCents}')} em '
                        '${data.horizonDays} dias.',
                style: TextStyle(
                  fontSize: 11,
                  color: negative
                      ? negativeColor
                      : Theme.of(context).disabledColor,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Barras empilhadas simples para composições por categoria (absoluto).
  Widget _stackedSeries(CategoryComposition data) {
    final top = data.categories.take(6).toList();
    return ListView.separated(
      itemCount: data.series.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final point = data.series[index];
        final total = point.totalCents;
        return Row(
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
                borderRadius: BorderRadius.circular(3),
                child: SizedBox(
                  height: 16,
                  child: Row(
                    children: [
                      for (var i = 0; i < top.length; i++)
                        if (total > 0 &&
                            _compositionValue(point, top[i].categoryName) > 0)
                          Expanded(
                            flex: _compositionValue(point, top[i].categoryName),
                            child: ColoredBox(color: _categoryPalette(i)),
                          ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 84,
              child: Text(
                formatMoney('$total'),
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  fontFeatures: moneyFontFeatures,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  int _compositionValue(CompositionPoint point, String categoryName) {
    for (final item in point.items) {
      if (item.categoryName == categoryName) return item.totalCents;
    }
    return 0;
  }

  Color _categoryPalette(int index) => DashboardColors.category(index);

  Widget _flowCompositionChart(AsyncValue<FlowSeries> flowSeries) {
    final granularity = ref.watch(dashboardFiltersProvider).granularity;
    return SeriesToggleChartCard(
      title: 'Evolução do fluxo de caixa',
      description: 'Receitas × despesas × resultado (por ${granularity.label.toLowerCase()})',
      legendItems: const [
        ChartLegendItem(label: 'Receitas', color: incomeColor),
        ChartLegendItem(label: 'Despesas', color: expenseColor),
        ChartLegendItem(label: 'Resultado', color: neutralColor),
      ],
      chartBuilder: (visible) => flowSeries.when(
        data: (data) {
          if (data.series.isEmpty) {
            return const ChartEmptyState(
              title: 'Sem dados',
              message: 'Importe lançamentos para ver o fluxo de caixa.',
            );
          }
          return Column(
            children: [
              Expanded(
                child: FinancialCombinedChart(
                  xLabels: [
                    for (final p in data.series)
                      formatPeriodLabel(p.period, granularity),
                  ],
                  bars: [
                    FinancialBarSeries(
                      label: 'Receitas',
                      color: incomeColor,
                      visible: visible[0],
                      valuesCents: [for (final p in data.series) p.incomeCents],
                    ),
                    FinancialBarSeries(
                      label: 'Despesas',
                      color: expenseColor,
                      visible: visible[1],
                      valuesCents: [for (final p in data.series) p.expenseCents],
                    ),
                  ],
                  line: FinancialOverlayLine(
                    label: 'Resultado',
                    color: neutralColor,
                    visible: visible[2],
                    valuesCents: [for (final p in data.series) p.resultCents],
                  ),
                ),
              ),
              _comparisonIndicator(data.comparison),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => const ChartEmptyState(
          title: 'Erro ao carregar',
          message: 'Não foi possível consultar o fluxo de caixa.',
          icon: Icons.error_outline,
        ),
      ),
    );
  }

  Widget _comparisonIndicator(FlowSeriesComparison? comparison) {
    if (comparison == null) return const SizedBox.shrink();
    final mode = comparison.mode == 'previous_year'
        ? 'ano anterior'
        : 'período anterior';
    final stateLabel = switch (comparison.state) {
      ComparisonState.ok => 'comparação disponível',
      ComparisonState.parcial => 'comparação parcial',
      ComparisonState.indisponivel => 'comparação indisponível',
    };
    final currentIncome = _sumIncome(comparison);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Icon(
            comparison.state == ComparisonState.indisponivel
                ? Icons.help_outline
                : Icons.info_outline,
            size: 14,
            color: Theme.of(context).disabledColor,
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              'vs $mode ($stateLabel): receitas ${formatMoney('$currentIncome')}',
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).disabledColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  int _sumIncome(FlowSeriesComparison comparison) {
    var total = 0;
    for (final p in comparison.series) {
      total += p.incomeCents;
    }
    return total;
  }

  Widget _balanceByAccountCard(AsyncValue<BalanceSeries> balanceSeries) {
    final filters = ref.watch(dashboardFiltersProvider);
    return FinancialChartCard(
      title: 'Evolução do saldo disponível',
      description: 'Saldo no fechamento de cada período (posição, não soma)',
      height: 300,
      child: balanceSeries.when(
        data: (data) {
          if (data.series.isEmpty || data.accounts.isEmpty) {
            return const ChartEmptyState(
              title: 'Sem contas',
              message: 'Cadastre contas para ver a evolução do saldo.',
            );
          }
          return Column(
            children: [
              Expanded(
                child: FinancialLineChart(
                  xLabels: [
                    for (final p in data.series)
                      formatPeriodLabel(p.period, filters.granularity),
                  ],
                  series: [
                    FinancialLineSeries(
                      label: 'Saldo consolidado',
                      color: Theme.of(context).colorScheme.primary,
                      valuesCents: [
                        for (final p in data.series) p.balanceCents ?? 0,
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              _accountBreakdown(data),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => const ChartEmptyState(
          title: 'Erro ao carregar',
          message: 'Não foi possível consultar o saldo.',
          icon: Icons.error_outline,
        ),
      ),
    );
  }

  Widget _accountBreakdown(BalanceSeries data) {
    if (data.series.isEmpty) return const SizedBox.shrink();
    final last = data.series.last;
    if (last.accounts.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      children: [
        const Text(
          'Saldo por conta:',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        ),
        for (final account in last.accounts)
          Text(
            '${account.name}: ${formatMoney('${account.balanceCents}')}',
            style: const TextStyle(fontSize: 11),
          ),
      ],
    );
  }

  Widget _consolidatedBalanceCard(AsyncValue<BalanceSeries> balanceSeries) {
    final filters = ref.watch(dashboardFiltersProvider);
    return FinancialChartCard(
      title: 'Evolução do saldo disponível',
      description: 'Saldo consolidado no fechamento de cada mês',
      height: 260,
      child: balanceSeries.when(
        data: (data) => data.series.isEmpty
            ? const ChartEmptyState(
                title: 'Sem dados',
                message: 'Cadastre contas para ver a evolução do saldo.',
              )
            : FinancialLineChart(
                xLabels: [
                  for (final p in data.series)
                    formatPeriodLabel(p.period, filters.granularity),
                ],
                series: [
                  FinancialLineSeries(
                    label: 'Saldo',
                    color: Theme.of(context).colorScheme.primary,
                    valuesCents: [
                      for (final p in data.series) p.balanceCents ?? 0,
                    ],
                  ),
                ],
              ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => const ChartEmptyState(
          title: 'Erro ao carregar',
          message: 'Não foi possível consultar o saldo.',
          icon: Icons.error_outline,
        ),
      ),
    );
  }

  String? _firstSince(List<AsyncValue<dynamic>> values) {
    for (final value in values) {
      final data = value.value;
      if (data != null) {
        final coverage = _coverageOf(data);
        if (coverage != null && coverage.since != null) return coverage.since;
      }
    }
    return null;
  }

  CoverageInfo? _coverageOf(Object? data) {
    if (data is BalancePosition) return data.coverage;
    if (data is FlowSummary) return data.coverage;
    return null;
  }

  Widget _errorCard(String message) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Icon(Icons.error_outline, color: negativeColor),
            const SizedBox(height: 8),
            Text(
              'Erro ao carregar indicadores',
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
