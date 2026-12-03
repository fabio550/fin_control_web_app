import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/analytics_models.dart';
import '../domain/dashboard_filters.dart';
import 'analytics_repository.dart';
import 'preferences_store.dart';
import '../infrastructure/analytics_repository.dart';
import '../infrastructure/preferences_store.dart';

/// Repositório de analytics injetável (web por padrão; stub fora da web).
final analyticsRepositoryProvider = Provider<AnalyticsRepository>(
  (ref) => LocalAnalyticsRepository(),
);

/// Persistência de preferências injetável.
final preferencesStoreProvider = Provider<PreferencesStore>(
  (ref) => LocalPreferencesStore(),
);

/// Data de referência ("hoje"), sobrescrevível em testes.
final nowProvider = Provider<DateTime>((ref) => DateTime.now());

/// Revisão dos dados financeiros; incrementada após mutações para invalidar
/// as métricas afetadas (§18.2). O hook no `FinanceStore` é integração futura.
class AnalyticsDataRevision extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final analyticsDataRevisionProvider =
    NotifierProvider<AnalyticsDataRevision, int>(AnalyticsDataRevision.new);

const _preferencesKey = 'fin_control.dashboard.filters.v1';

String _iso(DateTime date) => date.toIso8601String().substring(0, 10);

String _monthStart(DateTime now, int monthsBack) =>
    _iso(DateTime(now.year, now.month - monthsBack, 1));

/// Preferências persistidas (JSON) carregadas uma única vez.
final preferencesProvider = FutureProvider<Map<String, Object?>?>((ref) async {
  final store = ref.watch(preferencesStoreProvider);
  final raw = await store.read(_preferencesKey);
  if (raw == null || raw.isEmpty) return null;
  try {
    return (jsonDecode(raw) as Map).cast<String, Object?>();
  } on FormatException {
    return null;
  }
});

/// Estado imutável dos filtros do dashboard (§4.4), com persistência das
/// preferências básicas e dos filtros relevantes (§15 Fase 2).
class DashboardFilterStateNotifier extends Notifier<DashboardFilterState> {
  @override
  DashboardFilterState build() {
    final now = ref.watch(nowProvider);
    final prefs = ref.watch(preferencesProvider).value;
    final monthStart = _monthStart(now, 0);
    if (prefs == null) {
      return DashboardFilterState.defaults(
        monthStart: monthStart,
        today: _iso(now),
      );
    }
    return DashboardFilterState.fromPrefs(
      prefs,
      monthStart: monthStart,
      today: _iso(now),
    );
  }

  void setRegime(AnalyticsRegime regime) =>
      _update(state.copyWith(regime: regime));

  void setGranularity(TimeGranularity granularity) =>
      _update(state.copyWith(granularity: granularity));

  void setComparison(ComparisonMode comparison) =>
      _update(state.copyWith(comparison: comparison));

  void setPeriod(String start, String end) =>
      _update(state.copyWith(start: start, end: end));

  void toggleAccount(String id) => _update(
        state.copyWith(
          accountIds: _toggle(state.accountIds, id),
        ),
      );

  void toggleCard(String id) => _update(
        state.copyWith(
          cardIds: _toggle(state.cardIds, id),
        ),
      );

  void toggleCategory(String id) => _update(
        state.copyWith(
          categoryIds: _toggle(state.categoryIds, id),
        ),
      );

  void toggleCounterparty(String id) => _update(
        state.copyWith(
          counterpartyIds: _toggle(state.counterpartyIds, id),
        ),
      );

  void toggleTag(String id) => _update(
        state.copyWith(
          tagIds: _toggle(state.tagIds, id),
        ),
      );

  void toggleTransactionType(String type) => _update(
        state.copyWith(
          transactionTypes: _toggle(state.transactionTypes, type),
        ),
      );

  void toggleTransactionStatus(String status) => _update(
        state.copyWith(
          transactionStatuses: _toggle(state.transactionStatuses, status),
        ),
      );

  void clearFinancialFilters() => _update(
        state.copyWith(
          accountIds: const [],
          cardIds: const [],
          categoryIds: const [],
          counterpartyIds: const [],
          tagIds: const [],
          transactionTypes: const [],
          transactionStatuses: const [],
        ),
      );

  List<String> _toggle(List<String> current, String id) {
    final set = current.toSet();
    if (set.contains(id)) {
      set.remove(id);
    } else {
      set.add(id);
    }
    return set.toList()..sort();
  }

  void _update(DashboardFilterState next) {
    state = next;
    _persist(next);
  }

