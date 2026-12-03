"""Testes da Fase 2: filtros, granularidade (dia/semana/mês/trimestre/ano),
comparação temporal (§4.3/§12.7), saldo por conta (§6.3), drill-down com
informações de origem (§11) e contrato de isolamento com dois usuários (§18.6)."""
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


def _checking(user='1', tracking='2026-01-01', account_id='1', initial='0'):
    account = {
        'id': account_id, 'user_id': user, 'name': 'Conta', 'type': 'checking',
        'initial_balance_cents': initial, 'currency': 'BRL',
    }
    if tracking:
        account['tracking_start_date'] = tracking
    return account


class GranularityTest(unittest.TestCase):
    def _tables(self):
        return {'accounts': [_checking()], 'transactions': [
            {'id': '1', 'user_id': '1', 'date': '2026-11-02',
             'amount_cents': '10000', 'type': 'income', 'account_id': '1',
             'status': 'confirmed'},
            {'id': '2', 'user_id': '1', 'date': '2026-11-20',
             'amount_cents': '4000', 'type': 'expense', 'account_id': '1',
             'status': 'confirmed'},
            {'id': '3', 'user_id': '1', 'date': '2026-12-05',
             'amount_cents': '2000', 'type': 'expense', 'account_id': '1',
             'status': 'confirmed'},
        ]}

    def test_flow_series_month_quarter_year_buckets(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        months = repo.flow_series('competencia', '2026-11-01', '2026-12-31')
        self.assertEqual([b['period'] for b in months['series']],
                         ['2026-11', '2026-12'])
        quarters = repo.flow_series(
            'competencia', '2026-01-01', '2026-12-31', granularity='quarter')
        self.assertEqual([b['period'] for b in quarters['series']],
                         ['2026-Q1', '2026-Q2', '2026-Q3', '2026-Q4'])
        self.assertEqual(quarters['series'][3]['result_cents'], 4000)
        years = repo.flow_series(
            'competencia', '2026-01-01', '2026-12-31', granularity='year')
        self.assertEqual([b['period'] for b in years['series']], ['2026'])

    def test_flow_series_day_and_week_buckets(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        days = repo.flow_series(
            'competencia', '2026-11-01', '2026-11-30', granularity='day')
        self.assertEqual(len(days['series']), 30)
        self.assertEqual(days['series'][0]['period'], '2026-11-01')
        self.assertEqual(days['series'][1]['income_cents'], 10000)
        weeks = repo.flow_series(
            'competencia', '2026-11-01', '2026-11-30', granularity='week')
        # As chaves de semana seguem ISO-8601 (`ano-Wsemanas`).
        self.assertTrue(all(b['period'].startswith('2026-W') for b in weeks['series']))

    def test_flow_series_zero_confirmado_within_coverage(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        series = repo.flow_series('competencia', '2026-11-01', '2026-12-31')
        december = series['series'][1]
        self.assertEqual(december['income_cents'], 0)
        self.assertEqual(december['expense_cents'], 2000)


class ComparisonTest(unittest.TestCase):
    def _tables(self, tracking='2024-06-01'):
        return {'accounts': [_checking(tracking=tracking)], 'transactions': [
            {'id': '1', 'user_id': '1', 'date': '2026-11-01',
             'amount_cents': '100000', 'type': 'income', 'account_id': '1',
             'status': 'confirmed'},
            {'id': '2', 'user_id': '1', 'date': '2026-11-02',
             'amount_cents': '40000', 'type': 'expense', 'account_id': '1',
             'status': 'confirmed'},
            {'id': '3', 'user_id': '1', 'date': '2026-10-05',
             'amount_cents': '50000', 'type': 'income', 'account_id': '1',
             'status': 'confirmed'},
            {'id': '4', 'user_id': '1', 'date': '2025-11-05',
             'amount_cents': '30000', 'type': 'income', 'account_id': '1',
             'status': 'confirmed'},
        ]}

    def test_previous_period_equivalent_range_and_values(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        result = repo.flow_summary(
            'competencia', '2026-11-01', '2026-11-30',
            comparison='previous_period')
        comparison = result['comparison']
        # Período anterior equivalente: [2026-10-02, 2026-10-31].
        self.assertEqual(comparison['start'], '2026-10-02')
        self.assertEqual(comparison['end'], '2026-10-31')
        self.assertEqual(comparison['income_cents'], 50000)
        self.assertEqual(comparison['state'], 'ok')

    def test_previous_year_same_period(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        result = repo.flow_summary(
            'competencia', '2026-11-01', '2026-11-30',
            comparison='previous_year')
        comparison = result['comparison']
        self.assertEqual(comparison['start'], '2025-11-01')
        self.assertEqual(comparison['end'], '2025-11-30')
        self.assertEqual(comparison['income_cents'], 30000)
        self.assertEqual(comparison['state'], 'ok')

    def test_variation_percent_and_zero_denominator(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        result = repo.flow_summary(
            'competencia', '2026-11-01', '2026-11-30',
            comparison='previous_period')
        comparison = result['comparison']
        # (100000 - 50000) / 50000 = 100%.
        self.assertEqual(comparison['income_variation_percent'], 100.0)
        # Despesa anterior = 0 → variação não calculável (§17.2).
        self.assertIsNone(comparison['expense_variation_percent'])

    def test_comparison_indisponivel_before_coverage(self):
        # Cobertura começa em 2026-06-01; o mesmo período do ano anterior é
        # integralmente anterior → indisponível.
        tables = {'accounts': [_checking(tracking='2026-06-01')], 'transactions': [
            {'id': '1', 'user_id': '1', 'date': '2026-11-01',
             'amount_cents': '1000', 'type': 'income', 'account_id': '1',
             'status': 'confirmed'},
        ]}
        result = AnalyticsRepository(1, _conn(tables)).flow_summary(
            'competencia', '2026-11-01', '2026-11-30',
            comparison='previous_year')
        self.assertEqual(result['comparison']['state'], 'indisponivel')

    def test_comparison_parcial_with_partial_coverage(self):
        tables = {'accounts': [
            {'id': '1', 'user_id': '1', 'name': 'A', 'type': 'checking',
             'initial_balance_cents': '0', 'tracking_start_date': '2025-01-01'},
            {'id': '2', 'user_id': '1', 'name': 'B', 'type': 'checking',
             'initial_balance_cents': '0', 'tracking_start_date': '2026-01-01'},
        ], 'transactions': [
            {'id': '1', 'user_id': '1', 'date': '2026-11-01',
             'amount_cents': '1000', 'type': 'income', 'account_id': '1',
             'status': 'confirmed'},
        ]}
        result = AnalyticsRepository(1, _conn(tables)).flow_summary(
            'competencia', '2026-11-01', '2026-11-30',
            comparison='previous_year')
        self.assertEqual(result['comparison']['state'], 'parcial')

    def test_flow_series_comparison_series_aligned(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        result = repo.flow_series(
            'competencia', '2026-11-01', '2026-12-31', granularity='month',
            comparison='previous_period')
        comparison = result['comparison']
        self.assertEqual(len(comparison['series']), 2)
        # [2026-11-01, 2026-12-31] deslocado 61 dias → [2026-09-01, 2026-10-31].
        self.assertEqual(comparison['start'], '2026-09-01')
        self.assertEqual(comparison['end'], '2026-10-31')


class FilterTest(unittest.TestCase):
    def _tables(self):
        return {
            'accounts': [
                _checking(account_id='1'),
                {'id': '2', 'user_id': '1', 'name': 'B', 'type': 'checking',
                 'initial_balance_cents': '0', 'tracking_start_date': '2026-01-01'},
            ],
            'categories': [
                {'id': '1', 'user_id': '1', 'name': 'Alimentação',
                 'type': 'expense'},
                {'id': '2', 'user_id': '1', 'name': 'Moradia', 'type': 'expense',
                 'parent_id': '1'},
            ],
            'counterparties': [
                {'id': '1', 'user_id': '1', 'name': 'Mercado'},
            ],
            'tags': [{'id': '1', 'user_id': '1', 'name': 'ferias'}],
            'transaction_tags': [
                {'transaction_id': '1', 'tag_id': '1'},
            ],
            'transactions': [
                {'id': '1', 'user_id': '1', 'date': '2026-11-01',
                 'amount_cents': '10000', 'type': 'expense', 'account_id': '1',
                 'category_id': '1', 'counterparty_id': '1', 'status': 'confirmed'},
                {'id': '2', 'user_id': '1', 'date': '2026-11-02',
                 'amount_cents': '3000', 'type': 'expense', 'account_id': '2',
                 'category_id': '2', 'status': 'confirmed'},
                {'id': '3', 'user_id': '1', 'date': '2026-11-03',
                 'amount_cents': '5000', 'type': 'income', 'account_id': '1',
                 'category_id': '', 'status': 'confirmed'},
            ],
        }

    def test_filter_by_account(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        result = repo.flow_summary(
            'competencia', '2026-11-01', '2026-11-30', account_ids=['1'])
        self.assertEqual(result['income_cents'], 5000)
        self.assertEqual(result['expense_cents'], 10000)

    def test_filter_by_category_and_subcategory(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        result = repo.flow_summary(
            'competencia', '2026-11-01', '2026-11-30', category_ids=['2'])
        self.assertEqual(result['expense_cents'], 3000)

    def test_filter_by_counterparty_and_tag(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        by_counterparty = repo.flow_summary(
            'competencia', '2026-11-01', '2026-11-30', counterparty_ids=['1'])
        self.assertEqual(by_counterparty['expense_cents'], 10000)
        by_tag = repo.flow_summary(
            'competencia', '2026-11-01', '2026-11-30', tag_ids=['1'])
        self.assertEqual(by_tag['expense_cents'], 10000)

    def test_filter_uncategorized(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        result = repo.flow_summary(
            'competencia', '2026-11-01', '2026-11-30', category_ids=[''])
        self.assertEqual(result['income_cents'], 5000)
        self.assertEqual(result['expense_cents'], 0)

    def test_expense_by_category_respects_filters(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        rows = repo.expense_by_category(
            '2026-11-01', '2026-11-30', account_ids=['1'])
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0]['category_name'], 'Alimentação')

    def test_balance_series_only_account_filter_applies(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        series = repo.balance_series('2026-11-01', '2026-11-30',
                                     account_ids=['1'])
        self.assertEqual(len(series['accounts']), 1)
        self.assertEqual(series['accounts'][0]['id'], 1)


class BalanceSeriesTest(unittest.TestCase):
    def _tables(self):
        return {'accounts': [
            {'id': '1', 'user_id': '1', 'name': 'CC', 'type': 'checking',
             'initial_balance_cents': '100000', 'tracking_start_date': '2026-01-01'},
            {'id': '2', 'user_id': '1', 'name': 'Carteira', 'type': 'cash',
             'initial_balance_cents': '0', 'tracking_start_date': '2026-01-01'},
        ], 'transactions': [
            {'id': '1', 'user_id': '1', 'date': '2026-01-10',
             'amount_cents': '5000', 'type': 'income', 'account_id': '1',
             'status': 'confirmed'},
            {'id': '2', 'user_id': '1', 'date': '2026-02-20',
             'amount_cents': '2000', 'type': 'expense', 'account_id': '2',
             'status': 'confirmed'},
        ]}

    def test_per_account_and_consolidated_balance(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        series = repo.balance_series('2026-01-01', '2026-02-28')['series']
        self.assertEqual(len(series), 2)
        january, february = series
        self.assertEqual(january['balance_cents'], 105000)
        by_id = {a['id']: a['balance_cents'] for a in january['accounts']}
        self.assertEqual(by_id, {1: 105000, 2: 0})
        self.assertEqual(february['balance_cents'], 103000)
        self.assertEqual(february['accounts'][1]['balance_cents'], -2000)

    def test_closing_balance_is_position_not_sum(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        series = repo.balance_series('2026-01-01', '2026-02-28')['series']
        # Fevereiro (103000) não soma janeiro (105000): é posição no fechamento.
        self.assertEqual(series[1]['balance_cents'], 103000)


class DrillDownTest(unittest.TestCase):
    def test_transactions_include_origin_info(self):
        tables = {'accounts': [_checking()], 'transactions': [
            {'id': '1', 'user_id': '1', 'date': '2026-11-01',
             'amount_cents': '1000', 'type': 'expense', 'account_id': '1',
             'status': 'confirmed', 'counterparty_name': 'Padaria',
             'invoice_id': '9', 'payment_method': 'pix',
             'source_origin': 'pdf_statement'},
        ]}
        rows = AnalyticsRepository(1, _conn(tables)).transactions(
            '2026-11-01', '2026-11-30')
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0]['counterparty_name'], 'Padaria')
        self.assertEqual(rows[0]['invoice_id'], 9)
        self.assertEqual(rows[0]['payment_method'], 'pix')
        self.assertEqual(rows[0]['source_origin'], 'pdf_statement')

    def test_transactions_respect_filters_and_origin(self):
        tables = {'accounts': [_checking()], 'counterparties': [
            {'id': '1', 'user_id': '1', 'name': 'Mercado'},
        ], 'transactions': [
            {'id': '1', 'user_id': '1', 'date': '2026-11-01',
             'amount_cents': '1000', 'type': 'expense', 'account_id': '1',
             'counterparty_id': '1', 'status': 'confirmed'},
            {'id': '2', 'user_id': '1', 'date': '2026-11-02',
             'amount_cents': '2000', 'type': 'income', 'account_id': '1',
             'status': 'pending'},
        ]}
        repo = AnalyticsRepository(1, _conn(tables))
        # Por padrão, só lançamentos realizados.
        self.assertEqual(len(repo.transactions('2026-11-01', '2026-11-30')), 1)
        rows = repo.transactions('2026-11-01', '2026-11-30',
                                 transaction_statuses=['pending'])
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0]['type'], 'income')
        self.assertEqual(rows[0]['status'], 'pending')


class FilterOptionsTest(unittest.TestCase):
    def test_lists_user_scoped_entities(self):
        tables = {
            'accounts': [
                _checking(),
                {'id': '2', 'user_id': '1', 'name': 'Cartão',
                 'type': 'credit_card', 'initial_balance_cents': '0'},
            ],
            'categories': [
                {'id': '1', 'user_id': '1', 'name': 'Alimentação',
                 'type': 'expense'},
            ],
            'counterparties': [{'id': '1', 'user_id': '1', 'name': 'Mercado'}],
            'tags': [{'id': '1', 'user_id': '1', 'name': 'ferias'}],
            'transactions': [
                {'id': '1', 'user_id': '1', 'date': '2026-11-01',
                 'amount_cents': '1000', 'type': 'expense', 'account_id': '1',
                 'status': 'confirmed'},
            ],
        }
        options = AnalyticsRepository(1, _conn(tables)).filter_options()
        self.assertEqual(sorted(a['id'] for a in options['accounts']), [1, 2])
        self.assertEqual([c['id'] for c in options['cards']], [2])
        self.assertEqual(len(options['categories']), 1)
        self.assertEqual(options['transaction_types'], ['expense'])
        self.assertEqual(options['transaction_statuses'], ['confirmed'])


class TwoUserContractPhase2Test(unittest.TestCase):
    def _tables(self):
        return {
            'accounts': [
                {'id': '1', 'user_id': '1', 'name': 'A', 'type': 'checking',
                 'initial_balance_cents': '1000', 'tracking_start_date': '2026-01-01'},
                {'id': '2', 'user_id': '2', 'name': 'B', 'type': 'checking',
                 'initial_balance_cents': '2000', 'tracking_start_date': '2026-01-01'},
            ],
            'categories': [
                {'id': '1', 'user_id': '1', 'name': 'C1', 'type': 'expense'},
                {'id': '2', 'user_id': '2', 'name': 'C2', 'type': 'expense'},
            ],
            'transactions': [
                {'id': '10', 'user_id': '1', 'date': '2026-11-01',
                 'amount_cents': '10000', 'type': 'income', 'account_id': '1',
                 'category_id': '1', 'status': 'confirmed'},
                {'id': '11', 'user_id': '1', 'date': '2026-11-02',
                 'amount_cents': '3000', 'type': 'expense', 'account_id': '1',
                 'category_id': '1', 'status': 'confirmed'},
                {'id': '20', 'user_id': '2', 'date': '2026-11-01',
                 'amount_cents': '50000', 'type': 'income', 'account_id': '2',
                 'category_id': '2', 'status': 'confirmed'},
                {'id': '21', 'user_id': '2', 'date': '2026-11-02',
                 'amount_cents': '7000', 'type': 'expense', 'account_id': '2',
                 'category_id': '2', 'status': 'confirmed'},
            ],
        }

    def test_no_cross_user_leak_in_phase2_queries(self):
        conn = _conn(self._tables())
        repo1 = AnalyticsRepository(1, conn)
        repo2 = AnalyticsRepository(2, conn)
        s1 = repo1.flow_series('competencia', '2026-11-01', '2026-11-30')
        s2 = repo2.flow_series('competencia', '2026-11-01', '2026-11-30')
        self.assertEqual(s1['series'][0]['income_cents'], 10000)
        self.assertEqual(s2['series'][0]['income_cents'], 50000)
        b1 = repo1.balance_series('2026-11-01', '2026-11-30')
        b2 = repo2.balance_series('2026-11-01', '2026-11-30')
        self.assertEqual(b1['series'][0]['balance_cents'], 1000 + 10000 - 3000)
        self.assertEqual(b2['series'][0]['balance_cents'], 2000 + 50000 - 7000)
        self.assertEqual([c['name'] for c in repo1.filter_options()['categories']],
                         ['C1'])
        self.assertEqual([c['name'] for c in repo2.filter_options()['categories']],
                         ['C2'])
        t1 = repo1.transactions('2026-11-01', '2026-11-30')
        t2 = repo2.transactions('2026-11-01', '2026-11-30')
        self.assertEqual([r['amount_cents'] for r in t1], [3000, 10000])
        self.assertEqual([r['amount_cents'] for r in t2], [7000, 50000])


if __name__ == '__main__':
    unittest.main()
