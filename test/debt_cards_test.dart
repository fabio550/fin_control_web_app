import 'package:fin_control_web_app/application/analytics_providers.dart';
import 'package:fin_control_web_app/application/analytics_repository.dart';
import 'package:fin_control_web_app/domain/analytics_models.dart';
import 'package:fin_control_web_app/domain/dashboard_filters.dart';
import 'package:fin_control_web_app/presentation/widgets/dashboard/debt_cards_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('modelos de dívida fazem o parsing dos contratos JSON', () {
    final summary = DebtSummary.fromJson({
      'reference_date': '2026-11-18',
      'outstanding_balance_cents': 21274457,
      'principal_balance_cents': null,
      'breakdown_available': false,
      'month_installments_cents': 388832,
      'month_interest_cents': null,
      'month_amortization_cents': null,
      'month_fees_cents': null,
      'active_contracts': 7,
      'upcoming_invoices': 0,
      'income_commitment': {
        'label': 'Comprometimento da renda',
        'percent': 50.51,
        'numerator_cents': 388832,
        'denominator_cents': 769844,
      },
      'coverage': {
        'state': 'com_dados',
        'since': '2021-02-02',
        'accounts_without_coverage': [],
      },
    });
    expect(summary.outstandingBalanceCents, 21274457);
    expect(summary.principalBalanceCents, isNull);
    expect(summary.breakdownAvailable, isFalse);
    expect(summary.monthInterestCents, isNull);

    final composition = DebtComposition.fromJson({
      'granularity': 'month',
      'series': [
        {
          'period': '2026-01',
          'bucket_start': '2026-01-01',
          'bucket_end': '2026-01-31',
          'amortization_cents': 30000,
          'interest_cents': 4000,
          'fees_cents': 0,
          'total_cents': 34000,
          'origem': 'informado',
          'interest_percent': 11.76,
        },
        {
          'period': '2026-02',
          'bucket_start': '2026-02-01',
          'bucket_end': '2026-02-28',
          'amortization_cents': 0,
          'interest_cents': 0,
          'fees_cents': 0,
          'total_cents': 37000,
          'origem': 'nao_informado',
          'interest_percent': 0.0,
        },
      ],
    });
    expect(composition.series[0].origem, DebtOrigem.informado);
    expect(composition.series[1].origem, DebtOrigem.naoInformado);

    final installment = LoanInstallment.fromJson({
      'installment_id': 1,
      'installment_number': 1,
      'due_date': '2026-01-15',
      'installment_total_cents': 34000,
      'principal_cents': 30000,
      'interest_cents': 4000,
      'fees_cents': 0,
      'origem': 'informado',
      'installment_status': 'paid',
      'is_paid': 1,
      'paid_date': '2026-01-20',
      'loan_id': 1,
      'loan_name': 'Empréstimo',
      'institution': '',
    });
    expect(installment.isPaid, 1);
    expect(installment.paidDate, '2026-01-20');
  });

  test('DebtQuery tem igualdade por valor e deriva dos filtros', () {
    const filters = DashboardFilterState(
      regime: AnalyticsRegime.competencia,
      start: '2026-01-01',
      end: '2026-12-31',
      granularity: TimeGranularity.month,
      comparison: ComparisonMode.none,
    );
    final a = DebtQuery.fromFilters(filters, loanIds: const ['2', '1']);
    final b = DebtQuery.fromFilters(filters, loanIds: const ['1', '2']);
    expect(a, equals(b));
    expect(a.hashCode, b.hashCode);
    expect(a.loanIds, ['1', '2']);

    final c = DebtQuery.fromFilters(filters, loanIds: const ['3']);
    expect(a == c, isFalse);
  });

  testWidgets('aba Dívidas e Cartões renderiza indicadores e gráficos', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          analyticsRepositoryProvider.overrideWithValue(_DebtRepository()),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: DebtCardsSection()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Saldo devedor total'), findsOneWidget);
    expect(find.text('Prestações do mês'), findsOneWidget);
    expect(find.text('Comprometimento da renda'), findsOneWidget);
    expect(find.text('Evolução do endividamento'), findsOneWidget);
    expect(find.text('Juros e amortização das prestações'), findsOneWidget);
    expect(find.text('Compromissos futuros com dívidas'), findsOneWidget);
    expect(find.text('Evolução das faturas'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _DebtRepository implements AnalyticsRepository {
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
    contracts: const [
      DebtContractOption(id: 1, name: 'Empréstimo', institution: ''),
    ],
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
    series: [
      DebtFuturePoint(
        period: '2026-12',
        bucketStart: '2026-12-01',
        installmentsCents: 30000,
      ),
    ],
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

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
