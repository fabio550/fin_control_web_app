"""Testes da Fase 1 (métricas do dashboard): posição × fluxo, taxa do regime,
evolução mensal, saldo consolidado, categorias, cobertura (§12.7) e contrato
de isolamento com dois usuários nas consultas da fase (§18.6)."""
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


def _checking(user='1', tracking='2026-01-01'):
    account = {
        'id': '1', 'user_id': user, 'name': 'Conta', 'type': 'checking',
        'initial_balance_cents': '0', 'currency': 'BRL',
    }
    if tracking:
        account['tracking_start_date'] = tracking
    return account


class BalancePositionTest(unittest.TestCase):
    def test_available_balance_is_position_with_account_count(self):
        tables = {'accounts': [
            {'id': '1', 'user_id': '1', 'name': 'CC', 'type': 'checking',
             'initial_balance_cents': '10000', 'tracking_start_date': '2026-01-01'},
            {'id': '2', 'user_id': '1', 'name': 'Carteira', 'type': 'cash',
             'initial_balance_cents': '5000', 'tracking_start_date': '2026-01-01'},
            {'id': '3', 'user_id': '1', 'name': 'Cartão', 'type': 'credit_card',
             'initial_balance_cents': '0', 'tracking_start_date': '2026-01-01'},
        ], 'transactions': [
            {'id': '10', 'user_id': '1', 'date': '2026-11-01',
             'amount_cents': '1000', 'type': 'income', 'account_id': '1',
             'status': 'confirmed'},
        ]}
        result = AnalyticsRepository(1, _conn(tables)).available_balance()
        self.assertEqual(result['balance_cents'], 16000)
        self.assertEqual(result['account_count'], 2)
        self.assertEqual(result['coverage']['state'], 'com_dados')
        # Data de referência é uma posição (não um período).
        self.assertIn('reference_date', result)

    def test_available_balance_without_monetary_accounts(self):
        tables = {'accounts': [
            {'id': '1', 'user_id': '1', 'name': 'Cartão', 'type': 'credit_card',
             'initial_balance_cents': '0', 'tracking_start_date': '2026-01-01'},
        ]}
        result = AnalyticsRepository(1, _conn(tables)).available_balance()
        self.assertEqual(result['balance_cents'], 0)
        self.assertEqual(result['account_count'], 0)
        self.assertEqual(result['coverage']['state'], 'sem_informacao')


