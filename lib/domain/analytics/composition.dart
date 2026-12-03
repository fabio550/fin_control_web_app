part of '../analytics_models.dart';

// ---- Fase 4: Despesas, receitas por origem, projeção e alertas ----

/// Categoria agregada numa composição (§7.2/§7.4).
class CompositionCategory {
  const CompositionCategory({
    required this.categoryId,
    required this.categoryName,
    required this.totalCents,
    this.transactionCount = 0,
  });

  factory CompositionCategory.fromJson(Map<String, dynamic> json) =>
      CompositionCategory(
        categoryId: (json['category_id'] as num?)?.toInt(),
        categoryName: json['category_name'] as String? ?? 'Sem categoria',
        totalCents: json['total_cents'] as int,
        transactionCount: (json['transaction_count'] as num?)?.toInt() ?? 0,
      );

  final int? categoryId;
  final String categoryName;
  final int totalCents;
  final int transactionCount;
}

/// Item por categoria dentro de um intervalo de composição.
class CompositionItem {
  const CompositionItem({
    required this.categoryId,
    required this.categoryName,
    required this.totalCents,
    required this.percent,
  });

  factory CompositionItem.fromJson(Map<String, dynamic> json) =>
      CompositionItem(
        categoryId: (json['category_id'] as num?)?.toInt(),
        categoryName: json['category_name'] as String? ?? 'Sem categoria',
        totalCents: json['total_cents'] as int,
        percent: (json['percent'] as num).toDouble(),
      );

  final int? categoryId;
  final String categoryName;
  final int totalCents;
  final double percent;
}

/// Ponto de uma composição mensal (§7.3/§7.4): total + itens por categoria.
class CompositionPoint {
  const CompositionPoint({
    required this.period,
    required this.bucketStart,
    required this.bucketEnd,
    required this.totalCents,
    required this.items,
  });

  factory CompositionPoint.fromJson(Map<String, dynamic> json) =>
      CompositionPoint(
        period: json['period'] as String,
        bucketStart: json['bucket_start'] as String,
        bucketEnd: json['bucket_end'] as String,
        totalCents: json['total_cents'] as int,
        items: [
          for (final item in json['items'] as List? ?? const [])
            CompositionItem.fromJson(item as Map<String, dynamic>),
        ],
      );

  final String period;
  final String bucketStart;
  final String bucketEnd;
  final int totalCents;
  final List<CompositionItem> items;
}

/// Composição por categoria (despesas §7.4 e receitas §6.4).
class CategoryComposition {
  const CategoryComposition({
    required this.granularity,
    required this.categories,
    required this.series,
  });

  factory CategoryComposition.fromJson(Map<String, dynamic> json) =>
      CategoryComposition(
        granularity: TimeGranularity.fromApi(json['granularity']),
        categories: [
          for (final item in json['categories'] as List? ?? const [])
            CompositionCategory.fromJson(item as Map<String, dynamic>),
        ],
        series: [
          for (final item in json['series'] as List? ?? const [])
            CompositionPoint.fromJson(item as Map<String, dynamic>),
        ],
      );

  final TimeGranularity granularity;
  final List<CompositionCategory> categories;
  final List<CompositionPoint> series;
}

/// Ponto de despesas fixas × variáveis (§6.5).
class ExpenseNaturePoint {
  const ExpenseNaturePoint({
    required this.period,
    required this.bucketStart,
    required this.bucketEnd,
    required this.fixedCents,
    required this.variableCents,
  });

  factory ExpenseNaturePoint.fromJson(Map<String, dynamic> json) =>
      ExpenseNaturePoint(
        period: json['period'] as String,
        bucketStart: json['bucket_start'] as String,
        bucketEnd: json['bucket_end'] as String,
        fixedCents: json['fixed_cents'] as int,
        variableCents: json['variable_cents'] as int,
      );

  final String period;
  final String bucketStart;
  final String bucketEnd;
  final int fixedCents;
  final int variableCents;
}

/// §6.5 — Despesas fixas × variáveis.
class ExpenseNature {
  const ExpenseNature({required this.granularity, required this.series});

  factory ExpenseNature.fromJson(Map<String, dynamic> json) => ExpenseNature(
    granularity: TimeGranularity.fromApi(json['granularity']),
    series: [
      for (final item in json['series'] as List? ?? const [])
        ExpenseNaturePoint.fromJson(item as Map<String, dynamic>),
    ],
  );

  final TimeGranularity granularity;
  final List<ExpenseNaturePoint> series;
}

