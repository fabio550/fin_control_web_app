part of '../analytics_models.dart';

/// Regimes de apuração (§4.4).
enum AnalyticsRegime {
  competencia('competencia', 'Competência'),
  caixa('caixa', 'Caixa');

  const AnalyticsRegime(this.apiValue, this.label);

  final String apiValue;
  final String label;
}

/// Estado de cobertura de um período (§12.7).
enum CoverageState {
  comDados('com_dados'),
  zeroConfirmado('zero_confirmado'),
  semInformacao('sem_informacao'),
  parcial('parcial');

  const CoverageState(this.apiValue);

  final String apiValue;

  static CoverageState fromJson(Object? value) => CoverageState.values
      .firstWhere((state) => state.apiValue == value, orElse: () => comDados);
}

class CoverageInfo {
  const CoverageInfo({
    required this.state,
    required this.since,
    required this.accountsWithoutCoverage,
  });

  factory CoverageInfo.fromJson(Map<String, dynamic> json) => CoverageInfo(
    state: CoverageState.fromJson(json['state']),
    since: json['since'] as String?,
    accountsWithoutCoverage:
        (json['accounts_without_coverage'] as List? ?? const [])
            .cast<String>(),
  );

  final CoverageState state;
  final String? since;
  final List<String> accountsWithoutCoverage;
}

/// KPI 1 — Saldo disponível (posição na data de referência, §5.2).
class BalancePosition {
  const BalancePosition({
    required this.balanceCents,
    required this.accountCount,
    required this.referenceDate,
    required this.coverage,
  });

  factory BalancePosition.fromJson(Map<String, dynamic> json) =>
      BalancePosition(
        balanceCents: json['balance_cents'] as int,
        accountCount: json['account_count'] as int,
        referenceDate: json['reference_date'] as String,
        coverage: CoverageInfo.fromJson(
          json['coverage'] as Map<String, dynamic>,
        ),
      );

  final int balanceCents;
  final int accountCount;
  final String referenceDate;
  final CoverageInfo coverage;
}

/// Taxa do regime ativo (resultado econômico ou superávit de caixa, §5.2).
class RegimeRate {
  const RegimeRate({
    required this.label,
    required this.percent,
    required this.numeratorCents,
    required this.denominatorCents,
  });

  factory RegimeRate.fromJson(Map<String, dynamic> json) => RegimeRate(
    label: json['label'] as String,
    percent: (json['percent'] as num?)?.toDouble(),
    numeratorCents: json['numerator_cents'] as int,
    denominatorCents: json['denominator_cents'] as int,
  );

  final String label;
  final double? percent;
  final int numeratorCents;
  final int denominatorCents;

  bool get isCalculable => percent != null;
}

/// KPIs 2–4 — Receitas, despesas e resultado do período (fluxos, §5.2).
class FlowSummary {
  const FlowSummary({
    required this.regime,
    required this.incomeCents,
    required this.expenseCents,
    required this.resultCents,
    required this.rate,
    required this.coverage,
    this.comparison,
  });

  factory FlowSummary.fromJson(Map<String, dynamic> json) => FlowSummary(
    regime: json['regime'] as String,
    incomeCents: json['income_cents'] as int,
    expenseCents: json['expense_cents'] as int,
    resultCents: json['result_cents'] as int,
    rate: RegimeRate.fromJson(json['rate'] as Map<String, dynamic>),
    coverage: CoverageInfo.fromJson(
      json['coverage'] as Map<String, dynamic>,
    ),
    comparison: json['comparison'] == null
        ? null
        : ComparisonInfo.fromJson(json['comparison'] as Map<String, dynamic>),
  );

  final String regime;
  final int incomeCents;
  final int expenseCents;
  final int resultCents;
  final RegimeRate rate;
  final CoverageInfo coverage;
  final ComparisonInfo? comparison;
}

