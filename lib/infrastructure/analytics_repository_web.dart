import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import '../application/analytics_repository.dart';
import '../domain/analytics_models.dart';

extension type _Options._(JSObject _) implements JSObject {
  external factory _Options({String method});
}

extension type _Response(JSObject _) implements JSObject {
  external bool get ok;
  external JSPromise<JSString> text();
  external JSPromise<JSArrayBuffer> arrayBuffer();
}

@JS('fetch')
external JSPromise<_Response> _fetch(String url, _Options options);

/// Cliente web do analytics, consumindo os endpoints `/analytics/*`.
class LocalAnalyticsRepository implements AnalyticsRepository {
  static const _base = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8000',
  );

  Future<dynamic> _get(String path, [Map<String, String>? query]) async {
    final uri = Uri.parse('$_base$path').replace(
      queryParameters: query == null
          ? null
          : {
              for (final entry in query.entries)
                if (entry.value.isNotEmpty) entry.key: entry.value,
            },
    );
    final response = await _fetch(
      uri.toString(),
      _Options(method: 'GET'),
    ).toDart.timeout(const Duration(seconds: 20));
    final body = (await response.text().toDart).toDart;
    if (!response.ok) {
      throw FormatException(_errorDetail(body));
    }
    return jsonDecode(body);
  }

  Future<Uint8List> _getBytes(String path, [Map<String, String>? query]) async {
    final uri = Uri.parse('$_base$path').replace(
      queryParameters: query == null
          ? null
          : {
              for (final entry in query.entries)
                if (entry.value.isNotEmpty) entry.key: entry.value,
            },
    );
    final response = await _fetch(
      uri.toString(),
      _Options(method: 'GET'),
    ).toDart.timeout(const Duration(seconds: 30));
    if (!response.ok) {
      final body = (await response.text().toDart).toDart;
      throw FormatException(_errorDetail(body));
    }
    final buffer = (await response.arrayBuffer().toDart).toDart;
    return buffer.asUint8List();
  }

  String _errorDetail(String body) {
    try {
      final data = jsonDecode(body);
      if (data is Map<String, dynamic> && data['detail'] is String) {
        return data['detail'] as String;
      }
    } on FormatException {
      // Corpo não-JSON: usa a mensagem padrão abaixo.
    }
    return 'Não foi possível acessar a camada de analytics.';
  }

  static String _csv(List<String> values) => values.join(',');

  @override
  Future<BalancePosition> balance() async =>
      BalancePosition.fromJson(await _get('/analytics/balance'));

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
  }) async => FlowSummary.fromJson(
    await _get('/analytics/flows', {
      'regime': regime.apiValue,
      'start': start,
      'end': end,
      'comparison': comparison.apiValue,
      'account_ids': _csv(accountIds),
      'category_ids': _csv(categoryIds),
      'counterparty_ids': _csv(counterpartyIds),
      'tag_ids': _csv(tagIds),
      'types': _csv(transactionTypes),
      'statuses': _csv(transactionStatuses),
    }),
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
  }) async => [
    for (final item in await _get('/analytics/flow-evolution', {
      'regime': regime.apiValue,
      'start': start,
      'end': end,
      'granularity': granularity.apiValue,
      'account_ids': _csv(accountIds),
      'category_ids': _csv(categoryIds),
      'counterparty_ids': _csv(counterpartyIds),
      'tag_ids': _csv(tagIds),
      'types': _csv(transactionTypes),
      'statuses': _csv(transactionStatuses),
    }) as List)
      FlowSeriesPoint.fromJson(item as Map<String, dynamic>),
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
  }) async => FlowSeries.fromJson(
    await _get('/analytics/flow-series', {
      'regime': regime.apiValue,
      'start': start,
      'end': end,
      'granularity': granularity.apiValue,
      'comparison': comparison.apiValue,
      'account_ids': _csv(accountIds),
      'category_ids': _csv(categoryIds),
      'counterparty_ids': _csv(counterpartyIds),
      'tag_ids': _csv(tagIds),
      'types': _csv(transactionTypes),
      'statuses': _csv(transactionStatuses),
    }),
  );

  @override
  Future<List<BalancePoint>> balanceEvolution({
    required String start,
    required String end,
    List<String> accountIds = const [],
  }) async => [
    for (final item in await _get('/analytics/balance-evolution', {
      'start': start,
      'end': end,
      'account_ids': _csv(accountIds),
    }) as List)
      BalancePoint.fromJson(item as Map<String, dynamic>),
  ];

  @override
  Future<BalanceSeries> balanceSeries({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
    ComparisonMode comparison = ComparisonMode.none,
    List<String> accountIds = const [],
  }) async => BalanceSeries.fromJson(
    await _get('/analytics/balance-series', {
      'start': start,
      'end': end,
      'granularity': granularity.apiValue,
      'comparison': comparison.apiValue,
      'account_ids': _csv(accountIds),
    }),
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
  }) async => [
    for (final item in await _get('/analytics/expense-by-category', {
      'start': start,
      'end': end,
      'account_ids': _csv(accountIds),
      'category_ids': _csv(categoryIds),
      'counterparty_ids': _csv(counterpartyIds),
      'tag_ids': _csv(tagIds),
      'types': _csv(transactionTypes),
      'statuses': _csv(transactionStatuses),
    }) as List)
      CategoryBreakdown.fromJson(item as Map<String, dynamic>),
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
  }) async => [
    for (final item in await _get('/analytics/transactions', {
      'start': start,
      'end': end,
      'type': type ?? '',
      'category_id': categoryId ?? '',
      'account_ids': _csv(accountIds),
      'counterparty_ids': _csv(counterpartyIds),
      'tag_ids': _csv(tagIds),
      'types': _csv(transactionTypes),
      'statuses': _csv(transactionStatuses),
    }) as List)
      TransactionRow.fromJson(item as Map<String, dynamic>),
  ];

  @override
  Future<FilterOptions> filterOptions() async =>
      FilterOptions.fromJson(await _get('/analytics/filter-options'));

  @override
  Future<QualitySummary> qualitySummary() async =>
      QualitySummary.fromJson(await _get('/analytics/quality-summary'));

  // ---- Fase 3: Dívidas e Cartões ----

  @override
  Future<DebtSummary> debtSummary({required String referenceDate}) async =>
      DebtSummary.fromJson(await _get('/analytics/debt-summary', {
        'reference_date': referenceDate,
      }));

  @override
  Future<DebtEvolution> debtEvolution({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
    List<String> loanIds = const [],
  }) async => DebtEvolution.fromJson(await _get('/analytics/debt-evolution', {
    'start': start,
    'end': end,
    'granularity': granularity.apiValue,
    'loan_ids': _csv(loanIds),
  }));

  @override
  Future<DebtComposition> debtComposition({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
    List<String> loanIds = const [],
  }) async => DebtComposition.fromJson(await _get('/analytics/debt-composition', {
    'start': start,
    'end': end,
    'granularity': granularity.apiValue,
    'loan_ids': _csv(loanIds),
  }));

  @override
  Future<DebtFutureSchedule> debtFutureSchedule({
    required String referenceDate,
    int months = 12,
    List<String> loanIds = const [],
  }) async => DebtFutureSchedule.fromJson(
    await _get('/analytics/debt-future-schedule', {
      'reference_date': referenceDate,
      'months': '$months',
      'loan_ids': _csv(loanIds),
    }),
  );

  @override
  Future<DebtCommitment> debtIncomeCommitment({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
  }) async => DebtCommitment.fromJson(
    await _get('/analytics/debt-income-commitment', {
      'start': start,
      'end': end,
      'granularity': granularity.apiValue,
    }),
  );

  @override
  Future<FinancialCosts> financialCosts({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
    List<String> loanIds = const [],
  }) async => FinancialCosts.fromJson(await _get('/analytics/financial-costs', {
    'start': start,
    'end': end,
    'granularity': granularity.apiValue,
    'loan_ids': _csv(loanIds),
  }));

  @override
  Future<InvoiceEvolution> invoiceEvolution({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
  }) async => InvoiceEvolution.fromJson(await _get('/analytics/invoice-evolution', {
    'start': start,
    'end': end,
    'granularity': granularity.apiValue,
  }));

  @override
  Future<InvoiceComposition> invoiceComposition(int invoiceId) async =>
      InvoiceComposition.fromJson(
        await _get('/analytics/invoice-composition', {'invoice_id': '$invoiceId'}),
      );

  @override
  Future<List<InvoiceListItem>> invoices() async => [
    for (final item in await _get('/analytics/invoices') as List)
      InvoiceListItem.fromJson(item as Map<String, dynamic>),
  ];

  @override
  Future<List<LoanContractSummary>> loanContracts() async => [
    for (final item in await _get('/analytics/loan-contracts') as List)
      LoanContractSummary.fromJson(item as Map<String, dynamic>),
  ];

  @override
  Future<List<LoanInstallment>> loanInstallments(int loanId) async => [
    for (final item
        in await _get('/analytics/loan-installments', {'loan_id': '$loanId'})
            as List)
      LoanInstallment.fromJson(item as Map<String, dynamic>),
  ];

  // ---- Fase 4: Despesas, receitas por origem, projeção e alertas ----

  Map<String, String> _flowFilterParams(
    String start,
    String end,
    TimeGranularity granularity,
    List<String> accountIds,
    List<String> categoryIds,
    List<String> counterpartyIds,
    List<String> tagIds,
    List<String> transactionTypes,
    List<String> transactionStatuses,
  ) =>
      {
        'start': start,
        'end': end,
        'granularity': granularity.apiValue,
        'account_ids': _csv(accountIds),
        'category_ids': _csv(categoryIds),
        'counterparty_ids': _csv(counterpartyIds),
        'tag_ids': _csv(tagIds),
        'types': _csv(transactionTypes),
        'statuses': _csv(transactionStatuses),
      };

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
  }) async => CategoryComposition.fromJson(
    await _get('/analytics/expense-composition', _flowFilterParams(
      start, end, granularity, accountIds, categoryIds, counterpartyIds,
      tagIds, transactionTypes, transactionStatuses,
    )),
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
  }) async => CategoryComposition.fromJson(
    await _get('/analytics/income-composition', _flowFilterParams(
      start, end, granularity, accountIds, categoryIds, counterpartyIds,
      tagIds, transactionTypes, transactionStatuses,
    )),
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
  }) async => ExpenseNature.fromJson(
    await _get('/analytics/expense-by-nature', _flowFilterParams(
      start, end, granularity, accountIds, categoryIds, counterpartyIds,
      tagIds, transactionTypes, transactionStatuses,
    )),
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
  }) async => [
    for (final item in await _get('/analytics/expense-by-counterparty', {
      ..._flowFilterParams(
        start, end, TimeGranularity.month, accountIds, categoryIds,
        counterpartyIds, tagIds, transactionTypes, transactionStatuses,
      ),
      'limit': '$limit',
    }) as List)
      CounterpartyRanking.fromJson(item as Map<String, dynamic>),
  ];

  @override
  Future<List<BudgetVsActual>> budgetVsActual({
    required String start,
    required String end,
  }) async => [
    for (final item in await _get('/analytics/budget-vs-actual', {
      'start': start,
      'end': end,
    }) as List)
      BudgetVsActual.fromJson(item as Map<String, dynamic>),
  ];

  @override
  Future<List<UpcomingDue>> upcomingDue({
    required String referenceDate,
    int days = 30,
  }) async => [
    for (final item in await _get('/analytics/upcoming-due', {
      'reference_date': referenceDate,
      'days': '$days',
    }) as List)
      UpcomingDue.fromJson(item as Map<String, dynamic>),
  ];

  @override
  Future<CashFlowForecast> cashFlowForecast({
    required String referenceDate,
    int days = 30,
  }) async => CashFlowForecast.fromJson(
    await _get('/analytics/cash-flow-forecast', {
      'reference_date': referenceDate,
      'days': '$days',
    }),
  );

  @override
  Future<List<AlertOccurrence>> alerts() async => [
    for (final item in await _get('/analytics/alerts') as List)
      AlertOccurrence.fromJson(item as Map<String, dynamic>),
  ];

  @override
  Future<List<AlertRule>> alertRules() async => [
    for (final item in await _get('/analytics/alert-rules') as List)
      AlertRule.fromJson(item as Map<String, dynamic>),
  ];

  @override
  Future<List<QualityOccurrence>> qualityOccurrences() async => [
    for (final item in await _get('/analytics/quality-occurrences') as List)
      QualityOccurrence.fromJson(item as Map<String, dynamic>),
  ];

  // ---- Fase 6: Patrimônio e reserva de emergência ----

  @override
  Future<NetWorthSummary> netWorthSummary({required String referenceDate}) async =>
      NetWorthSummary.fromJson(await _get('/analytics/net-worth-summary', {
        'reference_date': referenceDate,
      }));

  @override
  Future<NetWorthEvolution> netWorthEvolution({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
  }) async => NetWorthEvolution.fromJson(
    await _get('/analytics/net-worth-evolution', {
      'start': start,
      'end': end,
      'granularity': granularity.apiValue,
    }),
  );

  @override
  Future<NetWorthVariation> netWorthVariation({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
  }) async => NetWorthVariation.fromJson(
    await _get('/analytics/net-worth-variation', {
      'start': start,
      'end': end,
      'granularity': granularity.apiValue,
    }),
  );

  @override
  Future<List<AssetCompositionItem>> assetComposition({
    required String referenceDate,
  }) async => [
    for (final item in await _get('/analytics/asset-composition', {
      'reference_date': referenceDate,
    }) as List)
      AssetCompositionItem.fromJson(item as Map<String, dynamic>),
  ];

  @override
  Future<List<AssetCompositionItem>> liabilityComposition({
    required String referenceDate,
  }) async => [
    for (final item in await _get('/analytics/liability-composition', {
      'reference_date': referenceDate,
    }) as List)
      AssetCompositionItem.fromJson(item as Map<String, dynamic>),
  ];

  @override
  Future<EmergencyReserve> emergencyReserve({
    required String referenceDate,
    int horizonMonths = 6,
  }) async => EmergencyReserve.fromJson(
    await _get('/analytics/emergency-reserve', {
      'reference_date': referenceDate,
      'horizon_months': '$horizonMonths',
    }),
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
  }) async {
    final data = await _get('/analytics/outliers', {
      'start': start,
      'end': end,
      'account_ids': _csv(accountIds),
      'category_ids': _csv(categoryIds),
      'counterparty_ids': _csv(counterpartyIds),
      'tag_ids': _csv(tagIds),
      'types': _csv(transactionTypes),
    }) as Map<String, dynamic>;
    return [
      for (final item in data['items'] as List? ?? const [])
        OutlierTransaction.fromJson(item as Map<String, dynamic>),
    ];
  }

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
  }) async => _getBytes('/analytics/export/transactions.$format', {
    'start': start,
    'end': end,
    'account_ids': _csv(accountIds),
    'category_ids': _csv(categoryIds),
    'counterparty_ids': _csv(counterpartyIds),
    'tag_ids': _csv(tagIds),
    'types': _csv(transactionTypes),
    'statuses': _csv(transactionStatuses),
  });
}