/// Item do ranking de estabelecimentos (§7.6).
class CounterpartyRanking {
  const CounterpartyRanking({
    required this.counterpartyName,
    required this.totalCents,
    required this.transactionCount,
    required this.avgTicketCents,
  });

  factory CounterpartyRanking.fromJson(Map<String, dynamic> json) =>
      CounterpartyRanking(
        counterpartyName: json['counterparty_name'] as String,
        totalCents: json['total_cents'] as int,
        transactionCount: json['transaction_count'] as int,
        avgTicketCents: json['avg_ticket_cents'] as int,
      );

  final String counterpartyName;
  final int totalCents;
  final int transactionCount;
  final int avgTicketCents;
}

/// Item de orçado × realizado (§7.5).
class BudgetVsActual {
  const BudgetVsActual({
    required this.budgetId,
    required this.categoryId,
    required this.categoryName,
    required this.limitCents,
    required this.actualCents,
    required this.differenceCents,
    required this.executionPercent,
    required this.alertThresholdPercent,
  });

  factory BudgetVsActual.fromJson(Map<String, dynamic> json) =>
      BudgetVsActual(
        budgetId: json['budget_id'] as int,
        categoryId: json['category_id'] as int,
        categoryName: json['category_name'] as String,
        limitCents: json['limit_cents'] as int,
        actualCents: json['actual_cents'] as int,
        differenceCents: json['difference_cents'] as int,
        executionPercent: (json['execution_percent'] as num?)?.toDouble(),
        alertThresholdPercent: json['alert_threshold_percent'] as int,
      );

  final int budgetId;
  final int categoryId;
  final String categoryName;
  final int limitCents;
  final int actualCents;
  final int differenceCents;
  final double? executionPercent;
  final int alertThresholdPercent;
}

/// Próximo vencimento (§5.5).
class UpcomingDue {
  const UpcomingDue({
    required this.type,
    required this.description,
    required this.amountCents,
    required this.dueDate,
    required this.status,
    required this.entityType,
    required this.entityId,
  });

  factory UpcomingDue.fromJson(Map<String, dynamic> json) => UpcomingDue(
    type: json['type'] as String,
    description: json['description'] as String? ?? '',
    amountCents: json['amount_cents'] as int,
    dueDate: json['due_date'] as String,
    status: json['status'] as String? ?? '',
    entityType: json['entity_type'] as String? ?? '',
    entityId: (json['entity_id'] as num?)?.toInt(),
  );

  final String type;
  final String description;
  final int amountCents;
  final String dueDate;
  final String status;
  final String entityType;
  final int? entityId;
}

/// Ponto diário da projeção de caixa (§6.6).
class ForecastPoint {
  const ForecastPoint({
    required this.date,
    required this.balanceCents,
    required this.inflowsCents,
    required this.outflowsCents,
  });

  factory ForecastPoint.fromJson(Map<String, dynamic> json) => ForecastPoint(
    date: json['date'] as String,
    balanceCents: json['balance_cents'] as int,
    inflowsCents: json['inflows_cents'] as int,
    outflowsCents: json['outflows_cents'] as int,
  );

  final String date;
  final int balanceCents;
  final int inflowsCents;
  final int outflowsCents;
}

/// Ponto diário da série histórica realizada (linha sólida) — §6.6.
class ForecastHistoryPoint {
  const ForecastHistoryPoint({required this.date, required this.balanceCents});

  factory ForecastHistoryPoint.fromJson(Map<String, dynamic> json) =>
      ForecastHistoryPoint(
        date: json['date'] as String,
        balanceCents: json['balance_cents'] as int,
      );

  final String date;
  final int balanceCents;
}

/// Contrato `CashFlowForecast` (§6.6) — projeção de caixa (motor completo).
///
/// A Fase 5 substitui o motor por trás do contrato sem alterar os campos
/// existentes; os campos aditivos (`scenarioName`, `premises`, `cutoffDate` e
/// `historicalSeries`) expõem cenário/premissas, data de corte e a série
/// realizada (linha sólida) sem quebrar consumidores antigos.
class CashFlowForecast {
  const CashFlowForecast({
    required this.referenceDate,
    required this.horizonDays,
    required this.estimated,
    required this.startingBalanceCents,
    required this.endingBalanceCents,
    required this.minimumBalanceCents,
    required this.totalInflowsCents,
    required this.totalOutflowsCents,
    required this.series,
    this.scenarioName = 'base',
    this.premises,
    this.cutoffDate,
    this.historicalSeries = const [],
  });

