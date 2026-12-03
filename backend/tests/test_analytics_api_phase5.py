"""Testes de contrato HTTP da Fase 5 — projeções de caixa e cenários (§6.6)."""
import os
import sqlite3
import tempfile
import unittest
from datetime import date

from fastapi.testclient import TestClient

from app.analytics import AnalyticsRepository, _ensure_infra, rebuild_analytics
from app.analytics_api import get_repository
from app.main import app

TODAY = date(2026, 11, 18)


def make_client(tables):
    fd, path = tempfile.mkstemp(suffix='.sqlite3')
    os.close(fd)
    conn = sqlite3.connect(path)
    conn.row_factory = sqlite3.Row
    _ensure_infra(conn)
    rebuild_analytics(conn, tables, today=TODAY)
    conn.close()

    def repo_factory():
        conn = sqlite3.connect(path)
        conn.row_factory = sqlite3.Row
        return AnalyticsRepository(1, conn)

    app.dependency_overrides[get_repository] = repo_factory
    return TestClient(app), path


def _tables():
    return {
        'accounts': [
            {'id': '1', 'user_id': '1', 'name': 'Conta Corrente',
             'type': 'checking', 'initial_balance_cents': '100000',
             'currency': 'BRL'},
        ],
        'transactions': [
            {'id': '1', 'user_id': '1', 'date': '2026-11-05',
             'description': 'Salário', 'amount_cents': '80000', 'type': 'income',
             'account_id': '1', 'status': 'confirmed'},
        ],
        'loan_contracts': [
            {'id': '1', 'user_id': '1', 'account_id': '1', 'name': 'Empréstimo',
             'total_amount_cents': '50000', 'total_installments': '1',
             'start_date': '2026-01-01', 'type': 'personal_loan',
             'status': 'active'},
        ],
        'loan_installments': [
            {'id': '1', 'loan_id': '1', 'installment_number': '1',
             'due_date': '2026-12-05', 'total_amount_cents': '50000',
             'principal_amount_cents': '50000', 'interest_amount_cents': '0',
             'fees_amount_cents': '0', 'status': 'pending'},
        ],
    }


class AnalyticsPhase5EndpointTest(unittest.TestCase):
    def setUp(self):
        self.client, self.path = make_client(_tables())

    def tearDown(self):
        self.client.close()
        app.dependency_overrides.clear()
        for suffix in ('', '-wal', '-shm'):
            try:
                os.remove(self.path + suffix)
            except OSError:
                pass

    def test_cash_flow_forecast_contract_with_scenario_and_history(self):
        response = self.client.get('/analytics/cash-flow-forecast', params={
            'reference_date': '2026-11-18', 'days': 30})
        self.assertEqual(response.status_code, 200)
        data = response.json()
        self.assertTrue(data['estimated'])
        self.assertEqual(data['cutoff_date'], '2026-11-18')
        self.assertEqual(data['scenario']['name'], 'base')
        self.assertIn('premises', data['scenario'])
        self.assertIn('historical_series', data)
        self.assertEqual(len(data['series']), 30)

    def test_cash_flow_forecast_scenario_variable_income(self):
        response = self.client.get('/analytics/cash-flow-forecast', params={
            'reference_date': '2026-11-18', 'days': 60,
            'scenario': 'otimista', 'variable_income_cents': 10000,
            'volatility_percent': 20})
        self.assertEqual(response.status_code, 200)
        data = response.json()
        self.assertEqual(data['scenario']['name'], 'otimista')
        premises = data['scenario']['premises']
        self.assertEqual(premises['variable_income_monthly_cents'], 10000)
        self.assertEqual(premises['volatility_percent'], 20)
        self.assertEqual(premises['variable_income_cents_effective'], 12000)

    def test_cash_flow_backtest_endpoint(self):
        response = self.client.get('/analytics/cash-flow-backtest', params={
            'cutoff_date': '2026-11-18', 'days': 30})
        self.assertEqual(response.status_code, 200)
        data = response.json()
        self.assertIn('projected_ending_balance_cents', data)
        self.assertIn('actual_ending_balance_cents', data)
        self.assertIn('error_cents', data)


if __name__ == '__main__':
    unittest.main()
