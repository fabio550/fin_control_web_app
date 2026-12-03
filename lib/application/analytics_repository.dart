import 'dart:typed_data';

import '../domain/analytics_models.dart';

/// Contrato do cliente de analytics (Fases 1 e 2).
///
/// Espelha os endpoints `/analytics/*` do backend. Regime, período,
/// granularidade e comparação são sempre explícitos nas chamadas, permitindo
/// chaves de consulta tipadas nos providers (§13.2, §18.2).
abstract interface class AnalyticsRepository {
  Future<BalancePosition> balance();

  Future<FlowSummary> flows({
    required AnalyticsRegime regime,
    required String start,
    required String end,
    ComparisonMode comparison = ComparisonMode.none,
    List<String> accountIds = const [],
    List<String> categoryIds = const [],
    List<String> counterpartyIds = const [],
    List<String> tagIds = const [],
    List<String> transactionTypes = const [],
    List<String> transactionStatuses = const [],
  });

  Future<List<FlowSeriesPoint>> flowEvolution({
    required AnalyticsRegime regime,
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
    List<String> accountIds = const [],
    List<String> categoryIds = const [],
    List<String> counterpartyIds = const [],
    List<String> tagIds = const [],
    List<String> transactionTypes = const [],
    List<String> transactionStatuses = const [],
  });

  Future<FlowSeries> flowSeries({
    required AnalyticsRegime regime,
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
    ComparisonMode comparison = ComparisonMode.none,
    List<String> accountIds = const [],
    List<String> categoryIds = const [],
    List<String> counterpartyIds = const [],
    List<String> tagIds = const [],
    List<String> transactionTypes = const [],
    List<String> transactionStatuses = const [],
  });

  Future<List<BalancePoint>> balanceEvolution({
    required String start,
    required String end,
    List<String> accountIds = const [],
  });

  Future<BalanceSeries> balanceSeries({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
    ComparisonMode comparison = ComparisonMode.none,
    List<String> accountIds = const [],
  });

  Future<List<CategoryBreakdown>> expenseByCategory({
    required String start,
    required String end,
    List<String> accountIds = const [],
    List<String> categoryIds = const [],
    List<String> counterpartyIds = const [],
    List<String> tagIds = const [],
    List<String> transactionTypes = const [],
    List<String> transactionStatuses = const [],
  });

  Future<List<TransactionRow>> transactions({
    required String start,
    required String end,
    String? type,
    String? categoryId,
    List<String> accountIds = const [],
    List<String> counterpartyIds = const [],
    List<String> tagIds = const [],
    List<String> transactionTypes = const [],
    List<String> transactionStatuses = const [],
  });

  Future<FilterOptions> filterOptions();

  Future<QualitySummary> qualitySummary();

  // ---- Fase 3: Dívidas e Cartões ----

  Future<DebtSummary> debtSummary({required String referenceDate});

  Future<DebtEvolution> debtEvolution({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
    List<String> loanIds = const [],
  });

  Future<DebtComposition> debtComposition({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
    List<String> loanIds = const [],
  });

  Future<DebtFutureSchedule> debtFutureSchedule({
    required String referenceDate,
    int months = 12,
    List<String> loanIds = const [],
  });

  Future<DebtCommitment> debtIncomeCommitment({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
  });

  Future<FinancialCosts> financialCosts({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
    List<String> loanIds = const [],
  });

  Future<InvoiceEvolution> invoiceEvolution({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
  });

  Future<InvoiceComposition> invoiceComposition(int invoiceId);

  Future<List<InvoiceListItem>> invoices();

  Future<List<LoanContractSummary>> loanContracts();

  Future<List<LoanInstallment>> loanInstallments(int loanId);

  // ---- Fase 4: Despesas, receitas por origem, projeção e alertas ----

  Future<CategoryComposition> expenseComposition({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
    List<String> accountIds = const [],
    List<String> categoryIds = const [],
    List<String> counterpartyIds = const [],
    List<String> tagIds = const [],
    List<String> transactionTypes = const [],
    List<String> transactionStatuses = const [],
  });

  Future<CategoryComposition> incomeComposition({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
    List<String> accountIds = const [],
    List<String> categoryIds = const [],
    List<String> counterpartyIds = const [],
    List<String> tagIds = const [],
    List<String> transactionTypes = const [],
    List<String> transactionStatuses = const [],
  });

  Future<ExpenseNature> expenseByNature({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
    List<String> accountIds = const [],
    List<String> categoryIds = const [],
    List<String> counterpartyIds = const [],
    List<String> tagIds = const [],
    List<String> transactionTypes = const [],
    List<String> transactionStatuses = const [],
  });

  Future<List<CounterpartyRanking>> expenseByCounterparty({
    required String start,
    required String end,
    int limit = 10,
    List<String> accountIds = const [],
    List<String> categoryIds = const [],
    List<String> counterpartyIds = const [],
    List<String> tagIds = const [],
    List<String> transactionTypes = const [],
    List<String> transactionStatuses = const [],
  });

  Future<List<BudgetVsActual>> budgetVsActual({
    required String start,
    required String end,
  });

  Future<List<UpcomingDue>> upcomingDue({
    required String referenceDate,
    int days = 30,
  });

  Future<CashFlowForecast> cashFlowForecast({
    required String referenceDate,
    int days = 30,
  });

  Future<List<AlertOccurrence>> alerts();

  Future<List<AlertRule>> alertRules();

  Future<List<QualityOccurrence>> qualityOccurrences();

  // ---- Fase 6: Patrimônio e reserva de emergência ----

  Future<NetWorthSummary> netWorthSummary({required String referenceDate});

  Future<NetWorthEvolution> netWorthEvolution({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
  });

  Future<NetWorthVariation> netWorthVariation({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
  });

  Future<List<AssetCompositionItem>> assetComposition({
    required String referenceDate,
  });

  Future<List<AssetCompositionItem>> liabilityComposition({
    required String referenceDate,
  });

  Future<EmergencyReserve> emergencyReserve({
    required String referenceDate,
    int horizonMonths = 6,
  });

  // ---- Fase 7: outliers estatísticos (§19.1) e exportações (§20) ----

  Future<List<OutlierTransaction>> outliers({
    required String start,
    required String end,
    List<String> accountIds = const [],
    List<String> categoryIds = const [],
    List<String> counterpartyIds = const [],
    List<String> tagIds = const [],
    List<String> transactionTypes = const [],
  });

  /// Baixa o arquivo de exportação (PDF/XLSX) de uma consulta/tabela estável.
  ///
  /// `format` é `pdf` ou `xlsx`. Os mesmos filtros das consultas são aplicados
  /// e o `user_id` isolado é aplicado no backend (§18.6).
  Future<Uint8List> exportTransactionsFile({
    required String start,
    required String end,
    required String format,
    List<String> accountIds = const [],
    List<String> categoryIds = const [],
    List<String> counterpartyIds = const [],
    List<String> tagIds = const [],
    List<String> transactionTypes = const [],
    List<String> transactionStatuses = const [],
  });
}
