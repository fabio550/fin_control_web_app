"""Testes de contrato HTTP da Fase 4: despesas, receitas por origem, projeção,
alertas, qualidade ampliada e exportação CSV."""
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
        'categories': [
            {'id': '1', 'user_id': '1', 'name': 'Mercado', 'type': 'expense'},
            {'id': '2', 'user_id': '1', 'name': 'Salário', 'type': 'income'},
        ],
        'transactions': [
            {'id': '1', 'user_id': '1', 'date': '2026-11-05',
             'description': 'Mercado', 'amount_cents': '6000', 'type': 'expense',
             'account_id': '1', 'category_id': '1', 'status': 'confirmed'},
            {'id': '2', 'user_id': '1', 'date': '2026-11-05',
             'description': 'Salário', 'amount_cents': '80000', 'type': 'income',
             'account_id': '1', 'category_id': '2', 'status': 'confirmed'},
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


class AnalyticsPhase4EndpointTest(unittest.TestCase):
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

    def test_expense_composition(self):
        response = self.client.get('/analytics/expense-composition', params={
            'start': '2026-11-01', 'end': '2026-11-30'})
        self.assertEqual(response.status_code, 200)
        data = response.json()
        self.assertEqual(data['series'][0]['total_cents'], 6000)
        self.assertEqual(data['categories'][0]['category_name'], 'Mercado')

    def test_income_composition(self):
        response = self.client.get('/analytics/income-composition', params={
            'start': '2026-11-01', 'end': '2026-11-30'})
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()['series'][0]['total_cents'], 80000)

    def test_expense_by_nature(self):
        response = self.client.get('/analytics/expense-by-nature', params={
            'start': '2026-11-01', 'end': '2026-11-30'})
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()['series'][0]['variable_cents'], 6000)

    def test_expense_by_counterparty(self):
        response = self.client.get('/analytics/expense-by-counterparty', params={
            'start': '2026-11-01', 'end': '2026-11-30'})
        self.assertEqual(response.status_code, 200)

    def test_budget_vs_actual_empty(self):
        response = self.client.get('/analytics/budget-vs-actual', params={
            'start': '2026-11-01', 'end': '2026-11-30'})
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json(), [])

    def test_upcoming_due(self):
        response = self.client.get('/analytics/upcoming-due', params={
            'reference_date': '2026-11-18', 'days': 30})
        self.assertEqual(response.status_code, 200)
        kinds = {row['type'] for row in response.json()}
        self.assertIn('parcela_emprestimo', kinds)

    def test_cash_flow_forecast_contract(self):
        response = self.client.get('/analytics/cash-flow-forecast', params={
            'reference_date': '2026-11-18', 'days': 30})
        self.assertEqual(response.status_code, 200)
        data = response.json()
        self.assertTrue(data['estimated'])
        self.assertIn('minimum_balance_cents', data)
        self.assertEqual(len(data['series']), 30)

    def test_alerts_and_rules(self):
        rules = self.client.get('/analytics/alert-rules')
        self.assertEqual(rules.status_code, 200)
        self.assertGreaterEqual(len(rules.json()), 5)
        alerts = self.client.get('/analytics/alerts')
        self.assertEqual(alerts.status_code, 200)
        types = {a['rule_type'] for a in alerts.json()}
        # Saldo 100000 − 50000 (parcela) − 6000 + 80000 = 124000 → não negativo;
        # mas a parcela vence em 05/12 (futuro), sem "prestacao_vencida".
        self.assertNotIn('saldo_projetado_negativo', types)

    def test_quality_occurrences(self):
        response = self.client.get('/analytics/quality-occurrences')
        self.assertEqual(response.status_code, 200)
        self.assertIsInstance(response.json(), list)

    def test_export_csv(self):
        response = self.client.get('/analytics/export/transactions.csv', params={
            'start': '2026-11-01', 'end': '2026-11-30'})
        self.assertEqual(response.status_code, 200)
        self.assertTrue(response.headers['content-type'].startswith('text/csv'))
        text = response.text
        self.assertIn('user_id', text)
        self.assertIn('Mercado', text)

    def test_invalid_range_rejected(self):
        response = self.client.get('/analytics/expense-composition', params={
            'start': '2026-12-01', 'end': '2026-11-01'})
        self.assertEqual(response.status_code, 422)


if __name__ == '__main__':
    unittest.main()
