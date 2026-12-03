"""Testes da camada analítica (Fase 0): calendar_dim, classificação canônica,
reconciliação de caixa/competência e contrato de isolamento por usuário."""
import sqlite3
import unittest

from app.analytics import (
    AnalyticsRepository,
    _ensure_infra,
    rebuild_analytics,
)


def _conn(tables):
    conn = sqlite3.connect(':memory:')
    conn.row_factory = sqlite3.Row
    _ensure_infra(conn)
    rebuild_analytics(conn, tables)
    return conn


def _calendar(conn, d):
    return conn.execute(
        'SELECT * FROM calendar_dim WHERE date = ?', (d,)).fetchone()


class CalendarDimTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.conn = _conn({})

    def test_iso_week_across_year_boundary(self):
        # Semana de 30/12/2019 (seg) a 05/01/2020 (dom) é 2020-W01.
        mon = _calendar(self.conn, '2019-12-30')
        self.assertEqual(mon['iso_year'], 2020)
        self.assertEqual(mon['iso_week'], 1)
        self.assertEqual(mon['year_week'], '2020-W01')
        self.assertEqual(mon['week_start'], '2019-12-30')
        sun = _calendar(self.conn, '2019-12-29')
        self.assertEqual(sun['iso_year'], 2019)
        self.assertEqual(sun['iso_week'], 52)
        self.assertEqual(sun['week_start'], '2019-12-23')

    def test_quarter_and_month_end(self):
        self.assertEqual(_calendar(self.conn, '2026-03-31')['is_quarter_end'], 1)
        self.assertEqual(_calendar(self.conn, '2026-03-31')['is_month_end'], 1)
        self.assertEqual(_calendar(self.conn, '2026-03-31')['is_year_end'], 0)
        self.assertEqual(_calendar(self.conn, '2026-06-30')['is_quarter_end'], 1)
        self.assertEqual(_calendar(self.conn, '2026-03-30')['is_quarter_end'], 0)

    def test_leap_year(self):
        self.assertIsNotNone(_calendar(self.conn, '2024-02-29'))
        self.assertEqual(_calendar(self.conn, '2024-02-28')['is_month_end'], 0)
        self.assertEqual(_calendar(self.conn, '2024-02-29')['is_month_end'], 1)
        self.assertEqual(_calendar(self.conn, '2023-02-28')['is_month_end'], 1)


class CanonicalClassificationTest(unittest.TestCase):
    def _accounts(self, user='1'):
        return {
            'accounts': [
                {'id': '1', 'user_id': user, 'name': 'Conta Corrente',
                 'type': 'checking', 'initial_balance_cents': '0',
                 'currency': 'BRL'},
                {'id': '2', 'user_id': user, 'name': 'Cartão',
                 'type': 'credit_card', 'initial_balance_cents': '0',
                 'currency': 'BRL'},
            ],
            'credit_card_details': [
                {'account_id': '2', 'closing_day': '5', 'due_day': '10'},
            ],
        }

    def test_card_purchase_and_full_payment(self):
        tables = self._accounts()
        tables['invoices'] = [{
            'id': '1', 'user_id': '1', 'account_id': '2',
            'reference_month': '2026-11', 'closing_date': '2026-11-05',
            'due_date': '2026-12-10', 'total_cents': '10000',
            'payment_transaction_id': '101', 'status': 'paid',
        }]
        tables['transactions'] = [
            {'id': '10', 'user_id': '1', 'date': '2026-11-20',
             'description': 'Compra cartão', 'amount_cents': '10000',
             'type': 'expense', 'account_id': '2', 'invoice_id': '1',
             'status': 'confirmed'},
            {'id': '101', 'user_id': '1', 'date': '2026-12-10',
             'description': 'Pagamento fatura', 'amount_cents': '10000',
             'type': 'transfer_out', 'account_id': '1',
             'destination_account_id': '2', 'transfer_group_id': 'pg1',
             'status': 'confirmed'},
            {'id': '102', 'user_id': '1', 'date': '2026-12-10',
             'description': 'Pagamento fatura (entrada cartão)',
             'amount_cents': '10000', 'type': 'transfer_in', 'account_id': '2',
             'source_account_id': '1', 'transfer_group_id': 'pg1',
             'status': 'confirmed'},
        ]
        repo = AnalyticsRepository(1, _conn(tables))
        eco = repo.economic_totals('2026-01-01', '2026-12-31')
        cash = repo.cash_totals('2026-01-01', '2026-12-31')
        self.assertEqual(eco['income_cents'], 0)
        self.assertEqual(eco['expense_cents'], 10000)   # compra é despesa
        self.assertEqual(cash['inflow_cents'], 0)
        self.assertEqual(cash['outflow_cents'], 10000)  # pagamento é saída
        self.assertEqual(repo.available_balance_cents(), -10000)

    def test_transfer_paired_net_zero(self):
        tables = {
            'accounts': [
                {'id': '1', 'user_id': '1', 'name': 'Conta A',
                 'type': 'checking', 'initial_balance_cents': '0',
                 'currency': 'BRL'},
                {'id': '2', 'user_id': '1', 'name': 'Conta B',
                 'type': 'checking', 'initial_balance_cents': '0',
                 'currency': 'BRL'},
            ],
        }
        tables['transactions'] = [
            {'id': '11', 'user_id': '1', 'date': '2026-11-01',
             'amount_cents': '5000', 'type': 'transfer_out', 'account_id': '1',
             'destination_account_id': '2', 'transfer_group_id': 't1',
             'status': 'confirmed'},
            {'id': '12', 'user_id': '1', 'date': '2026-11-01',
             'amount_cents': '5000', 'type': 'transfer_in', 'account_id': '2',
             'source_account_id': '1', 'transfer_group_id': 't1',
             'status': 'confirmed'},
            {'id': '13', 'user_id': '1', 'date': '2026-11-05',
             'amount_cents': '3000', 'type': 'transfer_out', 'account_id': '1',
             'destination_account_id': '2', 'transfer_group_id': 't2',
             'status': 'confirmed'},
            {'id': '14', 'user_id': '1', 'date': '2026-11-07',
             'amount_cents': '3000', 'type': 'transfer_in', 'account_id': '2',
             'source_account_id': '1', 'transfer_group_id': 't2',
             'status': 'confirmed'},
        ]
        repo = AnalyticsRepository(1, _conn(tables))
        eco = repo.economic_totals('2026-01-01', '2026-12-31')
        self.assertEqual(eco['income_cents'], 0)
        self.assertEqual(eco['expense_cents'], 0)
        self.assertEqual(repo.available_balance_cents(), 0)