  void _persist(DashboardFilterState filters) {
    // Fire-and-forget: preferências de visualização não bloqueiam a UI.
    ref
        .read(preferencesStoreProvider)
        .write(_preferencesKey, jsonEncode(filters.toPrefsJson()));
  }
}

final dashboardFiltersProvider =
    NotifierProvider<DashboardFilterStateNotifier, DashboardFilterState>(
  DashboardFilterStateNotifier.new,
);

/// Chave de consulta de fluxos derivada dos filtros (dimensões relevantes).
final flowQueryProvider = Provider<FlowQuery>(
  (ref) => FlowQuery.fromFilters(ref.watch(dashboardFiltersProvider)),
);

/// Chave de consulta de saldo derivada dos filtros (posições excluem dimensões
/// incompatíveis, §4.4).
final balanceQueryProvider = Provider<BalanceQuery>(
  (ref) => BalanceQuery.fromFilters(ref.watch(dashboardFiltersProvider)),
);

/// KPI 1 — Saldo disponível (posição).
final balanceProvider = FutureProvider<BalancePosition>(
  (ref) => ref.watch(analyticsRepositoryProvider).balance(),
);

/// KPIs 2–4 — Receitas, despesas e resultado do período (fluxos).
final flowsProvider = FutureProvider.autoDispose.family<FlowSummary, FlowQuery>((
  ref,
  query,
) {
  ref.watch(analyticsDataRevisionProvider);
  return ref.watch(analyticsRepositoryProvider).flows(
    regime: query.regime,
    start: query.start,
    end: query.end,
    comparison: query.comparison,
    accountIds: query.accountIds,
    categoryIds: query.categoryIds,
    counterpartyIds: query.counterpartyIds,
    tagIds: query.tagIds,
    transactionTypes: query.transactionTypes,
    transactionStatuses: query.transactionStatuses,
  );
});

/// §5.3 — Evolução de receitas × despesas (granularidade configurável).
final flowEvolutionProvider =
    FutureProvider.autoDispose.family<List<FlowSeriesPoint>, FlowQuery>((
  ref,
  query,
) {
  ref.watch(analyticsDataRevisionProvider);
  return ref.watch(analyticsRepositoryProvider).flowEvolution(
    regime: query.regime,
    start: query.start,
    end: query.end,
    granularity: query.granularity,
    accountIds: query.accountIds,
    categoryIds: query.categoryIds,
    counterpartyIds: query.counterpartyIds,
    tagIds: query.tagIds,
    transactionTypes: query.transactionTypes,
    transactionStatuses: query.transactionStatuses,
  );
});

/// §6.2 — Receitas × despesas × resultado, com comparação.
final flowSeriesProvider = FutureProvider.autoDispose.family<FlowSeries, FlowQuery>((
  ref,
  query,
) {
  ref.watch(analyticsDataRevisionProvider);
  return ref.watch(analyticsRepositoryProvider).flowSeries(
    regime: query.regime,
    start: query.start,
    end: query.end,
    granularity: query.granularity,
    comparison: query.comparison,
    accountIds: query.accountIds,
    categoryIds: query.categoryIds,
    counterpartyIds: query.counterpartyIds,
    tagIds: query.tagIds,
    transactionTypes: query.transactionTypes,
    transactionStatuses: query.transactionStatuses,
  );
});

/// §6.3 — Saldo consolidado e por conta.
final balanceSeriesProvider =
    FutureProvider.autoDispose.family<BalanceSeries, BalanceQuery>((
  ref,
  query,
) {
  ref.watch(analyticsDataRevisionProvider);
  return ref.watch(analyticsRepositoryProvider).balanceSeries(
    start: query.start,
    end: query.end,
    granularity: query.granularity,
    comparison: query.comparison,
    accountIds: query.accountIds,
  );
});

/// §5.4 — Principais categorias de despesas (regime econômico).
final expenseByCategoryProvider =
    FutureProvider.autoDispose.family<List<CategoryBreakdown>, FlowQuery>((
  ref,
  query,
) {
  ref.watch(analyticsDataRevisionProvider);
  return ref.watch(analyticsRepositoryProvider).expenseByCategory(
    start: query.start,
    end: query.end,
    accountIds: query.accountIds,
    categoryIds: query.categoryIds,
    counterpartyIds: query.counterpartyIds,
    tagIds: query.tagIds,
    transactionTypes: query.transactionTypes,
    transactionStatuses: query.transactionStatuses,
  );
});

/// Opções dos seletores de filtro (§4.4).
final filterOptionsProvider = FutureProvider<FilterOptions>(
  (ref) => ref.watch(analyticsRepositoryProvider).filterOptions(),
);