/// Ponto mensal do saldo consolidado no fechamento (§6.3).
class BalancePoint {
  const BalancePoint({
    required this.period,
    required this.monthEnd,
    required this.balanceCents,
    required this.coverage,
  });

  factory BalancePoint.fromJson(Map<String, dynamic> json) => BalancePoint(
    period: json['period'] as String,
    monthEnd: json['month_end'] as String,
    balanceCents: json['balance_cents'] as int?,
    coverage: CoverageInfo.fromJson(
      json['coverage'] as Map<String, dynamic>,
    ),
  );

  final String period;
  final String monthEnd;
  final int? balanceCents;
  final CoverageInfo coverage;
}

/// Item da distribuição de despesas por categoria (§5.4).
class CategoryBreakdown {
  const CategoryBreakdown({
    required this.categoryId,
    required this.categoryName,
    required this.totalCents,
    required this.percent,
    required this.transactionCount,
  });

  factory CategoryBreakdown.fromJson(Map<String, dynamic> json) =>
      CategoryBreakdown(
        categoryId: json['category_id'] as int?,
        categoryName: json['category_name'] as String,
        totalCents: json['total_cents'] as int,
        percent: (json['percent'] as num).toDouble(),
        transactionCount: json['transaction_count'] as int,
      );

  final int? categoryId;
  final String categoryName;
  final int totalCents;
  final double percent;
  final int transactionCount;
}

/// Lançamento realizado para drill-down (§11.1), com informações de origem.
class TransactionRow {
  const TransactionRow({
    required this.id,
    required this.date,
    required this.description,
    required this.amountCents,
    required this.type,
    required this.categoryName,
    required this.accountName,
    this.counterpartyName = '',
    this.invoiceId,
    this.status = 'confirmed',
    this.paymentMethod = '',
    this.sourceOrigin = 'manual',
  });

  factory TransactionRow.fromJson(Map<String, dynamic> json) => TransactionRow(
    id: json['id'] as int,
    date: json['date'] as String,
    description: json['description'] as String? ?? '',
    amountCents: json['amount_cents'] as int,
    type: json['type'] as String,
    categoryName: json['category_name'] as String? ?? 'Sem categoria',
    accountName: json['account_name'] as String? ?? '',
    counterpartyName: json['counterparty_name'] as String? ?? '',
    invoiceId: (json['invoice_id'] as num?)?.toInt(),
    status: json['status'] as String? ?? 'confirmed',
    paymentMethod: json['payment_method'] as String? ?? '',
    sourceOrigin: json['source_origin'] as String? ?? 'manual',
  );

  final int id;
  final String date;
  final String description;
  final int amountCents;
  final String type;
  final String categoryName;
  final String accountName;
  final String counterpartyName;
  final int? invoiceId;
  final String status;
  final String paymentMethod;
  final String sourceOrigin;
}

/// Resumo de alertas de qualidade (§12.6, §15 Fase 1).
class QualitySummary {
  const QualitySummary({
    required this.total,
    required this.material,
    required this.errorCount,
    required this.warningCount,
    required this.infoCount,
  });

  factory QualitySummary.fromJson(Map<String, dynamic> json) {
    final bySeverity = (json['by_severity'] as Map<String, dynamic>? ?? const {});
    int count(String key) => (bySeverity[key] as num?)?.toInt() ?? 0;
    return QualitySummary(
      total: (json['total'] as num?)?.toInt() ?? 0,
      material: (json['material'] as num?)?.toInt() ?? 0,
      errorCount: count('error'),
      warningCount: count('warning'),
      infoCount: count('info'),
    );
  }

  final int total;
  final int material;
  final int errorCount;
  final int warningCount;
  final int infoCount;
}

/// Granularidade de agrupamento temporal (§4.2).
enum TimeGranularity {
  day('day', 'Dia'),
  week('week', 'Semana'),
  month('month', 'Mês'),
  quarter('quarter', 'Trimestre'),
  year('year', 'Ano');

