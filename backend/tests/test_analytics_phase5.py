"""Testes de integração da Fase 5 — motor completo de projeções (§6.6, §12.5).

Cobrem o motor integrado à camada analítica materializada: deduplicação de
obrigações representadas por mais de uma fonte, expansão de recorrências,
exclusão determinística de recorrências soft-deletadas, backtesting quando há
histórico, não-contaminação dos indicadores históricos por estimativas e o
contrato de isolamento com dois usuários (§18.6).
"""
import sqlite3
import unittest
from datetime import date

from app.analytics import (
    AnalyticsRepository,
    _ensure_infra,
    rebuild_analytics,
)
from app.projection import Scenario, otimista, pessimista

TODAY = date(2026, 11, 18)


def _conn(tables):
    conn = sqlite3.connect(':memory:')
    conn.row_factory = sqlite3.Row
    _ensure_infra(conn)
    rebuild_analytics(conn, tables, today=TODAY)
    return conn


def _accounts(user='1', initial='0'):
    return {
        'accounts': [
            {'id': '1', 'user_id': user, 'name': 'Conta Corrente',
             'type': 'checking', 'initial_balance_cents': initial,
             'currency': 'BRL'},
        ],
    }


def _loan(tables, installment_id='1', due='2026-12-10', amount='30000',
          status='pending', transaction_id=None, user='1'):
    tables.setdefault('loan_contracts', []).append({
        'id': '1', 'user_id': user, 'account_id': '1', 'name': 'Empréstimo',
        'total_amount_cents': amount, 'total_installments': '3',
        'start_date': '2026-01-01', 'type': 'personal_loan', 'status': 'active',
    })
    tables.setdefault('loan_installments', []).append({
        'id': installment_id, 'loan_id': '1', 'installment_number': '1',
        'due_date': due, 'total_amount_cents': amount,
        'principal_amount_cents': amount, 'interest_amount_cents': '0',
        'fees_amount_cents': '0', 'status': status,
        **({'transaction_id': transaction_id} if transaction_id else {}),
    })
    return tables


class ForecastEngineIntegrationTest(unittest.TestCase):
    """Motor substitui a projeção mínima sem quebrar o contrato `CashFlowForecast`."""

    def test_contract_includes_scenario_premises_cutoff_and_history(self):
        tables = _accounts('1', '100000')
        _loan(tables)
        repo = AnalyticsRepository(1, _conn(tables))
        out = repo.cash_flow_forecast('2026-11-18', days=30)
        # Contrato existente preservado.
        for key in ('reference_date', 'horizon_days', 'estimated',
                    'starting_balance_cents', 'ending_balance_cents',
                    'minimum_balance_cents', 'total_inflows_cents',
                    'total_outflows_cents', 'series'):
            self.assertIn(key, out)
        # Aditivos do motor: cenário + premissas + data de corte + histórico.
        self.assertIn('scenario', out)
        self.assertIn('premises', out['scenario'])
        self.assertEqual(out['cutoff_date'], '2026-11-18')
        self.assertIn('historical_series', out)
        self.assertEqual(out['ending_balance_cents'], 100000 - 30000)

    def test_projection_never_enters_historical_indicators(self):
        tables = _accounts('1', '100000')
        _loan(tables)  # parcela futura (não paga) em 2026-12-10
        repo = AnalyticsRepository(1, _conn(tables))
        # O indicador histórico (caixa realizado) não contém a parcela futura.
        cash = repo.cash_totals('2026-11-18', '2026-12-17')
        self.assertEqual(cash['outflow_cents'], 0)
        # A projeção, porém, contém a obrigação futura.
        forecast = repo.cash_flow_forecast('2026-11-18', days=30)
        self.assertEqual(forecast['total_outflows_cents'], 30000)


class DedupIntegrationTest(unittest.TestCase):
    """§6.6 — obrigações representadas por mais de uma fonte não são contadas duas vezes."""

    def test_no_double_count_loan_installment_and_linked_pending_transaction(self):
        tables = _accounts('1', '0')
        _loan(tables, transaction_id='10')
        tables['transactions'] = [{
            'id': '10', 'user_id': '1', 'date': '2026-12-10',
            'description': 'Pagamento parcela', 'amount_cents': '30000',
            'type': 'expense', 'account_id': '1', 'status': 'pending',
        }]
        repo = AnalyticsRepository(1, _conn(tables))
        forecast = repo.cash_flow_forecast('2026-11-18', days=30)
        self.assertEqual(forecast['total_outflows_cents'], 30000)

    def test_no_double_count_recurrence_and_generated_pending_transaction(self):
        tables = _accounts('1', '0')
        tables['recurring_transactions'] = [{
            'id': '1', 'user_id': '1', 'account_id': '1', 'category_id': '1',
            'description': 'Academia', 'amount_cents': '5000', 'type': 'expense',
            'frequency': 'monthly', 'next_due_date': '2026-11-25',
            'is_active': 'true',
        }]
        tables['transactions'] = [{
            'id': '10', 'user_id': '1', 'date': '2026-11-25',
            'description': 'Academia', 'amount_cents': '5000', 'type': 'expense',
            'account_id': '1', 'status': 'pending', 'recurring_id': '1',
        }]
        repo = AnalyticsRepository(1, _conn(tables))
        forecast = repo.cash_flow_forecast('2026-11-18', days=30)
        self.assertEqual(forecast['total_outflows_cents'], 5000)

    def test_no_double_count_invoice_and_card_purchase_transaction(self):
        tables = _accounts('1', '0')
        tables['invoices'] = [{
            'id': '1', 'user_id': '1', 'account_id': '2',
            'reference_month': '2026-11', 'closing_date': '2026-11-05',
            'due_date': '2026-12-10', 'total_cents': '50000', 'status': 'open',
        }]
        tables['accounts'].append({
            'id': '2', 'user_id': '1', 'name': 'Cartão',
            'type': 'credit_card', 'initial_balance_cents': '0', 'currency': 'BRL',
        })
        tables['transactions'] = [{
            'id': '10', 'user_id': '1', 'date': '2026-12-10',
            'description': 'Compra cartão', 'amount_cents': '50000',
            'type': 'expense', 'account_id': '2', 'status': 'pending',
            'invoice_id': '1',
        }]
        repo = AnalyticsRepository(1, _conn(tables))
        forecast = repo.cash_flow_forecast('2026-11-18', days=30)
        self.assertEqual(forecast['total_outflows_cents'], 50000)