/// Alertas de qualidade material (§15 Fase 1).
final qualitySummaryProvider = FutureProvider<QualitySummary>(
  (ref) => ref.watch(analyticsRepositoryProvider).qualitySummary(),
);

// ---- Fase 3: Dívidas e Cartões ----

/// Filtro local de contratos (vazio = todos) da aba Dívidas e Cartões.
class DebtLoanFilter extends Notifier<List<String>> {
  @override
  List<String> build() => const [];

  void set(List<String> ids) =>
      state = List.unmodifiable(ids.toSet().toList()..sort());
}

final debtLoanIdsProvider =
    NotifierProvider<DebtLoanFilter, List<String>>(DebtLoanFilter.new);

/// Chave de consulta de dívidas (período/granularidade/contratos).
final debtQueryProvider = Provider<DebtQuery>(
  (ref) => DebtQuery.fromFilters(
    ref.watch(dashboardFiltersProvider),
    loanIds: ref.watch(debtLoanIdsProvider),
  ),
);

String _referenceDate(DateTime now) => _iso(now);

/// Indicadores da aba Dívidas e Cartões (§9.1).
final debtSummaryProvider = FutureProvider<DebtSummary>((ref) {
  ref.watch(analyticsDataRevisionProvider);
  final today = _referenceDate(ref.watch(nowProvider));
  return ref.watch(analyticsRepositoryProvider).debtSummary(
    referenceDate: today,
  );
});

/// §9.2 — Evolução do saldo devedor (posição prevista × realizada).
final debtEvolutionProvider =
    FutureProvider.autoDispose.family<DebtEvolution, DebtQuery>((
  ref,
  query,
) {
  ref.watch(analyticsDataRevisionProvider);
  return ref.watch(analyticsRepositoryProvider).debtEvolution(
    start: query.start,
    end: query.end,
    granularity: query.granularity,
    loanIds: query.loanIds,
  );
});

/// §9.3 — Composição das prestações (amortização/juros/encargos).
final debtCompositionProvider =
    FutureProvider.autoDispose.family<DebtComposition, DebtQuery>((
  ref,
  query,
) {
  ref.watch(analyticsDataRevisionProvider);
  return ref.watch(analyticsRepositoryProvider).debtComposition(
    start: query.start,
    end: query.end,
    granularity: query.granularity,
    loanIds: query.loanIds,
  );
});

/// §9.4 — Compromissos futuros com dívidas.
final debtFutureScheduleProvider =
    FutureProvider.autoDispose.family<DebtFutureSchedule, DebtQuery>((
  ref,
  query,
) {
  ref.watch(analyticsDataRevisionProvider);
  final today = _referenceDate(ref.watch(nowProvider));
  return ref.watch(analyticsRepositoryProvider).debtFutureSchedule(
    referenceDate: today,
    months: 12,
    loanIds: query.loanIds,
  );
});

/// §9.5 — Comprometimento mensal da renda.
final debtCommitmentProvider =
    FutureProvider.autoDispose.family<DebtCommitment, DebtQuery>((
  ref,
  query,
) {
  ref.watch(analyticsDataRevisionProvider);
  return ref.watch(analyticsRepositoryProvider).debtIncomeCommitment(
    start: query.start,
    end: query.end,
    granularity: query.granularity,
  );
});

/// Custos financeiros acumulados e relativos à renda.
final financialCostsProvider =
    FutureProvider.autoDispose.family<FinancialCosts, DebtQuery>((
  ref,
  query,
) {
  ref.watch(analyticsDataRevisionProvider);
  return ref.watch(analyticsRepositoryProvider).financialCosts(
    start: query.start,
    end: query.end,
    granularity: query.granularity,
    loanIds: query.loanIds,
  );
});

/// §9.6 — Evolução das faturas por cartão.
final invoiceEvolutionProvider =
    FutureProvider.autoDispose.family<InvoiceEvolution, DebtQuery>((
  ref,
  query,
) {
  ref.watch(analyticsDataRevisionProvider);
  return ref.watch(analyticsRepositoryProvider).invoiceEvolution(
    start: query.start,
    end: query.end,
    granularity: query.granularity,
  );
});

/// Lista de contratos para drill-down (§11.1).
final loanContractsProvider = FutureProvider<List<LoanContractSummary>>((ref) {
  ref.watch(analyticsDataRevisionProvider);
  return ref.watch(analyticsRepositoryProvider).loanContracts();
});

/// Lista de faturas para drill-down (§11.1).
final invoicesProvider = FutureProvider<List<InvoiceListItem>>((ref) {
  ref.watch(analyticsDataRevisionProvider);
  return ref.watch(analyticsRepositoryProvider).invoices();
});

