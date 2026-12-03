"""Testes da Fase 7 — Outliers estatísticos (§19.1) e exportações (§20).

Cobrem: amostra mínima por categoria, detecção robusta (z-score modificado com
MAD), despesas de recorrência anual conhecida (IPVA/IPTU/seguro) com e sem
equivalente no ano anterior, override manual (prevalece, sem alterar totais) e
o contrato de isolamento com dois usuários (§18.6).
"""
import sqlite3
import unittest
from datetime import date

from app.analytics import (
    AnalyticsRepository,
    _ensure_infra,
    rebuild_analytics,
)

TODAY = date(2026, 11, 18)


def _conn(tables):
    conn = sqlite3.connect(':memory:')
    conn.row_factory = sqlite3.Row
    _ensure_infra(conn)
    rebuild_analytics(conn, tables, today=TODAY)
    return conn


def _accounts(users=('1',)):
    return {'accounts': [
        {'id': str(i + 1), 'user_id': user, 'name': f'Conta {user}',
         'type': 'checking', 'initial_balance_cents': '0', 'currency': 'BRL'}
        for i, user in enumerate(users)
    ]}


def _categories():
    return {'categories': [
        {'id': '1', 'user_id': '1', 'name': 'Moradia', 'type': 'expense'},
        {'id': '2', 'user_id': '1', 'name': 'Impostos e taxas',
         'type': 'expense'},
        {'id': '3', 'user_id': '1', 'name': 'Alimentação', 'type': 'expense'},
    ]}


def _tx(tx_id, user, date_, amount, category_id, description,
        override=None, account_id='1'):
    row = {
        'id': str(tx_id), 'user_id': user, 'date': date_,
        'description': description, 'amount_cents': str(amount),
        'type': 'expense', 'account_id': account_id, 'category_id': category_id,
        'status': 'confirmed',
    }
    if override is not None:
        row['is_atypical_override'] = override
    return row


class OutliersMinSampleTest(unittest.TestCase):
    def test_no_detection_below_min_sample(self):
        tables = {**_accounts(), **_categories()}
        # 5 observações na categoria (abaixo do mínimo de 6), com um pico.
        tables['transactions'] = [
            _tx(i, '1', f'2026-01-{i:02d}', 100, '3', 'Mercado')
            for i in range(1, 5)
        ] + [_tx(5, '1', '2026-01-20', 100000, '3', 'Mercado (spike)')]
        repo = AnalyticsRepository(1, _conn(tables))
        out = repo.outliers('2026-01-01', '2026-01-31')
        self.assertEqual(out['min_sample_size'], 6)
        self.assertEqual(out['items'], [])

    def test_detects_spike_at_min_sample(self):
        tables = {**_accounts(), **_categories()}
        tables['transactions'] = [
            _tx(i, '1', f'2026-01-{i:02d}', 100, '3', 'Mercado')
            for i in range(1, 6)
        ] + [_tx(6, '1', '2026-01-20', 100000, '3', 'Mercado (spike)')]
        repo = AnalyticsRepository(1, _conn(tables))
        out = repo.outliers('2026-01-01', '2026-01-31')
        self.assertEqual([i['id'] for i in out['items']], [6])
        self.assertEqual(out['items'][0]['source'], 'automatico')


class OutliersDetectionTest(unittest.TestCase):
    def test_detects_high_outlier_with_nonzero_mad(self):
        tables = {**_accounts(), **_categories()}
        tables['transactions'] = [
            _tx(1, '1', '2026-01-01', 100, '1', 'Aluguel'),
            _tx(2, '1', '2026-01-02', 110, '1', 'Aluguel'),
            _tx(3, '1', '2026-01-03', 120, '1', 'Aluguel'),
            _tx(4, '1', '2026-01-04', 130, '1', 'Aluguel'),
            _tx(5, '1', '2026-01-05', 140, '1', 'Aluguel'),
            _tx(6, '1', '2026-01-06', 50000, '1', 'Reforma pontual'),
        ]
        repo = AnalyticsRepository(1, _conn(tables))
        out = repo.outliers('2026-01-01', '2026-01-31')
        self.assertEqual([i['id'] for i in out['items']], [6])
        item = out['items'][0]
        self.assertTrue(item['is_atypical_automatic'])
        self.assertIsNone(item['is_atypical_override'])
        self.assertGreater(item['modified_z_score'], 3.5)

    def test_non_outliers_not_flagged(self):
        tables = {**_accounts(), **_categories()}
        tables['transactions'] = [
            _tx(i, '1', f'2026-01-{i:02d}', 100 + i, '1', 'Aluguel')
            for i in range(1, 7)
        ]
        repo = AnalyticsRepository(1, _conn(tables))
        out = repo.outliers('2026-01-01', '2026-01-31')
        self.assertEqual(out['items'], [])


