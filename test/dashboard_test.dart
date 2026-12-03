import 'package:fin_control_web_app/application/analytics_providers.dart';
import 'package:fin_control_web_app/application/analytics_repository.dart';
import 'package:fin_control_web_app/domain/analytics_models.dart';
import 'package:fin_control_web_app/presentation/pages/dashboard_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeRepository implements AnalyticsRepository {
  AnalyticsRegime? lastFlowsRegime;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<BalancePosition> balance() async => const BalancePosition(
    balanceCents: 123456,
    accountCount: 2,
    referenceDate: '2026-11-17',
    coverage: CoverageInfo(
      state: CoverageState.comDados,
      since: '2026-01-01',
      accountsWithoutCoverage: [],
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
  }) async {
    lastFlowsRegime = regime;
    return FlowSummary(
      regime: regime.apiValue,
      incomeCents: 100000,
      expenseCents: 60000,
      resultCents: 40000,
      rate: const RegimeRate(
        label: 'Taxa de resultado econômico',
        percent: 40.0,
        numeratorCents: 40000,
        denominatorCents: 100000,
      ),
      coverage: const CoverageInfo(
        state: CoverageState.comDados,
        since: null,
        accountsWithoutCoverage: [],
      ),
    );
  }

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
  }) async => [
    const FlowSeriesPoint(
      period: '2026-11',
      bucketStart: '2026-11-01',
      bucketEnd: '2026-11-30',
      incomeCents: 100000,
      expenseCents: 60000,
      resultCents: 40000,
      coverage: CoverageInfo(
        state: CoverageState.comDados,
        since: null,
        accountsWithoutCoverage: [],
      ),
    ),
  ];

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
  }) async => FlowSeries(
    granularity: granularity,
    series: const [
      FlowSeriesPoint(
        period: '2026-11',
        bucketStart: '2026-11-01',
        bucketEnd: '2026-11-30',
        incomeCents: 100000,
        expenseCents: 60000,
        resultCents: 40000,
        coverage: CoverageInfo(
          state: CoverageState.comDados,
          since: null,
          accountsWithoutCoverage: [],
        ),
      ),
    ],
  );

  @override
  Future<List<BalancePoint>> balanceEvolution({
    required String start,
    required String end,
    List<String> accountIds = const [],
  }) async => const [
    BalancePoint(
      period: '2026-11',
      monthEnd: '2026-11-30',
      balanceCents: 123456,
      coverage: CoverageInfo(
        state: CoverageState.comDados,
        since: null,
        accountsWithoutCoverage: [],
      ),
    ),
  ];

  @override
  Future<BalanceSeries> balanceSeries({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
    ComparisonMode comparison = ComparisonMode.none,
    List<String> accountIds = const [],
  }) async => BalanceSeries(
    granularity: granularity,
    accounts: const [BalanceAccount(id: 1, name: 'CC')],
    series: const [
      BalanceSeriesPoint(
        period: '2026-11',
        bucketEnd: '2026-11-30',
        balanceCents: 123456,
        coverage: CoverageInfo(
          state: CoverageState.comDados,
          since: null,
          accountsWithoutCoverage: [],
        ),
        accounts: [BalanceAccountPoint(id: 1, name: 'CC', balanceCents: 123456)],
      ),
    ],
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
  }) async => const [
    CategoryBreakdown(
      categoryId: 1,
      categoryName: 'Alimentação',
      totalCents: 30000,
      percent: 50.0,
      transactionCount: 3,
    ),
  ];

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
  }) async => const [];

  @override
  Future<FilterOptions> filterOptions() async => const FilterOptions(
    accounts: [],
    cards: [],
    categories: [],
    counterparties: [],
    tags: [],
    transactionTypes: [],
    transactionStatuses: [],
  );

  @override
  Future<QualitySummary> qualitySummary() async => const QualitySummary(
    total: 0,
    material: 0,
    errorCount: 0,
    warningCount: 0,
    infoCount: 0,
  );

  @override
  Future<DebtSummary> debtSummary({required String referenceDate}) async =>
      DebtSummary(
        referenceDate: referenceDate,
        outstandingBalanceCents: 500000,
        principalBalanceCents: 400000,
        breakdownAvailable: true,
        monthInstallmentsCents: 30000,
        monthInterestCents: 5000,
        monthAmortizationCents: 25000,
        monthFeesCents: 0,
        activeContracts: 2,
        upcomingInvoices: 1,
        incomeCommitment: const RegimeRate(
          label: 'Comprometimento da renda',
          percent: 20.0,
          numeratorCents: 30000,
          denominatorCents: 150000,
        ),
        coverage: const CoverageInfo(
          state: CoverageState.comDados,
          since: null,
          accountsWithoutCoverage: [],
        ),
      );

  @override
  Future<DebtEvolution> debtEvolution({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
    List<String> loanIds = const [],
  }) async => DebtEvolution(
    granularity: granularity,
    contracts: const [DebtContractOption(id: 1, name: 'Empréstimo', institution: '')],
    series: const [
      DebtBalancePoint(
        period: '2026-11',
        bucketEnd: '2026-11-30',
        balanceCents: 500000,
        scheduledBalanceCents: 480000,
        coverage: CoverageInfo(
          state: CoverageState.comDados,
          since: null,
          accountsWithoutCoverage: [],
        ),
        byContract: [],
      ),
    ],
  );

  @override
  Future<DebtComposition> debtComposition({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
    List<String> loanIds = const [],
  }) async => DebtComposition(
    granularity: granularity,
    series: const [
      DebtCompositionPoint(
        period: '2026-11',
        bucketStart: '2026-11-01',
        bucketEnd: '2026-11-30',
        amortizationCents: 25000,
        interestCents: 5000,
        feesCents: 0,
        totalCents: 30000,
        origem: DebtOrigem.informado,
        interestPercent: 16.67,
      ),
    ],
  );

  @override
  Future<DebtFutureSchedule> debtFutureSchedule({
    required String referenceDate,
    int months = 12,
    List<String> loanIds = const [],
  }) async => const DebtFutureSchedule(
    granularity: TimeGranularity.month,
    series: [DebtFuturePoint(period: '2026-12', bucketStart: '2026-12-01', installmentsCents: 30000)],
  );

  @override
  Future<DebtCommitment> debtIncomeCommitment({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
  }) async => DebtCommitment(
    granularity: granularity,
    series: const [
      DebtCommitmentPoint(
        period: '2026-11',
        installmentsCents: 30000,
        referenceIncomeCents: 150000,
        commitmentPercent: 20.0,
      ),
    ],
  );

  @override
  Future<FinancialCosts> financialCosts({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
    List<String> loanIds = const [],
  }) async => const FinancialCosts(
    granularity: TimeGranularity.month,
    series: [],
    total: FinancialCostsTotal(interestCents: 5000, feesCents: 0, totalCents: 5000),
    relativeToIncome: RegimeRate(
      label: 'Custos financeiros / renda',
      percent: 3.33,
      numeratorCents: 5000,
      denominatorCents: 150000,
    ),
  );

  @override
  Future<InvoiceEvolution> invoiceEvolution({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
  }) async => InvoiceEvolution(
    granularity: granularity,
    cards: const [InvoiceCardOption(id: 2, name: 'Cartão')],
    series: const [
      InvoiceEvolutionPoint(
        period: '2026-11',
        purchasesCents: 50000,
        paymentsCents: 45000,
        balanceCents: 50000,
      ),
    ],
  );

  @override
  Future<InvoiceComposition> invoiceComposition(int invoiceId) async =>
      InvoiceComposition(
        invoiceId: invoiceId,
        referenceMonth: '2026-11',
        closingDate: '2026-11-05',
        dueDate: '2026-11-10',
        cardName: 'Cartão',
        status: 'open',
        previousBalanceCents: 0,
        previousCreditCents: 0,
        purchasesCents: 50000,
        chargesCents: 0,
        paymentsCents: 45000,
        totalCents: 50000,
        carriedToNextCents: 5000,
        creditToNextCents: 0,
        balanceCents: 50000,
      );

  @override
  Future<List<InvoiceListItem>> invoices() async => const [
    InvoiceListItem(
      invoiceId: 1,
      referenceMonth: '2026-11',
      cardName: 'Cartão',
      closingDate: '2026-11-05',
      dueDate: '2026-11-10',
      totalCents: 50000,
      status: 'open',
    ),
  ];

  @override
  Future<List<LoanContractSummary>> loanContracts() async => const [
    LoanContractSummary(
      id: 1,
      name: 'Empréstimo',
      accountId: 1,
      type: 'personal_loan',
      status: 'active',
      totalAmountCents: 100000,
      totalInstallments: 3,
      outstandingBalanceCents: 500000,
      principalBalanceCents: 400000,
      paidInstallments: 1,
    ),
  ];

  @override
  Future<List<LoanInstallment>> loanInstallments(int loanId) async => const [
    LoanInstallment(
      installmentId: 1,
      installmentNumber: 1,
      dueDate: '2026-11-15',
      installmentTotalCents: 30000,
      principalCents: 25000,
      interestCents: 5000,
      feesCents: 0,
      origem: 'informado',
      installmentStatus: 'pending',
      isPaid: 0,
      paidDate: null,
      loanId: 1,
      loanName: 'Empréstimo',
      institution: '',
    ),
  ];
}