  const TimeGranularity(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static TimeGranularity fromApi(Object? value) => TimeGranularity.values
      .firstWhere((g) => g.apiValue == value, orElse: () => month);
}

/// Modo de comparação temporal (§4.3).
enum ComparisonMode {
  none('none', 'Sem comparação'),
  previousPeriod('previous_period', 'Período anterior'),
  previousYear('previous_year', 'Ano anterior');

  const ComparisonMode(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static ComparisonMode fromApi(Object? value) => ComparisonMode.values
      .firstWhere((m) => m.apiValue == value, orElse: () => none);
}

/// Estado da comparação (§4.3/§12.7): `ok`, `parcial` ou `indisponivel`.
enum ComparisonState {
  ok('ok'),
  parcial('parcial'),
  indisponivel('indisponivel');

  const ComparisonState(this.apiValue);

  final String apiValue;

  static ComparisonState fromJson(Object? value) => ComparisonState.values
      .firstWhere((s) => s.apiValue == value, orElse: () => ok);
}

/// Comparação de fluxos em nível de resumo (KPIs, §4.3).
class ComparisonInfo {
  const ComparisonInfo({
    required this.mode,
    required this.state,
    required this.start,
    required this.end,
    required this.incomeCents,
    required this.expenseCents,
    required this.resultCents,
    this.incomeVariationPercent,
    this.expenseVariationPercent,
  });

  factory ComparisonInfo.fromJson(Map<String, dynamic> json) => ComparisonInfo(
    mode: json['mode'] as String,
    state: ComparisonState.fromJson(json['state']),
    start: json['start'] as String,
    end: json['end'] as String,
    incomeCents: json['income_cents'] as int,
    expenseCents: json['expense_cents'] as int,
    resultCents: json['result_cents'] as int,
    incomeVariationPercent: (json['income_variation_percent'] as num?)?.toDouble(),
    expenseVariationPercent:
        (json['expense_variation_percent'] as num?)?.toDouble(),
  );

  final String mode;
  final ComparisonState state;
  final String start;
  final String end;
  final int incomeCents;
  final int expenseCents;
  final int resultCents;
  final double? incomeVariationPercent;
  final double? expenseVariationPercent;
}

/// Ponto de uma série temporal de fluxos (§6.2).
class FlowSeriesPoint {
  const FlowSeriesPoint({
    required this.period,
    required this.bucketStart,
    required this.bucketEnd,
    required this.incomeCents,
    required this.expenseCents,
    required this.resultCents,
    required this.coverage,
  });

  factory FlowSeriesPoint.fromJson(Map<String, dynamic> json) =>
      FlowSeriesPoint(
        period: json['period'] as String,
        bucketStart: json['bucket_start'] as String,
        bucketEnd: json['bucket_end'] as String,
        incomeCents: json['income_cents'] as int,
        expenseCents: json['expense_cents'] as int,
        resultCents: json['result_cents'] as int,
        coverage: CoverageInfo.fromJson(
          json['coverage'] as Map<String, dynamic>,
        ),
      );

  final String period;
  final String bucketStart;
  final String bucketEnd;
  final int incomeCents;
  final int expenseCents;
  final int resultCents;
  final CoverageInfo coverage;
}

/// Série de comparação de fluxos (§6.2).
class FlowSeriesComparison {
  const FlowSeriesComparison({
    required this.mode,
    required this.state,
    required this.start,
    required this.end,
    required this.series,
  });

  factory FlowSeriesComparison.fromJson(Map<String, dynamic> json) =>
      FlowSeriesComparison(
        mode: json['mode'] as String,
        state: ComparisonState.fromJson(json['state']),
        start: json['start'] as String,
        end: json['end'] as String,
        series: [
          for (final item in json['series'] as List? ?? const [])
            FlowSeriesPoint.fromJson(item as Map<String, dynamic>),
        ],
      );

