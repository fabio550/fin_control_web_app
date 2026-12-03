"""Testes de contrato HTTP da Fase 2: granularidade, comparação, saldo por
conta, filter-options e validação de aplicabilidade (§4.4)."""
import os
import sqlite3
import tempfile
import unittest

from fastapi.testclient import TestClient

from app.analytics import AnalyticsRepository, _ensure_infra, rebuild_analytics
from app.analytics_api import get_repository
from app.main import app


def make_client(tables):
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
            {'id': '2', 'user_id': '1', 'name': 'Carteira', 'type': 'cash',
             'initial_balance_cents': '0',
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
            {'id': '3', 'user_id': '1', 'date': '2026-10-05',
             'amount_cents': '30000', 'type': 'income', 'account_id': '1',
             'status': 'confirmed'},
        ],
    }


class AnalyticsPhase2EndpointTest(unittest.TestCase):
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

    def test_flow_series_with_granularity_and_comparison(self):
        response = self.client.get('/analytics/flow-series', params={
            'start': '2026-11-01', 'end': '2026-12-31',
            'granularity': 'quarter', 'comparison': 'previous_period'})
        self.assertEqual(response.status_code, 200)
        data = response.json()
        self.assertEqual(data['granularity'], 'quarter')
        self.assertEqual(data['series'][0]['period'], '2026-Q4')
        self.assertEqual(data['comparison']['state'], 'ok')

    def test_balance_series_per_account(self):
        response = self.client.get('/analytics/balance-series', params={
            'start': '2026-11-01', 'end': '2026-11-30'})
        self.assertEqual(response.status_code, 200)
        data = response.json()
        self.assertEqual(len(data['accounts']), 2)
        self.assertEqual(data['series'][0]['balance_cents'], 190000)

    def test_filter_options(self):
        response = self.client.get('/analytics/filter-options')
        self.assertEqual(response.status_code, 200)
        data = response.json()
        self.assertEqual(len(data['accounts']), 2)
        self.assertEqual(data['transaction_types'], ['expense', 'income'])

    def test_flows_with_filters_and_comparison(self):
        response = self.client.get('/analytics/flows', params={
            'start': '2026-11-01', 'end': '2026-11-30',
            'account_ids': '1', 'comparison': 'previous_year'})
        self.assertEqual(response.status_code, 200)
        data = response.json()
        self.assertEqual(data['income_cents'], 100000)
        self.assertEqual(data['comparison']['state'], 'indisponivel')

    def test_transactions_with_origin_info(self):
        response = self.client.get('/analytics/transactions', params={
            'start': '2026-11-01', 'end': '2026-11-30', 'types': 'expense'})
        self.assertEqual(response.status_code, 200)
        rows = response.json()
        self.assertEqual(len(rows), 1)
        self.assertIn('counterparty_name', rows[0])
        self.assertIn('source_origin', rows[0])

    def test_balance_series_rejects_incompatible_filters(self):
        response = self.client.get('/analytics/balance-series', params={
            'start': '2026-11-01', 'end': '2026-11-30', 'category_ids': '1'})
        self.assertEqual(response.status_code, 422)

    def test_invalid_granularity_rejected(self):
        response = self.client.get('/analytics/flow-series', params={
            'start': '2026-11-01', 'end': '2026-11-30',
            'granularity': 'fortnight'})
        self.assertEqual(response.status_code, 422)

    def test_invalid_comparison_rejected(self):
        response = self.client.get('/analytics/flow-series', params={
            'start': '2026-11-01', 'end': '2026-11-30',
            'comparison': 'last_week'})
        self.assertEqual(response.status_code, 422)


if __name__ == '__main__':
    unittest.main()