void main() {
  test('modelos tipados fazem o parsing dos contratos JSON', () {
    final flow = FlowSummary.fromJson({
      'regime': 'competencia',
      'income_cents': 100000,
      'expense_cents': 60000,
      'result_cents': 40000,
      'rate': {
        'label': 'Taxa de resultado econômico',
        'percent': 40.0,
        'numerator_cents': 40000,
        'denominator_cents': 100000,
      },
      'coverage': {
        'state': 'com_dados',
        'since': '2026-01-01',
        'accounts_without_coverage': [],
      },
    });
    expect(flow.incomeCents, 100000);
    expect(flow.resultCents, 40000);
    expect(flow.rate.isCalculable, isTrue);
    expect(flow.coverage.state, CoverageState.comDados);
    expect(flow.comparison, isNull);

    final series = FlowSeries.fromJson({
      'granularity': 'month',
      'series': [
        {
          'period': '2026-11',
          'bucket_start': '2026-11-01',
          'bucket_end': '2026-11-30',
          'income_cents': 100000,
          'expense_cents': 60000,
          'result_cents': 40000,
          'coverage': {
            'state': 'com_dados',
            'since': null,
            'accounts_without_coverage': [],
          },
        },
      ],
      'comparison': null,
    });
    expect(series.granularity, TimeGranularity.month);
    expect(series.series.single.resultCents, 40000);
  });

  test('mudança de regime propaga à chave de fluxo e ao repositório', () async {
    final repository = _FakeRepository();
    final container = ProviderContainer(
      overrides: [analyticsRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);

    var query = container.read(flowQueryProvider);
    await container.read(flowsProvider(query).future);
    expect(repository.lastFlowsRegime, AnalyticsRegime.competencia);

    container.read(dashboardFiltersProvider.notifier).setRegime(
          AnalyticsRegime.caixa,
        );
    query = container.read(flowQueryProvider);
    expect(query.regime, AnalyticsRegime.caixa);
    await container.read(flowsProvider(query).future);
    expect(repository.lastFlowsRegime, AnalyticsRegime.caixa);
  });

  testWidgets('dashboard exibe KPIs com posição identificada e taxa', (
    tester,
  ) async {
    final repository = _FakeRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          analyticsRepositoryProvider.overrideWithValue(repository),
        ],
        child: const MaterialApp(home: Scaffold(body: DashboardPage(onImport: _noop))),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Visão Geral'), findsWidgets);
    expect(find.text('Saldo disponível'), findsOneWidget);
    expect(find.text('Receitas'), findsWidgets);
    expect(find.text('Despesas'), findsWidgets);
    expect(find.text('Resultado'), findsOneWidget);
    expect(find.textContaining('Posição em 17/11/2026'), findsOneWidget);
    expect(find.textContaining('Taxa de resultado econômico'), findsOneWidget);
    expect(find.text('R\$ 1.234,56'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dashboard troca para a aba Fluxo de Caixa', (tester) async {
    final repository = _FakeRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          analyticsRepositoryProvider.overrideWithValue(repository),
        ],
        child: const MaterialApp(home: Scaffold(body: DashboardPage(onImport: _noop))),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Fluxo de Caixa'));
    await tester.pumpAndSettle();

    expect(find.text('Evolução do fluxo de caixa'), findsOneWidget);
    expect(find.text('Evolução do saldo disponível'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

void _noop() {}
