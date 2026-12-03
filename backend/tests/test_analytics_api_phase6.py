"""Testes de contrato HTTP da Fase 6 — Patrimônio e reserva de emergência."""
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
             'type': 'checking', 'initial_balance_cents': '50000',
             'currency': 'BRL', 'is_emergency_reserve': 'true'},
        ],
        'asset_valuation': [
            {'id': '1', 'user_id': '1', 'name': 'HB20 2022',
             'asset_type': 'vehicle', 'reference_date': '2026-01-01',
             'value_cents': '20000', 'source': 'fipe'},
        ],
        'loan_contracts': [
            {'id': '1', 'user_id': '1', 'account_id': '1', 'name': 'Empréstimo',
             'total_amount_cents': '10000', 'total_installments': '1',
             'start_date': '2026-01-01', 'type': 'personal_loan',
             'status': 'active'},
        ],
        'loan_installments': [
            {'id': '1', 'loan_id': '1', 'installment_number': '1',
             'due_date': '2026-02-01', 'total_amount_cents': '10000',
             'principal_amount_cents': '10000', 'interest_amount_cents': '0',
             'fees_amount_cents': '0', 'status': 'pending'},
        ],
    }


class AnalyticsPhase6EndpointTest(unittest.TestCase):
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

    def test_net_worth_summary_endpoint(self):
        response = self.client.get('/analytics/net-worth-summary', params={
            'reference_date': '2026-01-31'})
        self.assertEqual(response.status_code, 200)
        data = response.json()
        self.assertEqual(data['total_assets_cents'], 70000)
        self.assertEqual(data['total_liabilities_cents'], 10000)
        self.assertEqual(data['net_worth_cents'], 60000)
        self.assertEqual(data['liabilities_to_assets_percent'], 14.29)

    def test_net_worth_evolution_endpoint(self):
        response = self.client.get('/analytics/net-worth-evolution', params={
            'start': '2026-01-01', 'end': '2026-02-28'})
        self.assertEqual(response.status_code, 200)
        data = response.json()
        self.assertEqual(data['granularity'], 'month')
        self.assertEqual(len(data['series']), 2)
        self.assertEqual(data['series'][0]['net_worth_cents'], 60000)

    def test_asset_and_liability_composition_endpoints(self):
        assets = self.client.get('/analytics/asset-composition', params={
            'reference_date': '2026-01-31'})
        self.assertEqual(assets.status_code, 200)
        self.assertEqual(
            {c['class']: c['value_cents'] for c in assets.json()},
            {'cash_and_accounts': 50000, 'vehicles': 20000})
        liabilities = self.client.get('/analytics/liability-composition', params={
            'reference_date': '2026-01-31'})
        self.assertEqual(liabilities.status_code, 200)
        self.assertEqual(
            {c['class']: c['value_cents'] for c in liabilities.json()},
            {'loans': 10000})

    def test_emergency_reserve_endpoint_with_horizon(self):
        response = self.client.get('/analytics/emergency-reserve', params={
            'reference_date': '2026-11-18', 'horizon_months': 12})
        self.assertEqual(response.status_code, 200)
        data = response.json()
        self.assertEqual(data['horizon_months'], 12)
        self.assertEqual(data['designated_reserve_cents'], 50000)
        self.assertEqual(data['reserve_source'], 'designada')
        self.assertIn('references', data)

    def test_net_worth_evolution_rejects_invalid_range(self):
        response = self.client.get('/analytics/net-worth-evolution', params={
            'start': '2026-12-01', 'end': '2026-01-01'})
        self.assertEqual(response.status_code, 422)


if __name__ == '__main__':
    unittest.main()
