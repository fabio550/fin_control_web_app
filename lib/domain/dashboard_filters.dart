/// Filtros tipados e imutáveis do dashboard e matriz de aplicabilidade
/// (§4.4, §13.2, §18.2).
///
/// As chaves de consulta (`FlowQuery`, `BalanceQuery`) têm igualdade por valor
/// e `hashCode` coerente, com coleções em ordem canônica, para uso em
/// providers `family` (§13.4).
library;

import 'analytics_models.dart';

/// Dimensões de filtro reconhecidas pelo sistema (§4.4).
enum FilterDimension {
  regime,
  period,
  granularity,
  comparison,
  account,
  card,
  category,
  subcategory,
  counterparty,
  tag,
  transactionType,
  transactionStatus,
}

/// Métricas do dashboard cujos contratos de filtro são definidos na matriz.
enum DashboardMetric {
  flowSeries,
  balanceSeries,
  categoryBreakdown,
}

/// Matriz `métrica × dimensão` (§4.4): dimensões incompatíveis ficam
/// indisponíveis e são explicitadas na interface, não ignoradas.
abstract final class MetricApplicability {
  static const Map<DashboardMetric, Set<FilterDimension>> matrix = {
    DashboardMetric.flowSeries: {
      FilterDimension.regime,
      FilterDimension.period,
      FilterDimension.granularity,
      FilterDimension.comparison,
      FilterDimension.account,
      FilterDimension.card,
      FilterDimension.category,
      FilterDimension.subcategory,
      FilterDimension.counterparty,
      FilterDimension.tag,
      FilterDimension.transactionType,
      FilterDimension.transactionStatus,
    },
    // Posições (§4.4): saldo não se submete a regime, categoria, transação etc.
    DashboardMetric.balanceSeries: {
      FilterDimension.period,
      FilterDimension.granularity,
      FilterDimension.comparison,
      FilterDimension.account,
    },
    DashboardMetric.categoryBreakdown: {
      FilterDimension.period,
      FilterDimension.account,
      FilterDimension.card,
      FilterDimension.category,
      FilterDimension.subcategory,
      FilterDimension.counterparty,
      FilterDimension.tag,
      FilterDimension.transactionType,
      FilterDimension.transactionStatus,
    },
  };

  static bool applies(DashboardMetric metric, FilterDimension dimension) =>
      matrix[metric]!.contains(dimension);
}

/// Estado imutável dos filtros do dashboard (§4.4, §13.2).
///
/// Coleções de ids são armazenadas em ordem crescente (ordem canônica) para
/// garantir igualdade por valor independente da ordem de seleção.
class DashboardFilterState {
  const DashboardFilterState({
    required this.regime,
    required this.start,
    required this.end,
    required this.granularity,
    required this.comparison,
    this.accountIds = const [],
    this.cardIds = const [],
    this.categoryIds = const [],
    this.counterpartyIds = const [],
    this.tagIds = const [],
    this.transactionTypes = const [],
    this.transactionStatuses = const [],
  });

  /// Filtros padrão: competência, mês atual, granularidade mensal, sem
  /// comparação (§4.5).
  factory DashboardFilterState.defaults({required String monthStart, required String today}) =>
      DashboardFilterState(
        regime: AnalyticsRegime.competencia,
        start: monthStart,
        end: today,
        granularity: TimeGranularity.month,
        comparison: ComparisonMode.none,
      );

  final AnalyticsRegime regime;
  final String start;
  final String end;
  final TimeGranularity granularity;
  final ComparisonMode comparison;

  /// Contas monetárias/investimento (sem cartão de crédito).
  final List<String> accountIds;

  /// Cartões de crédito (contas do tipo `credit_card`).
  final List<String> cardIds;
  final List<String> categoryIds;
  final List<String> counterpartyIds;
  final List<String> tagIds;
  final List<String> transactionTypes;
  final List<String> transactionStatuses;

  static List<String> _sorted(Iterable<String> values) =>
      List.unmodifiable(values.toSet().toList()..sort());

