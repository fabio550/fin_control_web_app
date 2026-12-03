import 'package:fin_control_web_app/application/analytics_providers.dart';
import 'package:fin_control_web_app/application/analytics_repository.dart';
import 'package:fin_control_web_app/domain/analytics_models.dart';
import 'package:fin_control_web_app/presentation/widgets/dashboard/emergency_reserve_card.dart';
import 'package:fin_control_web_app/presentation/widgets/dashboard/net_worth_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('modelos da Fase 6 fazem o parsing dos contratos JSON', () {
    final summary = NetWorthSummary.fromJson({
      'reference_date': '2026-11-18',
      'total_assets_cents': 70000,
      'total_liabilities_cents': 30000,
      'net_worth_cents': 40000,
      'net_worth_variation_cents': 10000,
      'liabilities_to_assets_percent': 42.86,
    });
    expect(summary.netWorthCents, 40000);
    expect(summary.liabilitiesToAssetsPercent, 42.86);

    final evolution = NetWorthEvolution.fromJson({
      'granularity': 'month',
      'series': [
        {
          'period': '2026-01',
          'bucket_end': '2026-01-31',
          'assets_cents': 70000,
          'liabilities_cents': 30000,
          'net_worth_cents': 40000,
          'coverage': {
            'state': 'com_dados',
            'since': '2026-01-01',
            'accounts_without_coverage': <String>[],
          },
        },
      ],
    });
    expect(evolution.series.first.netWorthCents, 40000);
    expect(evolution.series.first.coverage.state, CoverageState.comDados);

    final item = AssetCompositionItem.fromJson({
      'class': 'vehicles',
      'label': 'Veículos',
      'value_cents': 20000,
    });
    expect(item.className, 'vehicles');
    expect(item.valueCents, 20000);

    final reserve = EmergencyReserve.fromJson({
      'reference_date': '2026-11-18',
      'horizon_months': 6,
      'liquid_assets_cents': 40000,
      'designated_reserve_cents': 30000,
      'reserve_cents': 30000,
      'reserve_source': 'designada',
      'references': [
        {
          'base': 'essential',
          'label': 'Gastos essenciais',
          'monthly_cents': 10000,
          'coverage_months': 3.0,
          'target_cents': 60000,
          'coverage_percent': 50.0,
        },
        {
          'base': 'consumption',
          'label': 'Padrão de consumo',
          'monthly_cents': 15000,
          'coverage_months': 2.0,
          'target_cents': 90000,
          'coverage_percent': 33.33,
        },
      ],
    });
    expect(reserve.reserveSource, 'designada');
    expect(reserve.references.first.coverageMonths, 3.0);
    expect(reserve.references.last.monthlyCents, 15000);
  });

  testWidgets('aba Patrimônio renderiza KPIs e gráficos §8.1–§8.5', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          analyticsRepositoryProvider.overrideWithValue(_NetWorthRepository()),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: NetWorthSection()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ativos totais'), findsOneWidget);
    expect(find.text('Passivos totais'), findsOneWidget);
    // "Patrimônio líquido" aparece no KPI e na legenda do gráfico de evolução.
    expect(find.text('Patrimônio líquido'), findsWidgets);
    expect(find.text('Relação passivos/ativos'), findsOneWidget);
    expect(find.text('Evolução patrimonial'), findsOneWidget);
    expect(find.text('Composição dos ativos'), findsOneWidget);
    expect(find.text('Distribuição das obrigações'), findsOneWidget);
    expect(
      find.text('Variação mensal do patrimônio líquido'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('card da reserva de emergência renderiza §5.2', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          analyticsRepositoryProvider.overrideWithValue(_NetWorthRepository()),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(width: 800, child: EmergencyReserveCard()),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Reserva de emergência'), findsOneWidget);
    expect(find.text('Gastos essenciais'), findsOneWidget);
    expect(find.text('Padrão de consumo'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _NetWorthRepository implements AnalyticsRepository {
  @override
  Future<NetWorthSummary> netWorthSummary({required String referenceDate}) async =>
      const NetWorthSummary(
        referenceDate: '2026-11-18',
        totalAssetsCents: 70000,
        totalLiabilitiesCents: 30000,
        netWorthCents: 40000,
        netWorthVariationCents: 10000,
        liabilitiesToAssetsPercent: 42.86,
      );

  @override
  Future<NetWorthEvolution> netWorthEvolution({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
  }) async => NetWorthEvolution(
    granularity: granularity,
    series: [
      NetWorthEvolutionPoint(
        period: '2026-01',
        bucketEnd: '2026-01-31',
        assetsCents: 70000,
        liabilitiesCents: 30000,
        netWorthCents: 40000,
        coverage: const CoverageInfo(
          state: CoverageState.comDados,
          since: '2026-01-01',
          accountsWithoutCoverage: [],
        ),
      ),
      NetWorthEvolutionPoint(
        period: '2026-02',
        bucketEnd: '2026-02-28',
        assetsCents: 70000,
        liabilitiesCents: 20000,
        netWorthCents: 50000,
        coverage: const CoverageInfo(
          state: CoverageState.comDados,
          since: '2026-01-01',
          accountsWithoutCoverage: [],
        ),
      ),
    ],
  );

  @override
  Future<NetWorthVariation> netWorthVariation({
    required String start,
    required String end,
    TimeGranularity granularity = TimeGranularity.month,
  }) async => NetWorthVariation(
    granularity: granularity,
    series: const [
      NetWorthVariationPoint(
        period: '2026-01',
        bucketEnd: '2026-01-31',
        variationCents: null,
      ),
      NetWorthVariationPoint(
        period: '2026-02',
        bucketEnd: '2026-02-28',
        variationCents: 10000,
      ),
      NetWorthVariationPoint(
        period: '2026-03',
        bucketEnd: '2026-03-31',
        variationCents: -5000,
      ),
    ],
  );

  @override
  Future<List<AssetCompositionItem>> assetComposition({
    required String referenceDate,
  }) async => const [
    AssetCompositionItem(
      className: 'cash_and_accounts',
      label: 'Dinheiro e contas',
      valueCents: 50000,
    ),
    AssetCompositionItem(
      className: 'vehicles',
      label: 'Veículos',
      valueCents: 20000,
    ),
  ];

  @override
  Future<List<AssetCompositionItem>> liabilityComposition({
    required String referenceDate,
  }) async => const [
    AssetCompositionItem(
      className: 'loans',
      label: 'Empréstimos e financiamentos',
      valueCents: 30000,
    ),
  ];

  @override
  Future<EmergencyReserve> emergencyReserve({
    required String referenceDate,
    int horizonMonths = 6,
  }) async => EmergencyReserve(
    referenceDate: referenceDate,
    horizonMonths: horizonMonths,
    liquidAssetsCents: 40000,
    designatedReserveCents: 30000,
    reserveCents: 30000,
    reserveSource: 'designada',
    references: const [
      ReserveReference(
        base: 'essential',
        label: 'Gastos essenciais',
        monthlyCents: 10000,
        coverageMonths: 3.0,
        targetCents: 60000,
        coveragePercent: 50.0,
      ),
      ReserveReference(
        base: 'consumption',
        label: 'Padrão de consumo',
        monthlyCents: 15000,
        coverageMonths: 2.0,
        targetCents: 90000,
        coveragePercent: 33.33,
      ),
    ],
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