  final String mode;
  final ComparisonState state;
  final String start;
  final String end;
  final List<FlowSeriesPoint> series;
}

/// §6.2 — Receitas × despesas × resultado, por granularidade, com comparação.
class FlowSeries {
  const FlowSeries({
    required this.granularity,
    required this.series,
    this.comparison,
  });

  factory FlowSeries.fromJson(Map<String, dynamic> json) => FlowSeries(
    granularity: TimeGranularity.fromApi(json['granularity']),
    series: [
      for (final item in json['series'] as List? ?? const [])
        FlowSeriesPoint.fromJson(item as Map<String, dynamic>),
    ],
    comparison: json['comparison'] == null
        ? null
        : FlowSeriesComparison.fromJson(
            json['comparison'] as Map<String, dynamic>,
          ),
  );

  final TimeGranularity granularity;
  final List<FlowSeriesPoint> series;
  final FlowSeriesComparison? comparison;
}

/// Conta monetária no saldo por conta (§6.3).
class BalanceAccount {
  const BalanceAccount({required this.id, required this.name});

  factory BalanceAccount.fromJson(Map<String, dynamic> json) => BalanceAccount(
    id: json['id'] as int,
    name: json['name'] as String,
  );

  final int id;
  final String name;
}

/// Saldo de uma conta no fechamento do período.
class BalanceAccountPoint {
  const BalanceAccountPoint({
    required this.id,
    required this.name,
    required this.balanceCents,
  });

  factory BalanceAccountPoint.fromJson(Map<String, dynamic> json) =>
      BalanceAccountPoint(
        id: json['id'] as int,
        name: json['name'] as String,
        balanceCents: json['balance_cents'] as int,
      );

  final int id;
  final String name;
  final int balanceCents;
}

/// Ponto do saldo consolidado/por conta (§6.3).
class BalanceSeriesPoint {
  const BalanceSeriesPoint({
    required this.period,
    required this.bucketEnd,
    required this.balanceCents,
    required this.coverage,
    required this.accounts,
  });

  factory BalanceSeriesPoint.fromJson(Map<String, dynamic> json) =>
      BalanceSeriesPoint(
        period: json['period'] as String,
        bucketEnd: json['bucket_end'] as String,
        balanceCents: (json['balance_cents'] as num?)?.toInt(),
        coverage: CoverageInfo.fromJson(
          json['coverage'] as Map<String, dynamic>,
        ),
        accounts: [
          for (final item in json['accounts'] as List? ?? const [])
            BalanceAccountPoint.fromJson(item as Map<String, dynamic>),
        ],
      );

  final String period;
  final String bucketEnd;
  final int? balanceCents;
  final CoverageInfo coverage;
  final List<BalanceAccountPoint> accounts;
}

/// Comparação de saldo (§6.3).
class BalanceSeriesComparison {
  const BalanceSeriesComparison({
    required this.mode,
    required this.state,
    required this.start,
    required this.end,
    required this.series,
  });

  factory BalanceSeriesComparison.fromJson(Map<String, dynamic> json) =>
      BalanceSeriesComparison(
        mode: json['mode'] as String,
        state: ComparisonState.fromJson(json['state']),
        start: json['start'] as String,
        end: json['end'] as String,
        series: [
          for (final item in json['series'] as List? ?? const [])
            BalanceSeriesPoint.fromJson(item as Map<String, dynamic>),
        ],
      );

  final String mode;
  final ComparisonState state;
  final String start;
  final String end;
  final List<BalanceSeriesPoint> series;
}

/// §6.3 — Saldo consolidado e por conta, com comparação.
class BalanceSeries {
  const BalanceSeries({
    required this.granularity,
    required this.accounts,
    required this.series,
    this.comparison,
  });