  DashboardFilterState copyWith({
    AnalyticsRegime? regime,
    String? start,
    String? end,
    TimeGranularity? granularity,
    ComparisonMode? comparison,
    List<String>? accountIds,
    List<String>? cardIds,
    List<String>? categoryIds,
    List<String>? counterpartyIds,
    List<String>? tagIds,
    List<String>? transactionTypes,
    List<String>? transactionStatuses,
  }) {
    return DashboardFilterState(
      regime: regime ?? this.regime,
      start: start ?? this.start,
      end: end ?? this.end,
      granularity: granularity ?? this.granularity,
      comparison: comparison ?? this.comparison,
      accountIds: _sorted(accountIds ?? this.accountIds),
      cardIds: _sorted(cardIds ?? this.cardIds),
      categoryIds: _sorted(categoryIds ?? this.categoryIds),
      counterpartyIds: _sorted(counterpartyIds ?? this.counterpartyIds),
      tagIds: _sorted(tagIds ?? this.tagIds),
      transactionTypes: _sorted(transactionTypes ?? this.transactionTypes),
      transactionStatuses:
          _sorted(transactionStatuses ?? this.transactionStatuses),
    );
  }

  bool get hasFinancialFilters =>
      accountIds.isNotEmpty ||
      cardIds.isNotEmpty ||
      categoryIds.isNotEmpty ||
      counterpartyIds.isNotEmpty ||
      tagIds.isNotEmpty ||
      transactionTypes.isNotEmpty ||
      transactionStatuses.isNotEmpty;

  /// Serializa as preferências básicas e filtros relevantes (§15 Fase 2).
  /// O período não é persistido: é relativo à data corrente (§4.1).
  Map<String, Object> toPrefsJson() => {
    'regime': regime.apiValue,
    'granularity': granularity.apiValue,
    'comparison': comparison.apiValue,
    'account_ids': accountIds,
    'card_ids': cardIds,
    'category_ids': categoryIds,
    'counterparty_ids': counterpartyIds,
    'tag_ids': tagIds,
    'transaction_types': transactionTypes,
    'transaction_statuses': transactionStatuses,
  };

