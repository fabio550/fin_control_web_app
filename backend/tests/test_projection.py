"""Testes unitários do motor de projeções de caixa (§6.6, §12.5).

O motor é independente das visualizações e tem especificação própria:
entradas (eventos programados + saldo + cenário), premissas explícitas e saídas
no contrato `CashFlowForecast`. Estes testes cobrem a função pura
`project_series` e a expansão determinística de recorrências.
"""
import unittest

from app.projection import (
    ScheduleEvent,
    Scenario,
    expand_recurrence,
    otimista,
    pessimista,
    project_series,
)


def _ev(kind, flow, date, amount, etype, eid):
    return ScheduleEvent(kind=kind, flow=flow, date=date,
                         amount_cents=amount, entity_type=etype, entity_id=eid)


class ProjectSeriesTest(unittest.TestCase):
    """Aceite §15 Fase 5: motor substitui a projeção mínima sem mudar o contrato."""

    def test_reproduces_minimal_forecast_contract(self):
        events = [
            _ev('parcela_emprestimo', 'expense', '2026-12-10', 30000,
                'loan_installment', 1),
            _ev('recorrente', 'expense', '2026-11-25', 5000,
                'recurring_transaction', 1),
            _ev('recorrente', 'income', '2026-11-30', 10000,
                'recurring_transaction', 2),
        ]
        out = project_series(events, 100000, '2026-11-18', 30)
        self.assertEqual(out['starting_balance_cents'], 100000)
        self.assertEqual(out['ending_balance_cents'], 75000)
        self.assertEqual(out['minimum_balance_cents'], 75000)
        self.assertEqual(out['total_inflows_cents'], 10000)
        self.assertEqual(out['total_outflows_cents'], 35000)
        self.assertIs(out['estimated'], True)
        self.assertEqual(out['horizon_days'], 30)
        self.assertEqual(len(out['series']), 30)
        self.assertEqual(out['series'][0]['date'], '2026-11-18')
        by_date = {p['date']: p for p in out['series']}
        self.assertEqual(by_date['2026-11-25']['outflows_cents'], 5000)
        self.assertEqual(by_date['2026-11-30']['inflows_cents'], 10000)
        self.assertEqual(by_date['2026-12-10']['outflows_cents'], 30000)

    def test_reproducible_for_same_premises(self):
        events = [
            _ev('fatura', 'expense', '2026-12-05', 12345, 'invoice', 1),
        ]
        a = project_series(events, 50000, '2026-11-18', 30)
        b = project_series(events, 50000, '2026-11-18', 30)
        self.assertEqual(a, b)


class ScenarioTest(unittest.TestCase):
    """Aceite: cenários de renda variável e volatilidade com premissas explícitas."""

    def test_variable_income_scenarios_and_volatility(self):
        base = Scenario('base', variable_income_monthly_cents=10000,
                        volatility_percent=20)
        pes = pessimista(10000, 20)
        oti = otimista(10000, 20)
        self.assertEqual(base.variable_income_cents(), 10000)
        self.assertEqual(pes.variable_income_cents(), 8000)
        self.assertEqual(oti.variable_income_cents(), 12000)

    def test_scenario_premises_are_explicit_and_reproducible(self):
        scenario = pessimista(10000, 20)
        out = project_series([], 0, '2026-11-18', 30, scenario=scenario)
        premises = out['scenario']['premises']
        self.assertEqual(premises['variable_income_monthly_cents'], 10000)
        self.assertEqual(premises['volatility_percent'], 20)
        self.assertEqual(premises['direction'], 'pessimista')
        # Reproduzível por conjunto de premissas.
        again = project_series([], 0, '2026-11-18', 30, scenario=scenario)
        self.assertEqual(out, again)

    def test_variable_income_adds_monthly_inflow_from_next_month(self):
        # Renda variável mensal de 10000, primeiro evento = 1º dia do mês seguinte.
        scenario = Scenario('base', variable_income_monthly_cents=10000)
        out = project_series([], 0, '2026-11-18', 60, scenario=scenario)
        by_date = {p['date']: p for p in out['series']}
        self.assertEqual(by_date['2026-12-01']['inflows_cents'], 10000)
        self.assertEqual(by_date['2027-01-01']['inflows_cents'], 10000)
        self.assertEqual(out['total_inflows_cents'], 20000)


class RecurrenceExpansionTest(unittest.TestCase):
    """Aceite: recorrências expandem por frequência e respeitam `end_date`."""

    def test_monthly_weekly_yearly(self):
        self.assertEqual(
            expand_recurrence('monthly', '2026-11-20', None, '2027-02-20'),
            ['2026-11-20', '2026-12-20', '2027-01-20', '2027-02-20'])
        self.assertEqual(
            expand_recurrence('weekly', '2026-11-20', None, '2026-12-11'),
            ['2026-11-20', '2026-11-27', '2026-12-04', '2026-12-11'])
        self.assertEqual(
            expand_recurrence('yearly', '2024-02-29', None, '2027-02-28'),
            ['2024-02-29', '2025-02-28', '2026-02-28', '2027-02-28'])

    def test_end_date_limits_occurrences(self):
        self.assertEqual(
            expand_recurrence('monthly', '2026-11-20', '2026-12-20', '2027-02-20'),
            ['2026-11-20', '2026-12-20'])


if __name__ == '__main__':
    unittest.main()
