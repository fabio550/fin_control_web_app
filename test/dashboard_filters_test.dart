import 'package:fin_control_web_app/domain/analytics_models.dart';
import 'package:fin_control_web_app/domain/dashboard_filters.dart';
import 'package:fin_control_web_app/domain/dashboard_period.dart';
import 'package:flutter_test/flutter_test.dart';

DashboardFilterState _filters({
  AnalyticsRegime regime = AnalyticsRegime.competencia,
  TimeGranularity granularity = TimeGranularity.month,
  ComparisonMode comparison = ComparisonMode.none,
  List<String> accountIds = const [],
  List<String> cardIds = const [],
  List<String> categoryIds = const [],
  List<String> counterpartyIds = const [],
  List<String> tagIds = const [],
  List<String> transactionTypes = const [],
  List<String> transactionStatuses = const [],
}) =>
    DashboardFilterState(
      regime: regime,
      start: '2026-11-01',
      end: '2026-11-30',
      granularity: granularity,
      comparison: comparison,
      accountIds: accountIds,
      cardIds: cardIds,
      categoryIds: categoryIds,
      counterpartyIds: counterpartyIds,
      tagIds: tagIds,
      transactionTypes: transactionTypes,
      transactionStatuses: transactionStatuses,
    );

void main() {
  group('DashboardFilterState (igualdade por valor, §18.2)', () {
    test('copyWith normaliza a ordem das coleções', () {
      final base = _filters();
      final a = base.copyWith(accountIds: ['2', '1']);
      final b = base.copyWith(accountIds: ['1', '2']);
      expect(a.accountIds, ['1', '2']);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });

    test('filtros iguais por valor têm hashCode igual', () {
      final a = _filters(categoryIds: ['1'], counterpartyIds: ['2']);
      final b = _filters(categoryIds: ['1'], counterpartyIds: ['2']);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });
  });

  group('Chaves de consulta (métrica × dimensão, §4.4)', () {
    test('FlowQuery mescla conta e cartão em account_ids', () {
      final query = FlowQuery.fromFilters(
        _filters(accountIds: ['1'], cardIds: ['2']),
      );
      expect(query.accountIds, ['1', '2']);
    });

    test('BalanceQuery exclui cartão, categoria e regime (§4.4)', () {
      final query = BalanceQuery.fromFilters(
        _filters(
          regime: AnalyticsRegime.caixa,
          accountIds: ['1'],
          cardIds: ['2'],
          categoryIds: ['9'],
          counterpartyIds: ['7'],
        ),
      );
      expect(query.accountIds, ['1']);
    });

    test('mudar categoria altera FlowQuery mas não BalanceQuery', () {
      final base = _filters();
      final withCategory = base.copyWith(categoryIds: ['1']);
      expect(FlowQuery.fromFilters(base), isNot(FlowQuery.fromFilters(withCategory)));
      expect(BalanceQuery.fromFilters(base), BalanceQuery.fromFilters(withCategory));
    });

    test('mudar regime altera FlowQuery mas não BalanceQuery', () {
      final base = _filters();
      final caixa = base.copyWith(regime: AnalyticsRegime.caixa);
      expect(FlowQuery.fromFilters(base), isNot(FlowQuery.fromFilters(caixa)));
      expect(BalanceQuery.fromFilters(base), BalanceQuery.fromFilters(caixa));
    });
  });

  group('Matriz de aplicabilidade (§4.4)', () {
    test('fluxos aceitam categoria, regime e comparação', () {
      expect(
        MetricApplicability.applies(
          DashboardMetric.flowSeries,
          FilterDimension.category,
        ),
        isTrue,
      );
      expect(
        MetricApplicability.applies(
          DashboardMetric.flowSeries,
          FilterDimension.regime,
        ),
        isTrue,
      );
    });

    test('posições rejeitam categoria, regime e tipo de transação', () {
      expect(
        MetricApplicability.applies(
          DashboardMetric.balanceSeries,
          FilterDimension.category,
        ),
        isFalse,
      );
      expect(
        MetricApplicability.applies(
          DashboardMetric.balanceSeries,
          FilterDimension.regime,
        ),
        isFalse,
      );
      expect(
        MetricApplicability.applies(
          DashboardMetric.balanceSeries,
          FilterDimension.transactionType,
        ),
        isFalse,
      );
      expect(
        MetricApplicability.applies(
          DashboardMetric.balanceSeries,
          FilterDimension.account,
        ),
        isTrue,
      );
    });
  });

  group('Preferências persistidas (§15 Fase 2)', () {
    test('round-trip preserva preferências básicas e filtros', () {
      final filters = _filters(
        regime: AnalyticsRegime.caixa,
        granularity: TimeGranularity.week,
        comparison: ComparisonMode.previousYear,
        accountIds: ['2', '1'],
        categoryIds: ['3'],
      );
      final restored = DashboardFilterState.fromPrefs(
        filters.toPrefsJson(),
        monthStart: '2026-11-01',
        today: '2026-11-30',
      );
      expect(restored.regime, AnalyticsRegime.caixa);
      expect(restored.granularity, TimeGranularity.week);
      expect(restored.comparison, ComparisonMode.previousYear);
      expect(restored.accountIds, ['1', '2']);
      expect(restored.categoryIds, ['3']);
    });
  });

  group('Períodos pré-definidos (§4.1)', () {
    test('Últimos 5 anos usa granularidade anual e está sempre disponível', () {
      final range = periodRange(
        DashboardPeriodPreset.last5years,
        DateTime(2026, 11, 17),
      );
      expect(range.start, '2022-01-01');
      expect(range.end, '2026-11-17');
      expect(range.granularity, TimeGranularity.year);
    });

    test('Últimos 7 dias é diário', () {
      final range = periodRange(
        DashboardPeriodPreset.last7days,
        DateTime(2026, 11, 17),
      );
      expect(range.start, '2026-11-11');
      expect(range.end, '2026-11-17');
      expect(range.granularity, TimeGranularity.day);
    });
  });
}