class OutliersAnnualRecurrenceTest(unittest.TestCase):
    def _fixture(self, include_previous_year=True):
        tables = {**_accounts(), **_categories()}
        transactions = [
            _tx(i, '1', f'2026-02-{i:02d}', 5000, '2', 'Taxa mensal')
            for i in range(1, 7)
        ]
        transactions.append(_tx(
            10, '1', '2026-01-15', 150000, '2', 'IPVA 2026'))
        if include_previous_year:
            transactions.append(_tx(
                11, '1', '2025-01-15', 150000, '2', 'IPVA 2025'))
        tables['transactions'] = transactions
        return tables

    def test_annual_recurrence_with_previous_year_not_flagged(self):
        repo = AnalyticsRepository(1, _conn(self._fixture(True)))
        out = repo.outliers('2026-01-01', '2026-12-31')
        self.assertEqual(out['items'], [])

    def test_annual_recurrence_without_previous_year_is_flagged(self):
        repo = AnalyticsRepository(1, _conn(self._fixture(False)))
        out = repo.outliers('2026-01-01', '2026-12-31')
        self.assertEqual([i['id'] for i in out['items']], [10])
        self.assertTrue(out['items'][0]['annual_recurrence'])
        self.assertFalse(out['items'][0]['previous_year_equivalent'])


class OutliersOverrideTest(unittest.TestCase):
    def test_override_force_atypical(self):
        tables = {**_accounts(), **_categories()}
        tables['transactions'] = [
            _tx(i, '1', f'2026-01-{i:02d}', 5000, '1', 'Aluguel',
                override='true' if i == 3 else None)
            for i in range(1, 7)
        ]
        repo = AnalyticsRepository(1, _conn(tables))
        out = repo.outliers('2026-01-01', '2026-01-31')
        self.assertEqual([i['id'] for i in out['items']], [3])
        item = out['items'][0]
        self.assertEqual(item['source'], 'override')
        self.assertFalse(item['is_atypical_automatic'])
        self.assertTrue(item['is_atypical'])

    def test_override_force_not_atypical_suppresses_automatic(self):
        tables = {**_accounts(), **_categories()}
        tables['transactions'] = [
            _tx(i, '1', f'2026-01-{i:02d}', 100, '1', 'Aluguel')
            for i in range(1, 6)
        ] + [_tx(6, '1', '2026-01-20', 100000, '1', 'Reforma',
                 override='false')]
        repo = AnalyticsRepository(1, _conn(tables))
        out = repo.outliers('2026-01-01', '2026-01-31')
        self.assertEqual(out['items'], [])

    def test_override_does_not_change_totals(self):
        tables = {**_accounts(), **_categories()}
        transactions = [
            _tx(i, '1', f'2026-01-{i:02d}', 100, '1', 'Aluguel')
            for i in range(1, 6)
        ]
        transactions.append(_tx(
            6, '1', '2026-01-20', 100000, '1', 'Reforma', override='true'))
        tables['transactions'] = transactions
        repo = AnalyticsRepository(1, _conn(tables))
        flows = repo.flow_summary('competencia', '2026-01-01', '2026-01-31')
        # 5 * 100 + 100000 = 100500; o override não altera o total canônico.
        self.assertEqual(flows['expense_cents'], 100500)
        out = repo.outliers('2026-01-01', '2026-01-31')
        self.assertEqual([i['id'] for i in out['items']], [6])


class TwoUserContractPhase7Test(unittest.TestCase):
    def test_no_cross_user_leak_in_outliers(self):
        tables = {
            'accounts': [
                {'id': '1', 'user_id': '1', 'name': 'Conta A', 'type': 'checking',
                 'initial_balance_cents': '0', 'currency': 'BRL'},
                {'id': '2', 'user_id': '2', 'name': 'Conta B', 'type': 'checking',
                 'initial_balance_cents': '0', 'currency': 'BRL'},
            ],
            'categories': [
                {'id': '1', 'user_id': '1', 'name': 'Moradia', 'type': 'expense'},
                {'id': '2', 'user_id': '2', 'name': 'Moradia', 'type': 'expense'},
            ],
            'transactions': [
                *[_tx(i, '1', f'2026-01-{i:02d}', 100, '1', 'Aluguel',
                      account_id='1') for i in range(1, 6)],
                _tx(6, '1', '2026-01-20', 100000, '1', 'Reforma',
                    account_id='1'),
                *[_tx(10 + i, '2', f'2026-01-{i:02d}', 100, '2', 'Aluguel',
                      account_id='2') for i in range(1, 7)],
            ],
        }
        conn = _conn(tables)
        repo1 = AnalyticsRepository(1, conn)
        repo2 = AnalyticsRepository(2, conn)
        out1 = repo1.outliers('2026-01-01', '2026-01-31')
        out2 = repo2.outliers('2026-01-01', '2026-01-31')
        self.assertEqual([i['id'] for i in out1['items']], [6])
        self.assertEqual(out2['items'], [])


if __name__ == '__main__':
    unittest.main()
