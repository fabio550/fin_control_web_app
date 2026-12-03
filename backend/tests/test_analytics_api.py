"""Testes de contrato HTTP dos endpoints /analytics/* (Fase 1)."""
import os
import sqlite3
import tempfile
import unittest

from fastapi.testclient import TestClient

from app.analytics import AnalyticsRepository, _ensure_infra, rebuild_analytics
from app.analytics_api import get_repository
from app.main import app


def make_client(tables):
    # Banco em arquivo temporário: cada request abre a própria conexão (como
    # em produção), evitando o uso cruzado de conexão SQLite entre threads.
    fd, path = tempfile.mkstemp(suffix='.sqlite3')
    os.close(fd)
    conn = sqlite3.connect(path)
    conn.row_factory = sqlite3.Row
    _ensure_infra(conn)
    rebuild_analytics(conn, tables)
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
            {'id': '1', 'user_id': '1', 'name': 'CC', 'type': 'checking',
             'initial_balance_cents': '100000',
             'tracking_start_date': '2026-01-01'},
        ],
        'categories': [
            {'id': '1', 'user_id': '1', 'name': 'Alimentação',
             'type': 'expense'},
        ],
        'transactions': [
            {'id': '1', 'user_id': '1', 'date': '2026-11-01',
             'amount_cents': '100000', 'type': 'income', 'account_id': '1',
             'category_id': '1', 'status': 'confirmed'},
            {'id': '2', 'user_id': '1', 'date': '2026-11-02',
             'amount_cents': '40000', 'type': 'expense', 'account_id': '1',
             'category_id': '1', 'status': 'confirmed'},
        ],
    }


class AnalyticsEndpointTest(unittest.TestCase):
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

    def test_balance_endpoint(self):
        response = self.client.get('/analytics/balance')
        self.assertEqual(response.status_code, 200)
        data = response.json()
        self.assertEqual(data['balance_cents'], 160000)
        self.assertEqual(data['account_count'], 1)
        self.assertEqual(data['coverage']['state'], 'com_dados')

    def test_flows_endpoint_competencia(self):
        response = self.client.get(
            '/analytics/flows', params={
                'regime': 'competencia',
                'start': '2026-11-01', 'end': '2026-11-30'})
        self.assertEqual(response.status_code, 200)
        data = response.json()
        self.assertEqual(data['income_cents'], 100000)
        self.assertEqual(data['expense_cents'], 40000)
        self.assertEqual(data['result_cents'], 60000)
        self.assertEqual(data['rate']['percent'], 60.0)

    def test_flows_endpoint_defaults_regime(self):
        response = self.client.get(
            '/analytics/flows',
            params={'start': '2026-11-01', 'end': '2026-11-30'})
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()['regime'], 'competencia')

    def test_flow_evolution_endpoint(self):
        response = self.client.get(
            '/analytics/flow-evolution',
            params={'start': '2026-11-01', 'end': '2026-11-30'})
        self.assertEqual(response.status_code, 200)
        buckets = response.json()
        self.assertEqual(len(buckets), 1)
        self.assertEqual(buckets[0]['period'], '2026-11')
        self.assertEqual(buckets[0]['result_cents'], 60000)

    def test_balance_evolution_endpoint(self):
        response = self.client.get(
            '/analytics/balance-evolution',
            params={'start': '2026-11-01', 'end': '2026-11-30'})
        self.assertEqual(response.status_code, 200)
        buckets = response.json()
        self.assertEqual(buckets[0]['balance_cents'], 160000)

    def test_expense_by_category_endpoint(self):
        response = self.client.get(
            '/analytics/expense-by-category',
            params={'start': '2026-11-01', 'end': '2026-11-30'})
        self.assertEqual(response.status_code, 200)
        rows = response.json()
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0]['category_name'], 'Alimentação')
        self.assertEqual(rows[0]['total_cents'], 40000)

    def test_transactions_endpoint(self):
        response = self.client.get(
            '/analytics/transactions',
            params={'start': '2026-11-01', 'end': '2026-11-30',
                    'type': 'expense'})
        self.assertEqual(response.status_code, 200)
        rows = response.json()
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0]['type'], 'expense')
        self.assertEqual(rows[0]['category_name'], 'Alimentação')

    def test_quality_summary_endpoint(self):
        response = self.client.get('/analytics/quality-summary')
        self.assertEqual(response.status_code, 200)
        self.assertIn('material', response.json())

    def test_invalid_regime_rejected(self):
        response = self.client.get(
            '/analytics/flows', params={
                'regime': 'invalido',
                'start': '2026-11-01', 'end': '2026-11-30'})
        self.assertEqual(response.status_code, 422)

    def test_invalid_date_rejected(self):
        response = self.client.get(
            '/analytics/flows',
            params={'start': 'não-data', 'end': '2026-11-30'})
        self.assertEqual(response.status_code, 422)

    def test_inverted_range_rejected(self):
        response = self.client.get(
            '/analytics/flows',
            params={'start': '2026-12-01', 'end': '2026-11-01'})
        self.assertEqual(response.status_code, 422)


if __name__ == '__main__':
    unittest.main()
