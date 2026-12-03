import 'package:fin_control_web_app/domain/analytics_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('CashFlowForecast parseia o contrato aditivo da Fase 5 (§6.6)', () {
    final forecast = CashFlowForecast.fromJson({
      'reference_date': '2026-11-18',
      'horizon_days': 30,
      'estimated': true,
      'starting_balance_cents': 100000,
      'ending_balance_cents': 75000,
      'minimum_balance_cents': -5000,
      'total_inflows_cents': 10000,
      'total_outflows_cents': 35000,
      'cutoff_date': '2026-11-18',
      'scenario': {
        'name': 'otimista',
        'premises': {
          'variable_income_monthly_cents': 10000,
          'volatility_percent': 20,
          'direction': 'otimista',
          'variable_income_cents_effective': 12000,
        },
      },
      'historical_series': [
        {'date': '2026-11-17', 'balance_cents': 98000},
        {'date': '2026-11-18', 'balance_cents': 100000},
      ],
      'series': [
        {
          'date': '2026-11-18',
          'balance_cents': 100000,
          'inflows_cents': 0,
          'outflows_cents': 0,
        },
        {
          'date': '2026-11-19',
          'balance_cents': 95000,
          'inflows_cents': 0,
          'outflows_cents': 5000,
        },
      ],
    });

    expect(forecast.estimated, isTrue);
    expect(forecast.minimumBalanceCents, -5000);
    expect(forecast.scenarioName, 'otimista');
    expect(forecast.premises, isNotNull);
    expect(forecast.premises!['volatility_percent'], 20);
    expect(forecast.cutoffDate, '2026-11-18');
    expect(forecast.historicalSeries.length, 2);
    expect(forecast.historicalSeries.last.balanceCents, 100000);
    expect(forecast.series.length, 2);
  });

  test('CashFlowForecast mantém compatibilidade com o contrato mínimo', () {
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

    expect(forecast.scenarioName, 'base');
    expect(forecast.premises, isNull);
    expect(forecast.cutoffDate, '2026-11-18');
    expect(forecast.historicalSeries, isEmpty);
    expect(forecast.series.length, 1);
  });
}
