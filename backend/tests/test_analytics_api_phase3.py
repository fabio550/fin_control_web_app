"""Testes de contrato HTTP da Fase 3: endpoints de dívidas e cartões."""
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
            {'id': '1', 'user_id': '1', 'name': 'Conta Corrente',
             'type': 'checking', 'initial_balance_cents': '0', 'currency': 'BRL'},
            {'id': '2', 'user_id': '1', 'name': 'Cartão',
             'type': 'credit_card', 'initial_balance_cents': '0',
             'currency': 'BRL'},
        ],
        'credit_card_details': [
            {'account_id': '2', 'closing_day': '5', 'due_day': '10'},
        ],
        'loan_contracts': [
            {'id': '1', 'user_id': '1', 'account_id': '1', 'name': 'Empréstimo',
             'total_amount_cents': '100000', 'total_installments': '2',
             'interest_rate': '1.5', 'interest_type': 'monthly',
             'start_date': '2026-01-01', 'type': 'personal_loan',
             'status': 'active', 'tracking_start_date': '2026-01-01'},
        ],
        'loan_installments': [
            {'id': '1', 'loan_id': '1', 'installment_number': '1',
             'due_date': '2026-01-15', 'total_amount_cents': '51500',
             'principal_amount_cents': '50000', 'interest_amount_cents': '1500',
             'fees_amount_cents': '0', 'origem': 'informado', 'status': 'paid',
             'transaction_id': '10'},
            {'id': '2', 'loan_id': '1', 'installment_number': '2',
             'due_date': '2026-02-15', 'total_amount_cents': '48500',
             'principal_amount_cents': '50000', 'interest_amount_cents': '0',
             'fees_amount_cents': '0', 'origem': 'calculado',
             'status': 'pending', 'transaction_id': ''},
        ],
        'transactions': [
            {'id': '10', 'user_id': '1', 'date': '2026-01-20',
             'description': 'Pagamento', 'amount_cents': '51500',
             'type': 'expense', 'account_id': '1', 'status': 'confirmed'},
            {'id': '20', 'user_id': '1', 'date': '2026-02-05',
             'description': 'Salário', 'amount_cents': '100000',
             'type': 'income', 'account_id': '1', 'status': 'confirmed'},
        ],
        'invoices': [
            {'id': '1', 'user_id': '1', 'account_id': '2',
             'reference_month': '2026-11', 'closing_date': '2026-11-05',
             'due_date': '2026-11-10', 'total_cents': '10000',
             'payment_transaction_id': '101', 'status': 'paid'},
        ],
    }


class AnalyticsPhase3EndpointTest(unittest.TestCase):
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

    def test_debt_summary(self):
        response = self.client.get('/analytics/debt-summary', params={
            'reference_date': '2026-02-01'})
        self.assertEqual(response.status_code, 200)
        data = response.json()
        self.assertEqual(data['outstanding_balance_cents'], 48500)
        self.assertEqual(data['principal_balance_cents'], 50000)
        self.assertEqual(data['active_contracts'], 1)

    def test_debt_evolution(self):
        response = self.client.get('/analytics/debt-evolution', params={
            'start': '2026-01-01', 'end': '2026-02-28'})
        self.assertEqual(response.status_code, 200)
        data = response.json()
        self.assertEqual([b['period'] for b in data['series']],
                         ['2026-01', '2026-02'])
        self.assertEqual(data['series'][0]['scheduled_balance_cents'], 48500)

    def test_debt_composition_with_origem(self):
        response = self.client.get('/analytics/debt-composition', params={
            'start': '2026-01-01', 'end': '2026-02-28'})
        self.assertEqual(response.status_code, 200)
        series = {b['period']: b for b in response.json()['series']}
        self.assertEqual(series['2026-01']['interest_cents'], 1500)
        self.assertEqual(series['2026-01']['origem'], 'informado')

    def test_debt_future_schedule(self):
        response = self.client.get('/analytics/debt-future-schedule', params={
            'reference_date': '2026-02-01', 'months': 2})
        self.assertEqual(response.status_code, 200)
        by_month = {b['period']: b['installments_cents']
                    for b in response.json()['series']}
        self.assertEqual(by_month.get('2026-02'), 48500)

    def test_debt_income_commitment(self):
        response = self.client.get('/analytics/debt-income-commitment', params={
            'start': '2026-02-01', 'end': '2026-02-28'})
        self.assertEqual(response.status_code, 200)
        data = response.json()
        self.assertEqual(data['series'][0]['commitment_percent'], 48.5)

    def test_financial_costs(self):
        response = self.client.get('/analytics/financial-costs', params={
            'start': '2026-01-01', 'end': '2026-03-31'})
        self.assertEqual(response.status_code, 200)
        data = response.json()
        self.assertEqual(data['total']['interest_cents'], 1500)

    def test_invoice_composition(self):
        response = self.client.get('/analytics/invoice-composition', params={
            'invoice_id': 1})
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()['total_cents'], 10000)

    def test_loan_contracts_and_installments(self):
        contracts = self.client.get('/analytics/loan-contracts')
        self.assertEqual(contracts.status_code, 200)
        self.assertEqual(len(contracts.json()), 1)
        installments = self.client.get('/analytics/loan-installments', params={
            'loan_id': 1})
        self.assertEqual(installments.status_code, 200)
        self.assertEqual(len(installments.json()), 2)
        self.assertEqual(installments.json()[0]['origem'], 'informado')

    def test_invoice_composition_not_found(self):
        response = self.client.get('/analytics/invoice-composition', params={
            'invoice_id': 999})
        self.assertEqual(response.status_code, 404)


if __name__ == '__main__':
    unittest.main()