  factory BalanceSeries.fromJson(Map<String, dynamic> json) => BalanceSeries(
    granularity: TimeGranularity.fromApi(json['granularity']),
    accounts: [
      for (final item in json['accounts'] as List? ?? const [])
        BalanceAccount.fromJson(item as Map<String, dynamic>),
    ],
    series: [
      for (final item in json['series'] as List? ?? const [])
        BalanceSeriesPoint.fromJson(item as Map<String, dynamic>),
    ],
    comparison: json['comparison'] == null
        ? null
        : BalanceSeriesComparison.fromJson(
            json['comparison'] as Map<String, dynamic>,
          ),
  );

  final TimeGranularity granularity;
  final List<BalanceAccount> accounts;
  final List<BalanceSeriesPoint> series;
  final BalanceSeriesComparison? comparison;
}

/// Opção de filtro de conta/cartão (§4.4).
class FilterAccountOption {
  const FilterAccountOption({
    required this.id,
    required this.name,
    required this.type,
  });

  factory FilterAccountOption.fromJson(Map<String, dynamic> json) =>
      FilterAccountOption(
        id: json['id'] as int,
        name: json['name'] as String,
        type: json['type'] as String,
      );

  final int id;
  final String name;
  final String type;
}

/// Opção de filtro de categoria/subcategoria.
class FilterCategoryOption {
  const FilterCategoryOption({
    required this.id,
    required this.name,
    required this.parentId,
    required this.type,
  });

  factory FilterCategoryOption.fromJson(Map<String, dynamic> json) =>
      FilterCategoryOption(
        id: json['id'] as int,
        name: json['name'] as String,
        parentId: (json['parent_id'] as num?)?.toInt(),
        type: json['type'] as String,
      );

  final int id;
  final String name;
  final int? parentId;
  final String type;
}

/// Opção de filtro de estabelecimento (contraparte).
class FilterCounterpartyOption {
  const FilterCounterpartyOption({required this.id, required this.name});

  factory FilterCounterpartyOption.fromJson(Map<String, dynamic> json) =>
      FilterCounterpartyOption(id: json['id'] as int, name: json['name'] as String);

  final int id;
  final String name;
}

/// Opção de filtro de tag.
class FilterTagOption {
  const FilterTagOption({required this.id, required this.name});

  factory FilterTagOption.fromJson(Map<String, dynamic> json) =>
      FilterTagOption(id: json['id'] as int, name: json['name'] as String);

  final int id;
  final String name;
}

/// Opções disponíveis nos seletores de filtro (§4.4).
class FilterOptions {
  const FilterOptions({
    required this.accounts,
    required this.cards,
    required this.categories,
    required this.counterparties,
    required this.tags,
    required this.transactionTypes,
    required this.transactionStatuses,
  });

  factory FilterOptions.fromJson(Map<String, dynamic> json) => FilterOptions(
    accounts: [
      for (final item in json['accounts'] as List? ?? const [])
        FilterAccountOption.fromJson(item as Map<String, dynamic>),
    ],
    cards: [
      for (final item in json['cards'] as List? ?? const [])
        FilterAccountOption.fromJson(item as Map<String, dynamic>),
    ],
    categories: [
      for (final item in json['categories'] as List? ?? const [])
        FilterCategoryOption.fromJson(item as Map<String, dynamic>),
    ],
    counterparties: [
      for (final item in json['counterparties'] as List? ?? const [])
        FilterCounterpartyOption.fromJson(item as Map<String, dynamic>),
    ],
    tags: [
      for (final item in json['tags'] as List? ?? const [])
        FilterTagOption.fromJson(item as Map<String, dynamic>),
    ],
    transactionTypes: (json['transaction_types'] as List? ?? const [])
        .cast<String>(),
    transactionStatuses: (json['transaction_statuses'] as List? ?? const [])
        .cast<String>(),
  );

  final List<FilterAccountOption> accounts;
  final List<FilterAccountOption> cards;
  final List<FilterCategoryOption> categories;
  final List<FilterCounterpartyOption> counterparties;
  final List<FilterTagOption> tags;
  final List<String> transactionTypes;
  final List<String> transactionStatuses;
}
