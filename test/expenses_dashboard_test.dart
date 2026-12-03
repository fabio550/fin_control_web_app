import 'package:fin_control_web_app/application/analytics_providers.dart';
import 'package:fin_control_web_app/application/analytics_repository.dart';
import 'package:fin_control_web_app/domain/analytics_models.dart';
import 'package:fin_control_web_app/presentation/widgets/dashboard/expenses_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('modelos da Fase 4 fazem o parsing dos contratos JSON', () {
    final composition = CategoryComposition.fromJson({
      'granularity': 'month',
      'categories': [
        {
          'category_id': 1,
          'category_name': 'Mercado',
          'total_cents': 8000,
          'transaction_count': 2,
        },
        {
          'category_id': null,
          'category_name': 'Sem categoria',
          'total_cents': 2000,
          'transaction_count': 1,
        },
      ],
      'series': [
        {
          'period': '2026-11',
          'bucket_start': '2026-11-01',
          'bucket_end': '2026-11-30',
          'total_cents': 10000,
          'items': [
            {
              'category_id': 1,
              'category_name': 'Mercado',
              'total_cents': 8000,
              'percent': 80.0,
            },
            {
              'category_id': null,
              'category_name': 'Sem categoria',
              'total_cents': 2000,
              'percent': 20.0,
            },
          ],
        },
      ],
    });
    expect(composition.categories.length, 2);
    expect(composition.categories[1].categoryName, 'Sem categoria');
    expect(composition.series[0].totalCents, 10000);
    expect(composition.series[0].items[0].percent, 80.0);

    final forecast = CashFlowForecast.fromJson({
      'reference_date': '2026-11-18',
      'horizon_days': 30,
      'estimated': true,
      'starting_balance_cents': 100000,
      'ending_balance_cents': 75000,
      'minimum_balance_cents': 75000,
      'total_inflows_cents': 10000,
      'total_outflows_cents': 35000,
      'series': [
        {
          'date': '2026-11-18',
          'balance_cents': 100000,
          'inflows_cents': 0,
          'outflows_cents': 0,
        },
      ],
    });
    expect(forecast.estimated, isTrue);
    expect(forecast.minimumBalanceCents, 75000);
    expect(forecast.series.length, 1);

    final alert = AlertOccurrence.fromJson({
      'id': 1,
      'rule_type': 'saldo_projetado_negativo',
      'severity': 'error',
      'message': 'Saldo projetado negativo',
      'status': 'open',
      'detected_at': '2026-11-18',
    });
    expect(alert.ruleType, 'saldo_projetado_negativo');
    expect(alert.severity, 'error');
  });

  testWidgets('aba Despesas renderiza os gráficos §7.2–§7.6', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          analyticsRepositoryProvider.overrideWithValue(_ExpensesRepository()),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: ExpensesSection()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Total de despesas'), findsOneWidget);
    expect(find.text('Despesas por categoria'), findsOneWidget);
    expect(find.text('Evolução das despesas por categoria'), findsOneWidget);
    expect(
      find.text('Composição das despesas por categoria'),
      findsOneWidget,
    );
    expect(find.text('Orçado × realizado'), findsOneWidget);
    expect(
      find.text('Estabelecimentos com maiores despesas'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}

class _ExpensesRepository implements AnalyticsRepository {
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
  }) async => CategoryComposition(
    granularity: granularity,
    categories: const [
      CompositionCategory(
        categoryId: 1,
        categoryName: 'Mercado',
        totalCents: 8000,
        transactionCount: 2,
      ),
      CompositionCategory(
        categoryId: null,
        categoryName: 'Sem categoria',
        totalCents: 2000,
        transactionCount: 1,
      ),
    ],
    series: const [
      CompositionPoint(
        period: '2026-11',
        bucketStart: '2026-11-01',
        bucketEnd: '2026-11-30',
        totalCents: 10000,
        items: [
          CompositionItem(
            categoryId: 1,
            categoryName: 'Mercado',
            totalCents: 8000,
            percent: 80.0,
          ),
          CompositionItem(
            categoryId: null,
            categoryName: 'Sem categoria',
            totalCents: 2000,
            percent: 20.0,
          ),
        ],
      ),
    ],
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
  }) async => ExpenseNature(
    granularity: granularity,
    series: const [
      ExpenseNaturePoint(
        period: '2026-11',
        bucketStart: '2026-11-01',
        bucketEnd: '2026-11-30',
        fixedCents: 2000,
        variableCents: 8000,
      ),
    ],
  );

  @override
  Future<List<BudgetVsActual>> budgetVsActual({
    required String start,
    required String end,
  }) async => const [
    BudgetVsActual(
      budgetId: 1,
      categoryId: 1,
      categoryName: 'Mercado',
      limitCents: 10000,
      actualCents: 8000,
      differenceCents: 2000,
      executionPercent: 80.0,
      alertThresholdPercent: 80,
    ),
  ];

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
  }) async => const [
    CounterpartyRanking(
      counterpartyName: 'Mercado X',
      totalCents: 5000,
      transactionCount: 2,
      avgTicketCents: 2500,
    ),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
