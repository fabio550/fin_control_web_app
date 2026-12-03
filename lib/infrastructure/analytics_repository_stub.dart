import 'dart:typed_data';

import '../application/analytics_repository.dart';
import '../domain/analytics_models.dart';

/// Repositório em memória para testes (VM) e fallback fora da web.
///
/// Retorna estados neutros ("sem informação") por padrão; os testes podem
/// injetar respostas prontas via [responses].
class LocalAnalyticsRepository implements AnalyticsRepository {
  LocalAnalyticsRepository({Map<String, Object>? responses})
      : _responses = responses ?? {};

  final Map<String, Object> _responses;

  T _pick<T>(String key, T fallback) => _responses[key] as T? ?? fallback;

  @override
  Future<BalancePosition> balance() async => _pick(
    'balance',
    const BalancePosition(
      balanceCents: 0,
      accountCount: 0,
      referenceDate: '',
      coverage: CoverageInfo(
        state: CoverageState.semInformacao,
        since: null,
        accountsWithoutCoverage: [],
      ),
    ),
  );

  @override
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
  }) async => _pick(
    'flows',
    FlowSummary(
      regime: regime.apiValue,
      incomeCents: 0,
      expenseCents: 0,
      resultCents: 0,
      rate: const RegimeRate(
        label: 'Taxa de resultado econômico',
        percent: null,
        numeratorCents: 0,
        denominatorCents: 0,
      ),
      coverage: const CoverageInfo(
        state: CoverageState.semInformacao,
        since: null,
        accountsWithoutCoverage: [],
      ),
    ),
  );

  @override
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
  }) async => _pick('flowEvolution', const <FlowSeriesPoint>[]);

  @override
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
  }) async => _pick(
    'flowSeries',
    FlowSeries(granularity: granularity, series: const []),
  );

  @override
  Future<List<BalancePoint>> balanceEvolution({
    required String start,
    required String end,
    List<String> accountIds = const [],
  }) async => _pick('balanceEvolution', const <BalancePoint>[]);

  @override
  Future<BalanceSeries> balanceSeries({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
    ComparisonMode comparison = ComparisonMode.none,
    List<String> accountIds = const [],
  }) async => _pick(
    'balanceSeries',
    BalanceSeries(granularity: granularity, accounts: const [], series: const []),
  );

  @override
  Future<List<CategoryBreakdown>> expenseByCategory({
    required String start,
    required String end,
    List<String> accountIds = const [],
    List<String> categoryIds = const [],
    List<String> counterpartyIds = const [],
    List<String> tagIds = const [],
    List<String> transactionTypes = const [],
    List<String> transactionStatuses = const [],
  }) async => _pick('expenseByCategory', const <CategoryBreakdown>[]);

  @override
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
  }) async => _pick('transactions', const <TransactionRow>[]);

  @override
  Future<FilterOptions> filterOptions() async => _pick(
    'filterOptions',
    const FilterOptions(
      accounts: [],
      cards: [],
      categories: [],
      counterparties: [],
      tags: [],
      transactionTypes: [],
      transactionStatuses: [],
    ),
  );

  @override
  Future<QualitySummary> qualitySummary() async => _pick(
    'qualitySummary',
    const QualitySummary(
      total: 0,
      material: 0,
      errorCount: 0,
      warningCount: 0,
      infoCount: 0,
    ),
  );

  // ---- Fase 3: Dívidas e Cartões ----

  @override
  Future<DebtSummary> debtSummary({required String referenceDate}) async =>
      _pick(
        'debtSummary',
        DebtSummary(
          referenceDate: referenceDate,
          outstandingBalanceCents: 0,
          principalBalanceCents: null,
          breakdownAvailable: false,
          monthInstallmentsCents: 0,
          monthInterestCents: null,
          monthAmortizationCents: null,
          monthFeesCents: null,
          activeContracts: 0,
          upcomingInvoices: 0,
          incomeCommitment: const RegimeRate(
            label: 'Comprometimento da renda',
            percent: null,
            numeratorCents: 0,
            denominatorCents: 0,
          ),
          coverage: const CoverageInfo(
            state: CoverageState.semInformacao,
            since: null,
            accountsWithoutCoverage: [],
          ),
        ),
      );

  @override
  Future<DebtEvolution> debtEvolution({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
    List<String> loanIds = const [],
  }) async => _pick(
    'debtEvolution',
    DebtEvolution(granularity: granularity, contracts: const [], series: const []),
  );

  @override
  Future<DebtComposition> debtComposition({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
    List<String> loanIds = const [],
  }) async => _pick(
    'debtComposition',
    DebtComposition(granularity: granularity, series: const []),
  );

  @override
  Future<DebtFutureSchedule> debtFutureSchedule({
    required String referenceDate,
    int months = 12,
    List<String> loanIds = const [],
  }) async => _pick(
    'debtFutureSchedule',
    DebtFutureSchedule(granularity: TimeGranularity.month, series: const []),
  );

  @override
  Future<DebtCommitment> debtIncomeCommitment({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
  }) async => _pick(
    'debtCommitment',
    DebtCommitment(granularity: granularity, series: const []),
  );

  @override
  Future<FinancialCosts> financialCosts({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
    List<String> loanIds = const [],
  }) async => _pick(
    'financialCosts',
    FinancialCosts(
      granularity: granularity,
      series: const [],
      total: const FinancialCostsTotal(
        interestCents: 0,
        feesCents: 0,
        totalCents: 0,
      ),
      relativeToIncome: const RegimeRate(
        label: 'Custos financeiros / renda',
        percent: null,
        numeratorCents: 0,
        denominatorCents: 0,
      ),
    ),
  );

  @override
  Future<InvoiceEvolution> invoiceEvolution({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
  }) async => _pick(
    'invoiceEvolution',
    InvoiceEvolution(
      granularity: granularity,
      cards: const [],
      series: const [],
    ),
  );

  @override
  Future<InvoiceComposition> invoiceComposition(int invoiceId) async => _pick(
    'invoiceComposition',
    InvoiceComposition(
      invoiceId: invoiceId,
      referenceMonth: '',
      closingDate: '',
      dueDate: '',
      cardName: '',
      status: '',
      previousBalanceCents: 0,
      previousCreditCents: 0,
      purchasesCents: 0,
      chargesCents: 0,
      paymentsCents: 0,
      totalCents: 0,
      carriedToNextCents: 0,
      creditToNextCents: 0,
      balanceCents: 0,
    ),
  );

  @override
  Future<List<InvoiceListItem>> invoices() async =>
      _pick('invoices', const <InvoiceListItem>[]);

  @override
  Future<List<LoanContractSummary>> loanContracts() async =>
      _pick('loanContracts', const <LoanContractSummary>[]);

  @override
  Future<List<LoanInstallment>> loanInstallments(int loanId) async =>
      _pick('loanInstallments', const <LoanInstallment>[]);

  // ---- Fase 4: Despesas, receitas por origem, projeção e alertas ----

  @override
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
  }) async => _pick(
    'expenseComposition',
    CategoryComposition(
      granularity: granularity,
      categories: const [],
      series: const [],
    ),
  );

  @override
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
  }) async => _pick(
    'incomeComposition',
    CategoryComposition(
      granularity: granularity,
      categories: const [],
      series: const [],
    ),
  );

  @override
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
  }) async => _pick(
    'expenseByNature',
    ExpenseNature(granularity: granularity, series: const []),
  );

  @override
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
  }) async => _pick('expenseByCounterparty', const <CounterpartyRanking>[]);

  @override
  Future<List<BudgetVsActual>> budgetVsActual({
    required String start,
    required String end,
  }) async => _pick('budgetVsActual', const <BudgetVsActual>[]);

  @override
  Future<List<UpcomingDue>> upcomingDue({
    required String referenceDate,
    int days = 30,
  }) async => _pick('upcomingDue', const <UpcomingDue>[]);

  @override
  Future<CashFlowForecast> cashFlowForecast({
    required String referenceDate,
    int days = 30,
  }) async => _pick(
    'cashFlowForecast',
    CashFlowForecast(
      referenceDate: referenceDate,
      horizonDays: days,
      estimated: true,
      startingBalanceCents: 0,
      endingBalanceCents: 0,
      minimumBalanceCents: 0,
      totalInflowsCents: 0,
      totalOutflowsCents: 0,
      series: const [],
    ),
  );

  @override
  Future<List<AlertOccurrence>> alerts() async =>
      _pick('alerts', const <AlertOccurrence>[]);

  @override
  Future<List<AlertRule>> alertRules() async =>
      _pick('alertRules', const <AlertRule>[]);

  @override
  Future<List<QualityOccurrence>> qualityOccurrences() async =>
      _pick('qualityOccurrences', const <QualityOccurrence>[]);

  // ---- Fase 6: Patrimônio e reserva de emergência ----

  @override
  Future<NetWorthSummary> netWorthSummary({required String referenceDate}) async =>
      _pick(
        'netWorthSummary',
        NetWorthSummary(
          referenceDate: referenceDate,
          totalAssetsCents: 0,
          totalLiabilitiesCents: 0,
          netWorthCents: 0,
          netWorthVariationCents: null,
          liabilitiesToAssetsPercent: null,
        ),
      );

  @override
  Future<NetWorthEvolution> netWorthEvolution({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
  }) async => _pick(
    'netWorthEvolution',
    NetWorthEvolution(granularity: granularity, series: const []),
  );

  @override
  Future<NetWorthVariation> netWorthVariation({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
  }) async => _pick(
    'netWorthVariation',
    NetWorthVariation(granularity: granularity, series: const []),
  );

  @override
  Future<List<AssetCompositionItem>> assetComposition({
    required String referenceDate,
  }) async => _pick('assetComposition', const <AssetCompositionItem>[]);

  @override
  Future<List<AssetCompositionItem>> liabilityComposition({
    required String referenceDate,
  }) async => _pick('liabilityComposition', const <AssetCompositionItem>[]);

  @override
  Future<EmergencyReserve> emergencyReserve({
    required String referenceDate,
    int horizonMonths = 6,
  }) async => _pick(
    'emergencyReserve',
    EmergencyReserve(
      referenceDate: referenceDate,
      horizonMonths: horizonMonths,
      liquidAssetsCents: 0,
      designatedReserveCents: 0,
      reserveCents: 0,
      reserveSource: 'liquida',
      references: const [],
    ),
  );

  // ---- Fase 7: outliers estatísticos (§19.1) e exportações (§20) ----

  @override
  Future<List<OutlierTransaction>> outliers({
    required String start,
    required String end,
    List<String> accountIds = const [],
    List<String> categoryIds = const [],
    List<String> counterpartyIds = const [],
    List<String> tagIds = const [],
    List<String> transactionTypes = const [],
  }) async => _pick('outliers', const <OutlierTransaction>[]);

  @override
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
  }) async => _pick('exportTransactionsFile', Uint8List(0));
}