class FlowSummaryTest(unittest.TestCase):
    def test_competencia_flow_and_tax(self):
        tables = {'accounts': [_checking()], 'transactions': [
            {'id': '1', 'user_id': '1', 'date': '2026-11-01',
             'amount_cents': '100000', 'type': 'income', 'account_id': '1',
             'status': 'confirmed'},
            {'id': '2', 'user_id': '1', 'date': '2026-11-02',
             'amount_cents': '40000', 'type': 'expense', 'account_id': '1',
             'status': 'confirmed'},
        ]}
        result = AnalyticsRepository(1, _conn(tables)).flow_summary(
            'competencia', '2026-11-01', '2026-11-30')
        self.assertEqual(result['income_cents'], 100000)
        self.assertEqual(result['expense_cents'], 40000)
        self.assertEqual(result['result_cents'], 60000)
        self.assertEqual(result['rate']['label'], 'Taxa de resultado econômico')
        self.assertEqual(result['rate']['percent'], 60.0)

    def test_caixa_flow_and_tax(self):
        # Compra no cartão + pagamento: caixa não reconhece a compra como
        # saída; reconhece o pagamento da fatura (Fase 0, caso 1).
        tables = {'accounts': [_checking(), {
            'id': '2', 'user_id': '1', 'name': 'Cartão', 'type': 'credit_card',
            'initial_balance_cents': '0', 'currency': 'BRL'},
        ], 'credit_card_details': [
            {'account_id': '2', 'closing_day': '5', 'due_day': '10'},
        ], 'invoices': [
            {'id': '1', 'user_id': '1', 'account_id': '2',
             'reference_month': '2026-11', 'closing_date': '2026-11-05',
             'due_date': '2026-12-10', 'total_cents': '10000',
             'payment_transaction_id': '101', 'status': 'paid'},
        ], 'transactions': [
            {'id': '10', 'user_id': '1', 'date': '2026-11-20',
             'amount_cents': '10000', 'type': 'expense', 'account_id': '2',
             'invoice_id': '1', 'status': 'confirmed'},
            {'id': '101', 'user_id': '1', 'date': '2026-12-10',
             'amount_cents': '10000', 'type': 'transfer_out', 'account_id': '1',
             'destination_account_id': '2', 'transfer_group_id': 'pg1',
             'status': 'confirmed'},
            {'id': '102', 'user_id': '1', 'date': '2026-12-10',
             'amount_cents': '10000', 'type': 'transfer_in', 'account_id': '2',
             'source_account_id': '1', 'transfer_group_id': 'pg1',
             'status': 'confirmed'},
        ]}
        result = AnalyticsRepository(1, _conn(tables)).flow_summary(
            'caixa', '2026-12-01', '2026-12-31')
        self.assertEqual(result['income_cents'], 0)
        self.assertEqual(result['expense_cents'], 10000)
        self.assertEqual(result['result_cents'], -10000)
        self.assertEqual(result['rate']['label'], 'Taxa de superávit de caixa')
        # Denominador (recebimentos) zero → taxa não calculável (§17.2).
        self.assertIsNone(result['rate']['percent'])

    def test_tax_not_calculable_when_no_income(self):
        tables = {'accounts': [_checking()], 'transactions': [
            {'id': '1', 'user_id': '1', 'date': '2026-11-02',
             'amount_cents': '40000', 'type': 'expense', 'account_id': '1',
             'status': 'confirmed'},
        ]}
        result = AnalyticsRepository(1, _conn(tables)).flow_summary(
            'competencia', '2026-11-01', '2026-11-30')
        self.assertEqual(result['result_cents'], -40000)
        self.assertIsNone(result['rate']['percent'])
        self.assertEqual(result['rate']['numerator_cents'], -40000)
        self.assertEqual(result['rate']['denominator_cents'], 0)


class FlowEvolutionTest(unittest.TestCase):
    def test_monthly_buckets_fill_zero_months(self):
        tables = {'accounts': [_checking()], 'transactions': [
            {'id': '1', 'user_id': '1', 'date': '2026-10-05',
             'amount_cents': '5000', 'type': 'income', 'account_id': '1',
             'status': 'confirmed'},
            {'id': '2', 'user_id': '1', 'date': '2026-10-07',
             'amount_cents': '2000', 'type': 'expense', 'account_id': '1',
             'status': 'confirmed'},
            {'id': '3', 'user_id': '1', 'date': '2026-12-15',
             'amount_cents': '3000', 'type': 'expense', 'account_id': '1',
             'status': 'confirmed'},
        ]}
        buckets = AnalyticsRepository(1, _conn(tables)).flow_evolution(
            'competencia', '2026-10-01', '2026-12-31')
        self.assertEqual([b['period'] for b in buckets],
                         ['2026-10', '2026-11', '2026-12'])
        october, november, december = buckets
        self.assertEqual(october['income_cents'], 5000)
        self.assertEqual(october['expense_cents'], 2000)
        self.assertEqual(october['result_cents'], 3000)
        # Novembro: dentro da cobertura e sem lançamentos → zero confirmado.
        self.assertEqual(november['income_cents'], 0)
        self.assertEqual(november['coverage']['state'], 'zero_confirmado')
        self.assertEqual(december['expense_cents'], 3000)

    def test_deleted_transactions_are_excluded(self):
        tables = {'accounts': [_checking()], 'transactions': [
            {'id': '1', 'user_id': '1', 'date': '2026-11-01',
             'amount_cents': '99999', 'type': 'income', 'account_id': '1',
             'status': 'confirmed', 'deleted_at': '2026-11-10T00:00:00Z'},
            {'id': '2', 'user_id': '1', 'date': '2026-11-02',
             'amount_cents': '1000', 'type': 'income', 'account_id': '1',
             'status': 'confirmed'},
        ]}
        repo = AnalyticsRepository(1, _conn(tables))
        result = repo.flow_summary('competencia', '2026-11-01', '2026-11-30')
        self.assertEqual(result['income_cents'], 1000)
        self.assertEqual(repo.available_balance_cents(), 1000)