  factory CashFlowForecast.fromJson(Map<String, dynamic> json) =>
      CashFlowForecast(
        referenceDate: json['reference_date'] as String,
        horizonDays: json['horizon_days'] as int,
        estimated: json['estimated'] as bool,
        startingBalanceCents: json['starting_balance_cents'] as int,
        endingBalanceCents: json['ending_balance_cents'] as int,
        minimumBalanceCents: json['minimum_balance_cents'] as int,
        totalInflowsCents: json['total_inflows_cents'] as int,
        totalOutflowsCents: json['total_outflows_cents'] as int,
        series: [
          for (final item in json['series'] as List? ?? const [])
            ForecastPoint.fromJson(item as Map<String, dynamic>),
        ],
        scenarioName: (json['scenario']?['name'] as String?) ?? 'base',
        premises: json['scenario']?['premises'] as Map<String, dynamic>?,
        cutoffDate: json['cutoff_date'] as String? ?? json['reference_date'] as String,
        historicalSeries: [
          for (final item in json['historical_series'] as List? ?? const [])
            ForecastHistoryPoint.fromJson(item as Map<String, dynamic>),
        ],
      );

  final String referenceDate;
  final int horizonDays;
  final bool estimated;
  final int startingBalanceCents;
  final int endingBalanceCents;
  final int minimumBalanceCents;
  final int totalInflowsCents;
  final int totalOutflowsCents;
  final List<ForecastPoint> series;

  /// Nome do cenário (`base`, `otimista`, `pessimista`) — §6.6.
  final String scenarioName;

  /// Premissas explícitas do cenário (renda variável, volatilidade, corte).
  final Map<String, dynamic>? premises;

  /// Data de corte entre realizado e previsto (§12.5).
  final String? cutoffDate;

  /// Série histórica realizada (linha sólida) até a data de corte.
  final List<ForecastHistoryPoint> historicalSeries;
}

/// Ocorrência de alerta (§5.6).
class AlertOccurrence {
  const AlertOccurrence({
    required this.id,
    required this.ruleType,
    required this.severity,
    this.entityType,
    this.entityId,
    this.message = '',
    this.evidence,
    this.status = 'open',
    this.detectedAt = '',
  });

  factory AlertOccurrence.fromJson(Map<String, dynamic> json) =>
      AlertOccurrence(
        id: json['id'] as int,
        ruleType: json['rule_type'] as String,
        severity: json['severity'] as String? ?? 'warning',
        entityType: json['entity_type'] as String?,
        entityId: (json['entity_id'] as num?)?.toInt(),
        message: json['message'] as String? ?? '',
        evidence: json['evidence'] as String?,
        status: json['status'] as String? ?? 'open',
        detectedAt: json['detected_at'] as String? ?? '',
      );

  final int id;
  final String ruleType;
  final String severity;
  final String? entityType;
  final int? entityId;
  final String message;
  final String? evidence;
  final String status;
  final String detectedAt;
}

/// Regra de alerta (§5.6).
class AlertRule {
  const AlertRule({
    required this.id,
    required this.type,
    required this.severity,
    this.thresholdCents,
    this.thresholdPercent,
    this.enabled = true,
  });

  factory AlertRule.fromJson(Map<String, dynamic> json) => AlertRule(
    id: json['id'] as int,
    type: json['type'] as String,
    severity: json['severity'] as String? ?? 'warning',
    thresholdCents: (json['threshold_cents'] as num?)?.toInt(),
    thresholdPercent: (json['threshold_percent'] as num?)?.toInt(),
    enabled: json['enabled'] as bool? ?? true,
  );

  final int id;
  final String type;
  final String severity;
  final int? thresholdCents;
  final int? thresholdPercent;
  final bool enabled;
}

/// Ocorrência do motor de qualidade (§19.1).
class QualityOccurrence {
  const QualityOccurrence({
    required this.id,
    required this.type,
    required this.severity,
    this.entityType,
    this.entityId,
    this.message = '',
    this.detectedAt = '',
  });

  factory QualityOccurrence.fromJson(Map<String, dynamic> json) =>
      QualityOccurrence(
        id: json['id'] as int,
        type: json['type'] as String,
        severity: json['severity'] as String? ?? 'warning',
        entityType: json['entity_type'] as String?,
        entityId: (json['entity_id'] as num?)?.toInt(),
        message: json['message'] as String? ?? '',
        detectedAt: json['detected_at'] as String? ?? '',
      );

  final int id;
  final String type;
  final String severity;
  final String? entityType;
  final int? entityId;
  final String message;
  final String detectedAt;
}