/// Parcelas de um contrato para drill-down.
final loanInstallmentsProvider =
    FutureProvider.autoDispose.family<List<LoanInstallment>, int>((ref, loanId) {
  ref.watch(analyticsDataRevisionProvider);
  return ref.watch(analyticsRepositoryProvider).loanInstallments(loanId);
});

// ---- Fase 4: Despesas, receitas por origem, projeção e alertas ----

/// §7.2/§7.4 — Composição de despesas por categoria (ranking + mensal).
final expenseCompositionProvider =
    FutureProvider.autoDispose.family<CategoryComposition, FlowQuery>((
  ref,
  query,
) {
  ref.watch(analyticsDataRevisionProvider);
  return ref.watch(analyticsRepositoryProvider).expenseComposition(
    start: query.start,
    end: query.end,
    granularity: query.granularity,
    accountIds: query.accountIds,
    categoryIds: query.categoryIds,
    counterpartyIds: query.counterpartyIds,
    tagIds: query.tagIds,
    transactionTypes: query.transactionTypes,
    transactionStatuses: query.transactionStatuses,
  );
});

/// §6.4 — Composição das receitas por origem.
final incomeCompositionProvider =
    FutureProvider.autoDispose.family<CategoryComposition, FlowQuery>((
  ref,
  query,
) {
  ref.watch(analyticsDataRevisionProvider);
  return ref.watch(analyticsRepositoryProvider).incomeComposition(
    start: query.start,
    end: query.end,
    granularity: query.granularity,
    accountIds: query.accountIds,
    categoryIds: query.categoryIds,
    counterpartyIds: query.counterpartyIds,
    tagIds: query.tagIds,
    transactionTypes: query.transactionTypes,
    transactionStatuses: query.transactionStatuses,
  );
});

/// §6.5 — Despesas fixas × variáveis.
final expenseByNatureProvider =
    FutureProvider.autoDispose.family<ExpenseNature, FlowQuery>((
  ref,
  query,
) {
  ref.watch(analyticsDataRevisionProvider);
  return ref.watch(analyticsRepositoryProvider).expenseByNature(
    start: query.start,
    end: query.end,
    granularity: query.granularity,
    accountIds: query.accountIds,
    categoryIds: query.categoryIds,
    counterpartyIds: query.counterpartyIds,
    tagIds: query.tagIds,
    transactionTypes: query.transactionTypes,
    transactionStatuses: query.transactionStatuses,
  );
});

/// §7.6 — Ranking de estabelecimentos.
final expenseByCounterpartyProvider =
    FutureProvider.autoDispose.family<List<CounterpartyRanking>, FlowQuery>((
  ref,
  query,
) {
  ref.watch(analyticsDataRevisionProvider);
  return ref.watch(analyticsRepositoryProvider).expenseByCounterparty(
    start: query.start,
    end: query.end,
    accountIds: query.accountIds,
    categoryIds: query.categoryIds,
    counterpartyIds: query.counterpartyIds,
    tagIds: query.tagIds,
    transactionTypes: query.transactionTypes,
    transactionStatuses: query.transactionStatuses,
  );
});

/// §7.5 — Orçado × realizado.
final budgetVsActualProvider =
    FutureProvider.autoDispose.family<List<BudgetVsActual>, FlowQuery>((
  ref,
  query,
) {
  ref.watch(analyticsDataRevisionProvider);
  return ref.watch(analyticsRepositoryProvider).budgetVsActual(
    start: query.start,
    end: query.end,
  );
});

/// §5.5 — Próximos vencimentos (30 dias).
final upcomingDueProvider = FutureProvider<List<UpcomingDue>>((ref) {
  ref.watch(analyticsDataRevisionProvider);
  final today = _referenceDate(ref.watch(nowProvider));
  return ref.watch(analyticsRepositoryProvider).upcomingDue(
    referenceDate: today,
  );
});

/// §6.6 — Projeção de caixa (motor completo, contrato `CashFlowForecast`).
///
/// Horizonte selecionável (§6.6 "Selecionar 30, 60, 90 ou 180 dias").
class ForecastHorizon extends Notifier<int> {
  @override
  int build() => 30;

  void set(int days) => state = days;
}

final forecastHorizonProvider =
    NotifierProvider<ForecastHorizon, int>(ForecastHorizon.new);

final cashFlowForecastProvider = FutureProvider<CashFlowForecast>((ref) {
  ref.watch(analyticsDataRevisionProvider);
  final today = _referenceDate(ref.watch(nowProvider));
  final horizon = ref.watch(forecastHorizonProvider);
  return ref.watch(analyticsRepositoryProvider).cashFlowForecast(
    referenceDate: today,
    days: horizon,
  );
});

