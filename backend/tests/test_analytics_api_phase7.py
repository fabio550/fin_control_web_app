"""Testes de contrato HTTP da Fase 7 — Outliers e exportações PDF/XLSX."""
import io
import os
import sqlite3
import tempfile
import unittest
import zipfile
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
             'type': 'checking', 'initial_balance_cents': '0',
             'currency': 'BRL'},
        ],
        'categories': [
            {'id': '1', 'user_id': '1', 'name': 'Moradia', 'type': 'expense'},
        ],
        'transactions': [
            {'id': str(i), 'user_id': '1', 'date': f'2026-01-{i:02d}',
             'description': 'Aluguel', 'amount_cents': '100',
             'type': 'expense', 'account_id': '1', 'category_id': '1',
             'status': 'confirmed'}
            for i in range(1, 6)
        ] + [
            {'id': '6', 'user_id': '1', 'date': '2026-01-20',
             'description': 'Reforma pontual', 'amount_cents': '100000',
             'type': 'expense', 'account_id': '1', 'category_id': '1',
             'status': 'confirmed'},
        ],
    }


class AnalyticsPhase7EndpointTest(unittest.TestCase):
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

    def test_outliers_endpoint(self):
        response = self.client.get('/analytics/outliers', params={
            'start': '2026-01-01', 'end': '2026-01-31'})
        self.assertEqual(response.status_code, 200)
        data = response.json()
        self.assertEqual(data['method'], 'modified_zscore_mad')
        self.assertEqual(data['min_sample_size'], 6)
        self.assertEqual([i['id'] for i in data['items']], [6])

    def test_outliers_rejects_invalid_range(self):
        response = self.client.get('/analytics/outliers', params={
            'start': '2026-12-01', 'end': '2026-01-01'})
        self.assertEqual(response.status_code, 422)

    def test_xlsx_export(self):
        response = self.client.get('/analytics/export/transactions.xlsx', params={
            'start': '2026-01-01', 'end': '2026-01-31'})
        self.assertEqual(response.status_code, 200)
        self.assertIn(
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            response.headers['content-type'])
        self.assertTrue(response.content.startswith(b'PK'))
        with zipfile.ZipFile(io.BytesIO(response.content)) as zf:
            self.assertIn('xl/worksheets/sheet1.xml', zf.namelist())
            sheet = zf.read('xl/worksheets/sheet1.xml').decode('utf-8')
            self.assertIn('Reforma pontual', sheet)

    def test_pdf_export(self):
        response = self.client.get('/analytics/export/transactions.pdf', params={
            'start': '2026-01-01', 'end': '2026-01-31'})
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.headers['content-type'], 'application/pdf')
        self.assertTrue(response.content.startswith(b'%PDF-'))


class ExportTwoUserContractTest(unittest.TestCase):
    def test_no_cross_user_leak_in_exports(self):
        tables = {
            'accounts': [
                {'id': '1', 'user_id': '1', 'name': 'Conta A', 'type': 'checking',
                 'initial_balance_cents': '0', 'currency': 'BRL'},
                {'id': '2', 'user_id': '2', 'name': 'Conta B', 'type': 'checking',
                 'initial_balance_cents': '0', 'currency': 'BRL'},
            ],
            'categories': [],
            'transactions': [
                {'id': '1', 'user_id': '1', 'date': '2026-01-05',
                 'description': 'Gasto do usuário UM', 'amount_cents': '100',
                 'type': 'expense', 'account_id': '1', 'status': 'confirmed'},
                {'id': '2', 'user_id': '2', 'date': '2026-01-05',
                 'description': 'Gasto do usuário DOIS', 'amount_cents': '200',
                 'type': 'expense', 'account_id': '2', 'status': 'confirmed'},
            ],
        }
        conn = sqlite3.connect(':memory:')
        conn.row_factory = sqlite3.Row
        _ensure_infra(conn)
        rebuild_analytics(conn, tables, today=TODAY)
        repo1 = AnalyticsRepository(1, conn)
        repo2 = AnalyticsRepository(2, conn)

        xlsx1 = repo1.export_transactions_xlsx('2026-01-01', '2026-01-31')
        xlsx2 = repo2.export_transactions_xlsx('2026-01-01', '2026-01-31')

        def sheet_text(content):
            with zipfile.ZipFile(io.BytesIO(content)) as zf:
                return zf.read('xl/worksheets/sheet1.xml').decode('utf-8')

        s1 = sheet_text(xlsx1)
        s2 = sheet_text(xlsx2)
        self.assertIn('Gasto do usuário UM', s1)
        self.assertNotIn('Gasto do usuário DOIS', s1)
        self.assertIn('Gasto do usuário DOIS', s2)
        self.assertNotIn('Gasto do usuário UM', s2)


if __name__ == '__main__':
    unittest.main()