class QualityTest(unittest.TestCase):
    def test_minimum_rules(self):
        tables = {
            'accounts': [
                {'id': '1', 'user_id': '1', 'name': 'Conta', 'type': 'checking',
                 'initial_balance_cents': '0', 'currency': 'BRL'},
                {'id': '2', 'user_id': '1', 'name': 'Cartão',
                 'type': 'credit_card', 'initial_balance_cents': '0',
                 'currency': 'BRL'},
            ],
            'transactions': [
                {'id': '10', 'user_id': '1', 'date': '2026-11-01',
                 'amount_cents': '1000', 'type': 'expense', 'account_id': '1',
                 'category_id': '', 'status': 'confirmed'},          # sem categoria
                {'id': '11', 'user_id': '1', 'date': '2026-11-02',
                 'amount_cents': '2000', 'type': 'expense', 'account_id': '2',
                 'status': 'confirmed'},                              # fatura ausente
                {'id': '12', 'user_id': '1', 'date': '2026-11-03',
                 'amount_cents': '3000', 'type': 'transfer_out', 'account_id': '1',
                 'transfer_group_id': 'solo', 'status': 'confirmed'}, # par incompleto
                {'id': '13', 'user_id': '1', 'date': '2026-11-04',
                 'amount_cents': '4000', 'type': 'loan_disbursement',
                 'account_id': '1', 'status': 'confirmed'},           # tipo não suportado
            ],
        }
        repo = AnalyticsRepository(1, _conn(tables))
        types = {o['type'] for o in repo.quality_occurrences()}
        self.assertIn('sem_categoria', types)
        self.assertIn('fatura_sem_vinculo', types)
        self.assertIn('transferencia_incompleta', types)
        self.assertIn('tipo_nao_suportado', types)
        self.assertIn('data_inicio_inferida', types)


class TwoUserContractTest(unittest.TestCase):
    def test_no_cross_user_leak(self):
        tables = {
            'accounts': [
                {'id': '1', 'user_id': '1', 'name': 'A', 'type': 'checking',
                 'initial_balance_cents': '0', 'currency': 'BRL'},
                {'id': '2', 'user_id': '2', 'name': 'B', 'type': 'checking',
                 'initial_balance_cents': '0', 'currency': 'BRL'},
            ],
            'categories': [
                {'id': '1', 'user_id': '1', 'name': 'Salário', 'type': 'income'},
                {'id': '2', 'user_id': '2', 'name': 'Salário', 'type': 'income'},
            ],
            'transactions': [
                {'id': '10', 'user_id': '1', 'date': '2026-11-01',
                 'amount_cents': '10000', 'type': 'income', 'account_id': '1',
                 'category_id': '1', 'status': 'confirmed'},
                {'id': '11', 'user_id': '2', 'date': '2026-11-01',
                 'amount_cents': '50000', 'type': 'income', 'account_id': '2',
                 'category_id': '2', 'status': 'confirmed'},
            ],
        }
        conn = _conn(tables)
        repo1 = AnalyticsRepository(1, conn)
        repo2 = AnalyticsRepository(2, conn)
        self.assertEqual(repo1.economic_totals('2026-01-01', '2026-12-31')['income_cents'], 10000)
        self.assertEqual(repo2.economic_totals('2026-01-01', '2026-12-31')['income_cents'], 50000)
        self.assertEqual(repo1.available_balance_cents(), 10000)
        self.assertEqual(repo2.available_balance_cents(), 50000)


if __name__ == '__main__':
    unittest.main()
