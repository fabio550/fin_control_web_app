import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/analytics_providers.dart';
import '../../../domain/analytics_models.dart';
import '../../../domain/money.dart';
import '../../theme/app_icons.dart';
import 'chart_empty_state.dart';
import 'chart_legend.dart';
import 'dashboard_shared.dart';
import 'financial_chart_card.dart';
import 'financial_combined_chart.dart';
import 'financial_kpi_card.dart';
import 'financial_line_chart.dart';
import 'financial_stacked_bar_chart.dart';

/// Aba Dívidas e Cartões (§9) — KPIs, evolução/composição de dívidas,
/// parcelas futuras, comprometimento da renda e evolução/composição de faturas.
class DebtCardsSection extends ConsumerWidget {
  const DebtCardsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(debtQueryProvider);
    final summary = ref.watch(debtSummaryProvider);
    final evolution = ref.watch(debtEvolutionProvider(query));
    final composition = ref.watch(debtCompositionProvider(query));
    final future = ref.watch(debtFutureScheduleProvider(query));
    final commitment = ref.watch(debtCommitmentProvider(query));
    final invoiceEvo = ref.watch(invoiceEvolutionProvider(query));
    final contracts = ref.watch(loanContractsProvider);
    final invoices = ref.watch(invoicesProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _kpiRow(context, summary),
        const SizedBox(height: 24),
        _debtEvolutionCard(evolution),
        const SizedBox(height: 24),
        _compositionCard(context, composition),
        const SizedBox(height: 24),
        _futureCard(future),
        const SizedBox(height: 24),
        _commitmentCard(commitment),
        const SizedBox(height: 24),
        _invoiceEvolutionCard(invoiceEvo),
        const SizedBox(height: 24),
        _contractsCard(context, ref, contracts),
        const SizedBox(height: 24),
        _invoicesCard(context, ref, invoices),
      ],
    );
  }

  // ---------------- KPIs (§9.1) ----------------

  Widget _kpiRow(BuildContext context, AsyncValue<DebtSummary> summary) {
    final data = summary.value;
    return FinancialKpiRow(
      children: [
        FinancialKpiCard(
          title: 'Saldo devedor total',
          icon: PhosphorIconsDuotone.handshake,
          value: _money(summary, (d) => d.outstandingBalanceCents),
          valueColor: data == null || data.outstandingBalanceCents == 0
              ? null
              : negativeColor,
          footnotes: data == null
              ? const []
              : [
                  'Principal em aberto: ${data.principalBalanceCents == null ? 'indisponível' : formatMoney('${data.principalBalanceCents}')}',
                ],
          coverage: data?.coverage,
        ),
        FinancialKpiCard(
          title: 'Prestações do mês',
          icon: PhosphorIconsDuotone.calendarBlank,
          value: _money(summary, (d) => d.monthInstallmentsCents),
        ),
        FinancialKpiCard(
          title: 'Comprometimento da renda',
          icon: PhosphorIconsDuotone.trendUp,
          value: summary.when(
            data: (d) => d.incomeCommitment.percent == null
                ? '—'
                : '${d.incomeCommitment.percent!.toStringAsFixed(1)}%',
            loading: () => '…',
            error: (_, __) => '—',
          ),
          valueColor: data != null &&
                  data.incomeCommitment.percent != null &&
                  data.incomeCommitment.percent! > 30
              ? negativeColor
              : null,
        ),
        FinancialKpiCard(
          title: 'Juros do mês',
          icon: PhosphorIconsDuotone.coins,
          value: _optionalMoney(summary, (d) => d.monthInterestCents),
          footnotes: data != null && !data.breakdownAvailable
              ? const ['abertura não informada']
              : const [],
        ),
        FinancialKpiCard(
          title: 'Contratos ativos',
          icon: PhosphorIconsDuotone.files,
          value: summary.when(
            data: (d) => '${d.activeContracts}',
            loading: () => '…',
            error: (_, __) => '—',
          ),
          footnotes: data == null
              ? const []
              : ['${data.upcomingInvoices} fatura(s) a vencer'],
        ),
        if (summary.hasError)
          _errorCard(context, 'Erro ao carregar indicadores'),
      ],
    );
  }

  // ---------------- §9.2 Evolução do endividamento ----------------

  Widget _debtEvolutionCard(AsyncValue<DebtEvolution> evolution) {
    return SeriesToggleChartCard(
      title: 'Evolução do endividamento',
      description: 'Saldo devedor previsto × realizado (posição no fechamento)',
      height: 280,
      legendItems: [
        const ChartLegendItem(label: 'Realizado', color: negativeColor),
        const ChartLegendItem(
          label: 'Previsto',
          color: DashboardColors.projection,
          dashed: true,
        ),
      ],
      chartBuilder: (visible) => evolution.when(
        data: (data) => data.series.isEmpty
            ? const ChartEmptyState(
                title: 'Sem contratos',
                message: 'Cadastre contratos de empréstimo para ver a evolução.',
              )
            : FinancialLineChart(
                xLabels: [
                  for (final p in data.series)
                    formatPeriodLabel(p.period, data.granularity),
                ],
                series: [
                  FinancialLineSeries(
                    label: 'Realizado',
                    color: negativeColor,
                    visible: visible[0],
                    valuesCents: [for (final p in data.series) p.balanceCents],
                  ),
                  FinancialLineSeries(
                    label: 'Previsto',
                    color: DashboardColors.projection,
                    visible: visible[1],
                    dashed: true,
                    valuesCents: [
                      for (final p in data.series) p.scheduledBalanceCents,
                    ],
                  ),
                ],
              ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const ChartEmptyState(
          title: 'Erro ao carregar',
          message: 'Não foi possível consultar a evolução.',
          icon: Icons.error_outline,
        ),
      ),
    );
  }

  // ---------------- §9.3 Composição das prestações ----------------

  Widget _compositionCard(
    BuildContext context,
    AsyncValue<DebtComposition> composition,
  ) {
    return SeriesToggleChartCard(
      title: 'Juros e amortização das prestações',
      description: 'Composição mensal empilhada (valores estimados são marcados)',
      height: 280,
      legendItems: const [
        ChartLegendItem(label: 'Amortização', color: DashboardColors.info),
        ChartLegendItem(label: 'Juros', color: DashboardColors.alert),
        ChartLegendItem(label: 'Encargos', color: negativeColor),
      ],
      chartBuilder: (visible) => composition.when(
        data: (data) => data.series.isEmpty
            ? const ChartEmptyState(title: 'Sem dados', message: 'Sem prestações no período.')
            : Column(
                children: [
                  Expanded(
                    child: FinancialStackedBarChart(
                      xLabels: [
                        for (final p in data.series)
                          formatPeriodLabel(p.period, data.granularity),
                      ],
                      series: [
                        FinancialBarSeries(
                          label: 'Amortização',
                          color: DashboardColors.info,
                          visible: visible[0],
                          valuesCents: [
                            for (final p in data.series) p.amortizationCents,
                          ],
                        ),
                        FinancialBarSeries(
                          label: 'Juros',
                          color: DashboardColors.alert,
                          visible: visible[1],
                          valuesCents: [
                            for (final p in data.series) p.interestCents,
                          ],
                        ),
                        FinancialBarSeries(
                          label: 'Encargos',
                          color: negativeColor,
                          visible: visible[2],
                          valuesCents: [
                            for (final p in data.series) p.feesCents,
                          ],
                        ),
                      ],
                      totalLabel: 'Prestação',
                    ),
                  ),
                  _origemBadge(context, data),
                ],
              ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const ChartEmptyState(
          title: 'Erro ao carregar',
          message: 'Não foi possível consultar a composição.',
          icon: Icons.error_outline,
        ),
      ),
    );
  }

  Widget _origemBadge(BuildContext context, DebtComposition data) {
    final estimated = data.series.any(
      (p) =>
          p.origem == DebtOrigem.calculado ||
          p.origem == DebtOrigem.misto ||
          p.origem == DebtOrigem.naoInformado,
    );
    if (!estimated) return const SizedBox.shrink();
    final label = data.series.any((p) => p.origem == DebtOrigem.naoInformado)
        ? 'Abertura não informada para parte do período'
        : 'Parte dos valores é estimada (origem calculado)';
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Icon(Icons.info_outline,
              size: 14, color: Theme.of(context).disabledColor),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              label,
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

  // ---------------- §9.4 Parcelas futuras ----------------

  Widget _futureCard(AsyncValue<DebtFutureSchedule> future) {
    return FinancialChartCard(
      title: 'Compromissos futuros com dívidas',
      description: 'Total a pagar por mês (próximos 12 meses)',
      height: 260,
      child: future.when(
        data: (data) => data.series.isEmpty
            ? const ChartEmptyState(title: 'Sem parcelas', message: 'Sem parcelas pendentes.')
            : FinancialLineChart(
                xLabels: [
                  for (final p in data.series) formatMonthLabel(p.period),
                ],
                series: [
                  FinancialLineSeries(
                    label: 'A pagar',
                    color: DashboardColors.info,
                    valuesCents: [
                      for (final p in data.series) p.installmentsCents,
                    ],
                  ),
                ],
              ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const ChartEmptyState(
          title: 'Erro ao carregar',
          message: 'Não foi possível consultar as parcelas futuras.',
          icon: Icons.error_outline,
        ),
      ),
    );
  }

  // ---------------- §9.5 Comprometimento da renda ----------------

  Widget _commitmentCard(AsyncValue<DebtCommitment> commitment) {
    return FinancialChartCard(
      title: 'Comprometimento mensal da renda',
      description: 'Prestações do mês ÷ renda de referência (competência)',
      height: 260,
      child: commitment.when(
        data: (data) => data.series.isEmpty
            ? const ChartEmptyState(title: 'Sem dados', message: 'Sem renda ou prestações.')
            : ListView.separated(
                itemCount: data.series.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final p = data.series[index];
                  final percent = p.commitmentPercent;
                  final fraction = percent == null ? 0.0 : (percent / 100).clamp(0.0, 1.0);
                  return Row(
                    children: [
                      SizedBox(
                        width: 72,
                        child: Text(
                          formatMonthLabel(p.period),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: fraction,
                            minHeight: 8,
                            backgroundColor: DashboardColors.gridLine,
                            color: percent != null && percent > 30
                                ? negativeColor
                                : DashboardColors.info,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 64,
                        child: Text(
                          percent == null ? 'n/d' : '${percent.toStringAsFixed(1)}%',
                          textAlign: TextAlign.right,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  );
                },
              ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const ChartEmptyState(
          title: 'Erro ao carregar',
          message: 'Não foi possível calcular o comprometimento.',
          icon: Icons.error_outline,
        ),
      ),
    );
  }

  // ---------------- §9.6 Evolução das faturas ----------------

  Widget _invoiceEvolutionCard(AsyncValue<InvoiceEvolution> invoiceEvo) {
    return SeriesToggleChartCard(
      title: 'Evolução das faturas',
      description: 'Compras, pagamentos e saldo por mês de referência',
      height: 280,
      legendItems: const [
        ChartLegendItem(label: 'Compras', color: DashboardColors.info),
        ChartLegendItem(label: 'Pagamentos', color: incomeColor),
        ChartLegendItem(label: 'Saldo', color: negativeColor),
      ],
      chartBuilder: (visible) => invoiceEvo.when(
        data: (data) => data.series.isEmpty
            ? const ChartEmptyState(title: 'Sem faturas', message: 'Nenhuma fatura cadastrada.')
            : FinancialLineChart(
                xLabels: [for (final p in data.series) formatMonthLabel(p.period)],
                series: [
                  FinancialLineSeries(
                    label: 'Compras',
                    color: DashboardColors.info,
                    visible: visible[0],
                    valuesCents: [
                      for (final p in data.series) p.purchasesCents,
                    ],
                  ),
                  FinancialLineSeries(
                    label: 'Pagamentos',
                    color: incomeColor,
                    visible: visible[1],
                    valuesCents: [
                      for (final p in data.series) p.paymentsCents,
                    ],
                  ),
                  FinancialLineSeries(
                    label: 'Saldo',
                    color: negativeColor,
                    visible: visible[2],
                    valuesCents: [
                      for (final p in data.series) p.balanceCents,
                    ],
                  ),
                ],
              ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const ChartEmptyState(
          title: 'Erro ao carregar',
          message: 'Não foi possível consultar as faturas.',
          icon: Icons.error_outline,
        ),
      ),
    );
  }

  // ---------------- Drill-down (§11.1) ----------------

  Widget _contractsCard(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<LoanContractSummary>> contracts,
  ) {
    return FinancialChartCard(
      title: 'Contratos',
      description: 'Toque para abrir as parcelas',
      child: contracts.when(
        data: (data) => data.isEmpty
            ? const ChartEmptyState(title: 'Sem contratos', message: 'Nenhum empréstimo cadastrado.')
            : Column(
                children: [
                  for (final contract in data)
                    ListTile(
                      dense: true,
                      leading: const PhosphorIcon(PhosphorIconsDuotone.handshake),
                      title: Text(contract.name),
                      subtitle: Text(
                        'Saldo devedor: ${formatMoney('${contract.outstandingBalanceCents}')} '
                        '· ${contract.paidInstallments}/${contract.totalInstallments} parcelas pagas',
                      ),
                      onTap: () => _openContract(context, ref, contract),
                    ),
                ],
              ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const ChartEmptyState(
          title: 'Erro ao carregar',
          message: 'Não foi possível consultar os contratos.',
          icon: Icons.error_outline,
        ),
      ),
    );
  }

  Widget _invoicesCard(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<InvoiceListItem>> invoices,
  ) {
    return FinancialChartCard(
      title: 'Faturas',
      description: 'Toque para abrir a composição',
      child: invoices.when(
        data: (data) => data.isEmpty
            ? const ChartEmptyState(title: 'Sem faturas', message: 'Nenhuma fatura cadastrada.')
            : Column(
                children: [
                  for (final invoice in data)
                    ListTile(
                      dense: true,
                      leading: const PhosphorIcon(PhosphorIconsDuotone.receipt),
                      title: Text('${invoice.cardName} — ${invoice.referenceMonth}'),
                      subtitle: Text(
                        'Vencimento ${formatDateBR(invoice.dueDate)} · '
                        '${formatMoney('${invoice.totalCents}')}',
                      ),
                      onTap: () => _openInvoice(context, ref, invoice.invoiceId),
                    ),
                ],
              ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const ChartEmptyState(
          title: 'Erro ao carregar',
          message: 'Não foi possível consultar as faturas.',
          icon: Icons.error_outline,
        ),
      ),
    );
  }

  void _openContract(
    BuildContext context,
    WidgetRef ref,
    LoanContractSummary contract,
  ) {
    final installments = ref.read(loanInstallmentsProvider(contract.id));
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(contract.name),
        content: SizedBox(
          width: 460,
          child: installments.when(
            data: (rows) => ListView(
              shrinkWrap: true,
              children: [
                for (final row in rows)
                  ListTile(
                    dense: true,
                    title: Text(
                      'Parcela ${row.installmentNumber} · '
                      '${formatMoney('${row.installmentTotalCents}')}',
                    ),
                    subtitle: Text(
                      'Vencimento ${formatDateBR(row.dueDate)} · '
                      '${row.origem == 'calculado' ? 'estimado' : row.origem}'
                      '${row.isPaid == 1 ? ' · paga' : ''}',
                    ),
                  ),
              ],
            ),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) => const Text('Erro ao carregar as parcelas.'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
  }

  void _openInvoice(BuildContext context, WidgetRef ref, int invoiceId) {
    showDialog<void>(
      context: context,
      builder: (context) => FutureBuilder<InvoiceComposition>(
        future: ref.read(analyticsRepositoryProvider).invoiceComposition(invoiceId),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const AlertDialog(
              content: Center(child: CircularProgressIndicator()),
            );
          }
          final data = snapshot.data;
          if (data == null) {
            return AlertDialog(
              title: const Text('Fatura'),
              content: const Text('Não foi possível carregar a composição.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Fechar'),
                ),
              ],
            );
          }
          return AlertDialog(
            title: Text('Fatura ${data.referenceMonth} — ${data.cardName}'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _row('Saldo anterior', data.previousBalanceCents),
                _row('Compras', data.purchasesCents),
                _row('Encargos', data.chargesCents),
                _row('Pagamentos', data.paymentsCents, subtract: true),
                _row('Transportado', data.carriedToNextCents),
                _row('Crédito p/ próxima', data.creditToNextCents),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Fechar'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _row(String label, int cents, {bool subtract = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 13)),
        Text(
          '${subtract ? '−' : ''}${formatMoney('$cents')}',
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );

  // ---------------- helpers ----------------

  String _money(AsyncValue<DebtSummary> summary, int Function(DebtSummary) pick) =>
      summary.when(
        data: (d) => formatMoney('${pick(d)}'),
        loading: () => '…',
        error: (_, __) => '—',
      );

  String _optionalMoney(
    AsyncValue<DebtSummary> summary,
    int? Function(DebtSummary) pick,
  ) => summary.when(
    data: (d) {
      final value = pick(d);
      return value == null ? 'indisponível' : formatMoney('$value');
    },
    loading: () => '…',
    error: (_, __) => '—',
  );

  Widget _errorCard(BuildContext context, String message) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          const Icon(Icons.error_outline, color: negativeColor),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}