/// §5.6 — Alertas financeiros.
final alertsProvider = FutureProvider<List<AlertOccurrence>>((ref) {
  ref.watch(analyticsDataRevisionProvider);
  return ref.watch(analyticsRepositoryProvider).alerts();
});

/// §5.6 — Regras de alerta.
final alertRulesProvider = FutureProvider<List<AlertRule>>((ref) {
  ref.watch(analyticsDataRevisionProvider);
  return ref.watch(analyticsRepositoryProvider).alertRules();
});

/// §19.1 — Central de pendências (ocorrências de qualidade).
final qualityOccurrencesProvider = FutureProvider<List<QualityOccurrence>>((ref) {
  ref.watch(analyticsDataRevisionProvider);
  return ref.watch(analyticsRepositoryProvider).qualityOccurrences();
});

// ---- Fase 6: Patrimônio e reserva de emergência ----

/// Horizonte da reserva de emergência (§5.2): 6 ou 12 meses.
class ReserveHorizon extends Notifier<int> {
  @override
  int build() => 6;

  void set(int months) => state = months;
}

final reserveHorizonProvider =
    NotifierProvider<ReserveHorizon, int>(ReserveHorizon.new);

/// §8.1 — Indicadores de patrimônio (ativos, passivos, PL).
final netWorthSummaryProvider = FutureProvider<NetWorthSummary>((ref) {
  ref.watch(analyticsDataRevisionProvider);
  final today = _referenceDate(ref.watch(nowProvider));
  return ref.watch(analyticsRepositoryProvider).netWorthSummary(
    referenceDate: today,
  );
});

/// §8.2 — Evolução patrimonial (posição no fechamento de cada período).
final netWorthEvolutionProvider = FutureProvider.autoDispose<NetWorthEvolution>((
  ref,
) {
  ref.watch(analyticsDataRevisionProvider);
  final filters = ref.watch(dashboardFiltersProvider);
  return ref.watch(analyticsRepositoryProvider).netWorthEvolution(
    start: filters.start,
    end: filters.end,
    granularity: filters.granularity,
  );
});

/// §8.5 — Variação mensal do patrimônio líquido.
final netWorthVariationProvider =
    FutureProvider.autoDispose<NetWorthVariation>((ref) {
  ref.watch(analyticsDataRevisionProvider);
  final filters = ref.watch(dashboardFiltersProvider);
  return ref.watch(analyticsRepositoryProvider).netWorthVariation(
    start: filters.start,
    end: filters.end,
    granularity: filters.granularity,
  );
});

/// §8.3 — Composição dos ativos (posição atual).
final assetCompositionProvider = FutureProvider<List<AssetCompositionItem>>((ref) {
  ref.watch(analyticsDataRevisionProvider);
  final today = _referenceDate(ref.watch(nowProvider));
  return ref.watch(analyticsRepositoryProvider).assetComposition(
    referenceDate: today,
  );
});

/// §8.4 — Composição dos passivos (posição atual).
final liabilityCompositionProvider =
    FutureProvider<List<AssetCompositionItem>>((ref) {
  ref.watch(analyticsDataRevisionProvider);
  final today = _referenceDate(ref.watch(nowProvider));
  return ref.watch(analyticsRepositoryProvider).liabilityComposition(
    referenceDate: today,
  );
});

/// §5.2 — Cobertura da reserva de emergência (multidimensional).
final emergencyReserveProvider = FutureProvider<EmergencyReserve>((ref) {
  ref.watch(analyticsDataRevisionProvider);
  final today = _referenceDate(ref.watch(nowProvider));
  final horizon = ref.watch(reserveHorizonProvider);
  return ref.watch(analyticsRepositoryProvider).emergencyReserve(
    referenceDate: today,
    horizonMonths: horizon,
  );
});

// ---- Fase 7: outliers estatísticos (§19.1) ----

/// §19.1 — Despesas atípicas detectadas automaticamente, com override manual.
final outliersProvider =
    FutureProvider.autoDispose.family<List<OutlierTransaction>, FlowQuery>((
  ref,
  query,
) {
  ref.watch(analyticsDataRevisionProvider);
  return ref.watch(analyticsRepositoryProvider).outliers(
    start: query.start,
    end: query.end,
    accountIds: query.accountIds,
    categoryIds: query.categoryIds,
    counterpartyIds: query.counterpartyIds,
    tagIds: query.tagIds,
    transactionTypes: query.transactionTypes,
  );
});