  /// Reconstrói os filtros a partir das preferências persistidas, usando o
  /// mês atual como período padrão.
  static DashboardFilterState fromPrefs(
    Map<String, Object?> prefs, {
    required String monthStart,
    required String today,
  }) {
    List<String> list(String key) =>
        ((prefs[key] as List?) ?? const []).cast<String>();
    return DashboardFilterState(
      regime: AnalyticsRegime.values.firstWhere(
        (r) => r.apiValue == prefs['regime'],
        orElse: () => AnalyticsRegime.competencia,
      ),
      start: monthStart,
      end: today,
      granularity: TimeGranularity.values.firstWhere(
        (g) => g.apiValue == prefs['granularity'],
        orElse: () => TimeGranularity.month,
      ),
      comparison: ComparisonMode.values.firstWhere(
        (m) => m.apiValue == prefs['comparison'],
        orElse: () => ComparisonMode.none,
      ),
      accountIds: _sorted(list('account_ids')),
      cardIds: _sorted(list('card_ids')),
      categoryIds: _sorted(list('category_ids')),
      counterpartyIds: _sorted(list('counterparty_ids')),
      tagIds: _sorted(list('tag_ids')),
      transactionTypes: _sorted(list('transaction_types')),
      transactionStatuses: _sorted(list('transaction_statuses')),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DashboardFilterState &&
      other.regime == regime &&
      other.start == start &&
      other.end == end &&
      other.granularity == granularity &&
      other.comparison == comparison &&
      _listEquals(other.accountIds, accountIds) &&
      _listEquals(other.cardIds, cardIds) &&
      _listEquals(other.categoryIds, categoryIds) &&
      _listEquals(other.counterpartyIds, counterpartyIds) &&
      _listEquals(other.tagIds, tagIds) &&
      _listEquals(other.transactionTypes, transactionTypes) &&
      _listEquals(other.transactionStatuses, transactionStatuses);

  @override
  int get hashCode => Object.hash(
    regime,
    start,
    end,
    granularity,
    comparison,
    Object.hashAll(accountIds),
    Object.hashAll(cardIds),
    Object.hashAll(categoryIds),
    Object.hashAll(counterpartyIds),
    Object.hashAll(tagIds),
    Object.hashAll(transactionTypes),
    Object.hashAll(transactionStatuses),
  );
}

bool _listEquals(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Chave imutável de consulta de fluxos (§18.2). Exclui dimensões que não
/// afetam a métrica; comparação, regime e granularidade fazem parte da chave.
class FlowQuery {
  const FlowQuery({
    required this.regime,
    required this.start,
    required this.end,
    required this.granularity,
    required this.comparison,
    required this.accountIds,
    required this.categoryIds,
    required this.counterpartyIds,
    required this.tagIds,
    required this.transactionTypes,
    required this.transactionStatuses,
  });

  factory FlowQuery.fromFilters(DashboardFilterState filters) => FlowQuery(
    regime: filters.regime,
    start: filters.start,
    end: filters.end,
    granularity: filters.granularity,
    comparison: filters.comparison,
    accountIds: _merged(filters.accountIds, filters.cardIds),
    categoryIds: filters.categoryIds,
    counterpartyIds: filters.counterpartyIds,
    tagIds: filters.tagIds,
    transactionTypes: filters.transactionTypes,
    transactionStatuses: filters.transactionStatuses,
  );

  final AnalyticsRegime regime;
  final String start;
  final String end;
  final TimeGranularity granularity;
  final ComparisonMode comparison;
  final List<String> accountIds;
  final List<String> categoryIds;
  final List<String> counterpartyIds;
  final List<String> tagIds;
  final List<String> transactionTypes;
  final List<String> transactionStatuses;

  @override
  bool operator ==(Object other) =>
      other is FlowQuery &&
      other.regime == regime &&
      other.start == start &&
      other.end == end &&
      other.granularity == granularity &&
      other.comparison == comparison &&
      _listEquals(other.accountIds, accountIds) &&
      _listEquals(other.categoryIds, categoryIds) &&
      _listEquals(other.counterpartyIds, counterpartyIds) &&
      _listEquals(other.tagIds, tagIds) &&
      _listEquals(other.transactionTypes, transactionTypes) &&
      _listEquals(other.transactionStatuses, transactionStatuses);

  @override
  int get hashCode => Object.hash(
    regime,
    start,
    end,
    granularity,
    comparison,
    Object.hashAll(accountIds),
    Object.hashAll(categoryIds),
    Object.hashAll(counterpartyIds),
    Object.hashAll(tagIds),
    Object.hashAll(transactionTypes),
    Object.hashAll(transactionStatuses),
  );
}

/// Chave imutável de consulta de saldo (§18.2). Posições não incluem regime,
/// categoria, contraparte, tag, tipo ou situação (§4.4).
class BalanceQuery {
  const BalanceQuery({
    required this.start,
    required this.end,
    required this.granularity,
    required this.comparison,
    required this.accountIds,
  });

  factory BalanceQuery.fromFilters(DashboardFilterState filters) => BalanceQuery(
    start: filters.start,
    end: filters.end,
    granularity: filters.granularity,
    comparison: filters.comparison,
    accountIds: filters.accountIds,
  );

  final String start;
  final String end;
  final TimeGranularity granularity;
  final ComparisonMode comparison;
  final List<String> accountIds;

  @override
  bool operator ==(Object other) =>
      other is BalanceQuery &&
      other.start == start &&
      other.end == end &&
      other.granularity == granularity &&
      other.comparison == comparison &&
      _listEquals(other.accountIds, accountIds);

  @override
  int get hashCode =>
      Object.hash(start, end, granularity, comparison, Object.hashAll(accountIds));
}

List<String> _merged(List<String> a, List<String> b) =>
    List.unmodifiable({...a, ...b}.toList()..sort());

/// Chave imutável de consulta de dívidas (§18.2). Posições de dívida usam
/// período, granularidade e filtro de contrato (sem regime/categoria).
class DebtQuery {
  const DebtQuery({
    required this.start,
    required this.end,
    required this.granularity,
    required this.loanIds,
  });

  factory DebtQuery.fromFilters(
    DashboardFilterState filters, {
    List<String> loanIds = const [],
  }) => DebtQuery(
    start: filters.start,
    end: filters.end,
    granularity: filters.granularity,
    loanIds: List.unmodifiable(loanIds.toSet().toList()..sort()),
  );

  final String start;
  final String end;
  final TimeGranularity granularity;
  final List<String> loanIds;

  @override
  bool operator ==(Object other) =>
      other is DebtQuery &&
      other.start == start &&
      other.end == end &&
      other.granularity == granularity &&
      _listEquals(other.loanIds, loanIds);

  @override
  int get hashCode =>
      Object.hash(start, end, granularity, Object.hashAll(loanIds));
}