class BalanceEvolutionTest(unittest.TestCase):
    def test_monthly_closing_balance_is_position_not_sum(self):
        tables = {'accounts': [{
            'id': '1', 'user_id': '1', 'name': 'CC', 'type': 'checking',
            'initial_balance_cents': '100000', 'tracking_start_date': '2026-01-01'},
        ], 'transactions': [
            {'id': '1', 'user_id': '1', 'date': '2026-01-10',
             'amount_cents': '5000', 'type': 'income', 'account_id': '1',
             'status': 'confirmed'},
            {'id': '2', 'user_id': '1', 'date': '2026-02-20',
             'amount_cents': '2000', 'type': 'expense', 'account_id': '1',
             'status': 'confirmed'},
        ]}
        buckets = AnalyticsRepository(1, _conn(tables)).balance_evolution(
            '2026-01-01', '2026-02-28')
        self.assertEqual(len(buckets), 2)
        self.assertEqual(buckets[0]['balance_cents'], 105000)  # 100000+5000
        self.assertEqual(buckets[1]['balance_cents'], 103000)  # 105000-2000

    def test_transfer_between_own_accounts_nets_zero(self):
        tables = {'accounts': [
            {'id': '1', 'user_id': '1', 'name': 'A', 'type': 'checking',
             'initial_balance_cents': '10000', 'tracking_start_date': '2026-01-01'},
            {'id': '2', 'user_id': '1', 'name': 'B', 'type': 'checking',
             'initial_balance_cents': '0', 'tracking_start_date': '2026-01-01'},
        ], 'transactions': [
            {'id': '11', 'user_id': '1', 'date': '2026-01-05',
             'amount_cents': '5000', 'type': 'transfer_out', 'account_id': '1',
             'destination_account_id': '2', 'transfer_group_id': 't1',
             'status': 'confirmed'},
            {'id': '12', 'user_id': '1', 'date': '2026-01-05',
             'amount_cents': '5000', 'type': 'transfer_in', 'account_id': '2',
             'source_account_id': '1', 'transfer_group_id': 't1',
             'status': 'confirmed'},
        ]}
        buckets = AnalyticsRepository(1, _conn(tables)).balance_evolution(
            '2026-01-01', '2026-01-31')
        # Consolidado (A+B) mantém 10000; a transferência não altera o total.
        self.assertEqual(buckets[0]['balance_cents'], 10000)


class ExpenseByCategoryTest(unittest.TestCase):
    def test_reconciles_total_and_includes_uncategorized(self):
        tables = {'accounts': [_checking()], 'categories': [
            {'id': '1', 'user_id': '1', 'name': 'Alimentação', 'type': 'expense'},
            {'id': '2', 'user_id': '1', 'name': 'Moradia', 'type': 'expense'},
        ], 'transactions': [
            {'id': '1', 'user_id': '1', 'date': '2026-11-01',
             'amount_cents': '6000', 'type': 'expense', 'account_id': '1',
             'category_id': '1', 'status': 'confirmed'},
            {'id': '2', 'user_id': '1', 'date': '2026-11-02',
             'amount_cents': '3000', 'type': 'expense', 'account_id': '1',
             'category_id': '2', 'status': 'confirmed'},
            {'id': '3', 'user_id': '1', 'date': '2026-11-03',
             'amount_cents': '1000', 'type': 'expense', 'account_id': '1',
             'category_id': '', 'status': 'confirmed'},
        ]}
        rows = AnalyticsRepository(1, _conn(tables)).expense_by_category(
            '2026-11-01', '2026-11-30')
        names = {r['category_name'] for r in rows}
        self.assertIn('Alimentação', names)
        self.assertIn('Sem categoria', names)
        self.assertEqual(sum(r['total_cents'] for r in rows), 10000)
        self.assertAlmostEqual(sum(r['percent'] for r in rows), 100.0, places=1)
        uncategorized = next(r for r in rows if r['category_name'] == 'Sem categoria')
        self.assertEqual(uncategorized['transaction_count'], 1)