class RecurrenceIntegrationTest(unittest.TestCase):
    """Recorrências expandem por frequência e respeitam exclusão lógica."""

    def test_recurrence_expands_across_horizon(self):
        tables = _accounts('1', '0')
        tables['recurring_transactions'] = [{
            'id': '1', 'user_id': '1', 'account_id': '1', 'category_id': '1',
            'description': 'Internet', 'amount_cents': '5000', 'type': 'expense',
            'frequency': 'monthly', 'next_due_date': '2026-11-20',
            'is_active': 'true',
        }]
        repo = AnalyticsRepository(1, _conn(tables))
        forecast = repo.cash_flow_forecast('2026-11-18', days=90)
        # 2026-11-20, 2026-12-20, 2027-01-20 (2027-02-20 fora de 90 dias).
        self.assertEqual(forecast['total_outflows_cents'], 15000)

    def test_soft_deleted_recurrence_is_excluded(self):
        tables = _accounts('1', '0')
        tables['recurring_transactions'] = [
            {'id': '1', 'user_id': '1', 'account_id': '1', 'category_id': '1',
             'description': 'Excluída', 'amount_cents': '5000', 'type': 'expense',
             'frequency': 'monthly', 'next_due_date': '2026-11-25',
             'is_active': 'true', 'deleted_at': '2026-11-15T00:00:00.000Z'},
            {'id': '2', 'user_id': '1', 'account_id': '1', 'category_id': '1',
             'description': 'Ativa', 'amount_cents': '7000', 'type': 'expense',
             'frequency': 'monthly', 'next_due_date': '2026-11-26',
             'is_active': 'true'},
        ]
        repo = AnalyticsRepository(1, _conn(tables))
        forecast = repo.cash_flow_forecast('2026-11-18', days=30)
        self.assertEqual(forecast['total_outflows_cents'], 7000)


class BacktestIntegrationTest(unittest.TestCase):
    """§6.6 — backtesting da projeção quando há histórico."""

    def test_backtest_compares_projected_vs_realized(self):
        tables = _accounts('1', '100000')
        _loan(tables, due='2026-11-25', amount='30000')
        tables['transactions'] = [{
            'id': '1', 'user_id': '1', 'date': '2026-11-15',
            'description': 'Salário', 'amount_cents': '10000', 'type': 'income',
            'account_id': '1', 'status': 'confirmed',
        }]
        repo = AnalyticsRepository(1, _conn(tables))
        result = repo.backtest_forecast('2026-11-18', days=30)
        # Projeção: 100000 + 10000 - 30000 = 80000.
        # Realizado: 100000 + 10000 = 110000 (parcela não paga não é realizada).
        self.assertEqual(result['projected_ending_balance_cents'], 80000)
        self.assertEqual(result['actual_ending_balance_cents'], 110000)
        self.assertEqual(result['error_cents'], -30000)
        self.assertIn('cutoff_date', result)


class TwoUserContractPhase5Test(unittest.TestCase):
    def test_no_cross_user_leak_in_projection(self):
        tables = _accounts('1', '100000')
        _loan(tables, user='1')
        # Usuário 2 com as mesmas datas e valores, mas isolado.
        tables['accounts'].append({
            'id': '2', 'user_id': '2', 'name': 'Conta U2',
            'type': 'checking', 'initial_balance_cents': '5000', 'currency': 'BRL',
        })
        tables.setdefault('loan_contracts', []).append({
            'id': '2', 'user_id': '2', 'account_id': '2', 'name': 'Empréstimo U2',
            'total_amount_cents': '9000', 'total_installments': '3',
            'start_date': '2026-01-01', 'type': 'personal_loan', 'status': 'active',
        })
        tables.setdefault('loan_installments', []).append({
            'id': '2', 'loan_id': '2', 'installment_number': '1',
            'due_date': '2026-12-10', 'total_amount_cents': '9000',
            'principal_amount_cents': '9000', 'interest_amount_cents': '0',
            'fees_amount_cents': '0', 'status': 'pending',
        })
        repo1 = AnalyticsRepository(1, _conn(tables))
        repo2 = AnalyticsRepository(2, _conn(tables))
        f1 = repo1.cash_flow_forecast('2026-11-18', days=30)
        f2 = repo2.cash_flow_forecast('2026-11-18', days=30)
        self.assertEqual(f1['starting_balance_cents'], 100000)
        self.assertEqual(f1['total_outflows_cents'], 30000)
        self.assertEqual(f2['starting_balance_cents'], 5000)
        self.assertEqual(f2['total_outflows_cents'], 9000)


if __name__ == '__main__':
    unittest.main()