class CoverageTest(unittest.TestCase):
    def test_sem_informacao_before_tracking(self):
        tables = {'accounts': [_checking(tracking='2026-06-01')], 'transactions': [
            {'id': '1', 'user_id': '1', 'date': '2026-07-01',
             'amount_cents': '1000', 'type': 'income', 'account_id': '1',
             'status': 'confirmed'},
        ]}
        result = AnalyticsRepository(1, _conn(tables)).flow_summary(
            'competencia', '2025-01-01', '2025-12-31')
        self.assertEqual(result['coverage']['state'], 'sem_informacao')
        self.assertEqual(result['coverage']['since'], '2026-06-01')

    def test_zero_confirmado_within_coverage(self):
        tables = {'accounts': [_checking(tracking='2026-01-01')], 'transactions': []}
        result = AnalyticsRepository(1, _conn(tables)).flow_summary(
            'competencia', '2026-03-01', '2026-03-31')
        self.assertEqual(result['coverage']['state'], 'zero_confirmado')

    def test_parcial_with_entities_without_coverage(self):
        tables = {'accounts': [
            {'id': '1', 'user_id': '1', 'name': 'A', 'type': 'checking',
             'initial_balance_cents': '0', 'tracking_start_date': '2026-01-01'},
            {'id': '2', 'user_id': '1', 'name': 'B', 'type': 'checking',
             'initial_balance_cents': '0', 'tracking_start_date': '2026-06-01'},
        ], 'transactions': [
            {'id': '1', 'user_id': '1', 'date': '2026-02-01',
             'amount_cents': '1000', 'type': 'income', 'account_id': '1',
             'status': 'confirmed'},
        ]}
        result = AnalyticsRepository(1, _conn(tables)).flow_summary(
            'competencia', '2026-01-01', '2026-03-31')
        self.assertEqual(result['coverage']['state'], 'parcial')
        self.assertIn('B', result['coverage']['accounts_without_coverage'])


class TwoUserContractPhase1Test(unittest.TestCase):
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

    def test_no_cross_user_leak_in_phase1_queries(self):
        conn = _conn(self._tables())
        repo1 = AnalyticsRepository(1, conn)
        repo2 = AnalyticsRepository(2, conn)
        s1 = repo1.flow_summary('competencia', '2026-11-01', '2026-11-30')
        s2 = repo2.flow_summary('competencia', '2026-11-01', '2026-11-30')
        self.assertEqual((s1['income_cents'], s1['expense_cents']), (10000, 3000))
        self.assertEqual((s2['income_cents'], s2['expense_cents']), (50000, 7000))
        self.assertEqual(repo1.available_balance()['balance_cents'], 11000 - 3000)
        self.assertEqual(repo2.available_balance()['balance_cents'], 2000 + 50000 - 7000)
        cat1 = {r['category_name'] for r in repo1.expense_by_category(
            '2026-11-01', '2026-11-30')}
        self.assertEqual(cat1, {'C1'})
        cat2 = {r['category_name'] for r in repo2.expense_by_category(
            '2026-11-01', '2026-11-30')}
        self.assertEqual(cat2, {'C2'})
        evo1 = repo1.flow_evolution('competencia', '2026-11-01', '2026-11-30')
        evo2 = repo2.flow_evolution('competencia', '2026-11-01', '2026-11-30')
        self.assertEqual(evo1[0]['income_cents'], 10000)
        self.assertEqual(evo2[0]['income_cents'], 50000)
        bal1 = repo1.balance_evolution('2026-11-01', '2026-11-30')
        bal2 = repo2.balance_evolution('2026-11-01', '2026-11-30')
        self.assertEqual(bal1[0]['balance_cents'], 1000 + 10000 - 3000)
        self.assertEqual(bal2[0]['balance_cents'], 2000 + 50000 - 7000)


if __name__ == '__main__':
    unittest.main()
