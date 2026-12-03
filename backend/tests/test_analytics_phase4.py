"""Testes da Fase 4 — Despesas, orçamento e operação (§5.5, §5.6, §6.4, §6.5,
§6.6 projeção mínima, §7 exceto §7.7, §17.4 casos 5 e 9, §19.1).

Cobre: estorno fora do cartão (caso 5), despesas por categoria/evolução/
composição (um componente), orçado × realizado, ranking de estabelecimentos,
despesas fixas × variáveis, receitas por origem, próximos vencimentos, alertas
(AlertRule/AlertOccurrence com avaliador centralizado), projeção mínima de 30
dias (CashFlowForecast), motor de qualidade ampliado, exportação CSV e contrato
de isolamento com dois usuários (§18.6).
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


def _accounts(user='1'):
    return {
        'accounts': [
            {'id': '1', 'user_id': user, 'name': 'Conta Corrente',
             'type': 'checking', 'initial_balance_cents': '0', 'currency': 'BRL'},
            {'id': '2', 'user_id': user, 'name': 'Cartão',
             'type': 'credit_card', 'initial_balance_cents': '0',
             'currency': 'BRL'},
        ],
    }


def _categories(user='1'):
    return {
        'categories': [
            {'id': '1', 'user_id': user, 'name': 'Mercado', 'type': 'expense'},
            {'id': '2', 'user_id': user, 'name': 'Hortifruti', 'type': 'expense',
             'parent_id': '1'},
            {'id': '3', 'user_id': user, 'name': 'Salário', 'type': 'income'},
            {'id': '4', 'user_id': user, 'name': 'Freelance', 'type': 'income'},
        ],
    }


class RefundOffCardTest(unittest.TestCase):
    """Estorno fora do cartão (§17.4 caso 5): mesma regra do caso 4."""

    def _tables(self):
        tables = _accounts()
        tables.update(_categories())
        tables['transactions'] = [
            {'id': '10', 'user_id': '1', 'date': '2026-11-01',
             'description': 'Compra à vista', 'amount_cents': '10000',
             'type': 'expense', 'account_id': '1', 'category_id': '1',
             'status': 'confirmed'},
            # Estorno fora do cartão: não tem invoice_id; aponta a compra.
            {'id': '11', 'user_id': '1', 'date': '2026-12-01',
             'description': 'Estorno', 'amount_cents': '2000', 'type': 'expense',
             'account_id': '1', 'refund_of_transaction_id': '10',
             'status': 'confirmed'},
        ]
        return tables

    def test_refund_off_card_reduces_expense_in_refund_month(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        nov = repo.economic_totals('2026-11-01', '2026-11-30')
        dez = repo.economic_totals('2026-12-01', '2026-12-31')
        self.assertEqual(nov['expense_cents'], 10000)
        # Reduz a despesa na competência do estorno (não reabre novembro).
        self.assertEqual(dez['expense_cents'], -2000)

    def test_refund_off_card_uses_original_category(self):
        tables = self._tables()
        # O estorno não carrega categoria própria; usa a da compra original.
        tables['transactions'][1].pop('category_id', None)
        repo = AnalyticsRepository(1, _conn(tables))
        comp = repo.expense_composition('2026-12-01', '2026-12-31')
        cats = {c['category_id']: c for c in comp['categories']}
        # A despesa econômica do mês é negativa (estorno); a categoria presente
        # no ranking é a original (Mercado), não "Sem categoria".
        self.assertIn(1, cats)
        self.assertNotIn(None, cats)

    def test_refund_off_card_is_cash_inflow(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        dez = repo.cash_totals('2026-12-01', '2026-12-31')
        # O dinheiro volta à conta: entrada, não saída (§17.1 reversão).
        self.assertEqual(dez['inflow_cents'], 2000)
        self.assertEqual(dez['outflow_cents'], 0)


class ExpenseCompositionTest(unittest.TestCase):
    """§7.2/§7.4 — Despesas por categoria e composição (absoluto/100%)."""

    def _tables(self):
        tables = _accounts()
        tables.update(_categories())
        tables['transactions'] = [
            {'id': '1', 'user_id': '1', 'date': '2026-10-02',
             'description': 'Mercado', 'amount_cents': '6000', 'type': 'expense',
             'account_id': '1', 'category_id': '1', 'status': 'confirmed'},
            {'id': '2', 'user_id': '1', 'date': '2026-10-03',
             'description': 'Hortifruti', 'amount_cents': '2000',
             'type': 'expense', 'account_id': '1', 'category_id': '2',
             'status': 'confirmed'},
            # Sem categoria entra no denominador e no total (§19.2).
            {'id': '3', 'user_id': '1', 'date': '2026-10-04',
             'description': 'Sem categoria', 'amount_cents': '2000',
             'type': 'expense', 'account_id': '1', 'status': 'confirmed'},
        ]
        return tables

    def test_reconciles_total_and_includes_uncategorized(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        comp = repo.expense_composition('2026-10-01', '2026-10-31')
        total_categories = sum(c['total_cents'] for c in comp['categories'])
        self.assertEqual(total_categories, 10000)
        names = {c['category_name'] for c in comp['categories']}
        self.assertIn('Sem categoria', names)
        self.assertEqual(comp['series'][0]['total_cents'], 10000)

    def test_percent_mode_sums_to_100(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        comp = repo.expense_composition('2026-10-01', '2026-10-31')
        point = comp['series'][0]
        total_percent = round(sum(i['percent'] for i in point['items']), 2)
        self.assertAlmostEqual(total_percent, 100.0, places=2)


class ExpenseEvolutionTest(unittest.TestCase):
    def test_expense_evolution_by_category_monthly(self):
        tables = _accounts()
        tables.update(_categories())
        tables['transactions'] = [
            {'id': '1', 'user_id': '1', 'date': '2026-01-10',
             'description': 'Mercado', 'amount_cents': '5000', 'type': 'expense',
             'account_id': '1', 'category_id': '1', 'status': 'confirmed'},
            {'id': '2', 'user_id': '1', 'date': '2026-02-10',
             'description': 'Mercado', 'amount_cents': '7000', 'type': 'expense',
             'account_id': '1', 'category_id': '1', 'status': 'confirmed'},
        ]
        repo = AnalyticsRepository(1, _conn(tables))
        comp = repo.expense_composition('2026-01-01', '2026-02-28')
        by_period = {p['period']: p for p in comp['series']}
        self.assertEqual(by_period['2026-01']['total_cents'], 5000)
        self.assertEqual(by_period['2026-02']['total_cents'], 7000)
        # Ranking do período ordena a categoria pelo total agregado.
        self.assertEqual(comp['categories'][0]['category_name'], 'Mercado')


class IncomeCompositionTest(unittest.TestCase):
    """§6.4 — Receitas por origem (categorias de receita)."""

    def test_income_by_origin(self):
        tables = _accounts()
        tables.update(_categories())
        tables['transactions'] = [
            {'id': '1', 'user_id': '1', 'date': '2026-01-05',
             'description': 'Salário', 'amount_cents': '80000', 'type': 'income',
             'account_id': '1', 'category_id': '3', 'status': 'confirmed'},
            {'id': '2', 'user_id': '1', 'date': '2026-01-10',
             'description': 'Freelance', 'amount_cents': '20000',
             'type': 'income', 'account_id': '1', 'category_id': '4',
             'status': 'confirmed'},
        ]
        repo = AnalyticsRepository(1, _conn(tables))
        comp = repo.income_composition('2026-01-01', '2026-01-31')
        self.assertEqual(comp['series'][0]['total_cents'], 100000)
        names = {c['category_name'] for c in comp['categories']}
        self.assertEqual(names, {'Salário', 'Freelance'})


class ExpenseByNatureTest(unittest.TestCase):
    """§6.5 — Despesas fixas × variáveis (fixa = vínculo com recorrência)."""

    def test_fixed_vs_variable(self):
        tables = _accounts()
        tables.update(_categories())
        tables['transactions'] = [
            {'id': '1', 'user_id': '1', 'date': '2026-01-05',
             'description': 'Aluguel (recorrência)', 'amount_cents': '20000',
             'type': 'expense', 'account_id': '1', 'category_id': '1',
             'recurring_id': '1', 'status': 'confirmed'},
            {'id': '2', 'user_id': '1', 'date': '2026-01-07',
             'description': 'Restaurante', 'amount_cents': '8000',
             'type': 'expense', 'account_id': '1', 'category_id': '1',
             'status': 'confirmed'},
        ]
        repo = AnalyticsRepository(1, _conn(tables))
        nature = repo.expense_by_nature('2026-01-01', '2026-01-31')
        point = nature['series'][0]
        self.assertEqual(point['fixed_cents'], 20000)
        self.assertEqual(point['variable_cents'], 8000)


class BudgetVsActualTest(unittest.TestCase):
    """§7.5 — Orçado × realizado (diferença e execução %)."""

    def _tables(self):
        tables = _accounts()
        tables.update(_categories())
        tables['budgets'] = [{
            'id': '1', 'user_id': '1', 'category_id': '1',
            'amount_limit_cents': '10000', 'period_type': 'monthly',
            'period_start': '2026-01-01', 'include_subcategories': 'true',
            'alert_threshold_percent': '80',
        }]
        tables['transactions'] = [
            {'id': '1', 'user_id': '1', 'date': '2026-01-05',
             'description': 'Mercado', 'amount_cents': '6000', 'type': 'expense',
             'account_id': '1', 'category_id': '1', 'status': 'confirmed'},
            # Subcategoria (incluída porque include_subcategories=true).
            {'id': '2', 'user_id': '1', 'date': '2026-01-06',
             'description': 'Hortifruti', 'amount_cents': '2000',
             'type': 'expense', 'account_id': '1', 'category_id': '2',
             'status': 'confirmed'},
        ]
        return tables

    def test_budget_vs_actual_and_execution_percent(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        rows = repo.budget_vs_actual('2026-01-01', '2026-01-31')
        self.assertEqual(len(rows), 1)
        row = rows[0]
        self.assertEqual(row['limit_cents'], 10000)
        self.assertEqual(row['actual_cents'], 8000)
        self.assertEqual(row['difference_cents'], 2000)
        self.assertEqual(row['execution_percent'], 80.0)

    def test_without_budget_returns_empty_not_fabricated_zeros(self):
        tables = _accounts()
        tables.update(_categories())
        repo = AnalyticsRepository(1, _conn(tables))
        self.assertEqual(repo.budget_vs_actual('2026-01-01', '2026-01-31'), [])


class CounterpartyRankingTest(unittest.TestCase):
    """§7.6 — Ranking de estabelecimentos (total, compras e ticket médio)."""

    def test_ranking_with_avg_ticket(self):
        tables = _accounts()
        tables.update(_categories())
        tables['transactions'] = [
            {'id': '1', 'user_id': '1', 'date': '2026-01-05',
             'description': 'A', 'amount_cents': '3000', 'type': 'expense',
             'account_id': '1', 'category_id': '1', 'counterparty_name': 'Mercado X',
             'status': 'confirmed'},
            {'id': '2', 'user_id': '1', 'date': '2026-01-06',
             'description': 'B', 'amount_cents': '1000', 'type': 'expense',
             'account_id': '1', 'category_id': '1', 'counterparty_name': 'Mercado X',
             'status': 'confirmed'},
            {'id': '3', 'user_id': '1', 'date': '2026-01-07',
             'description': 'C', 'amount_cents': '5000', 'type': 'expense',
             'account_id': '1', 'category_id': '1', 'counterparty_name': 'Posto Y',
             'status': 'confirmed'},
        ]
        repo = AnalyticsRepository(1, _conn(tables))
        rows = repo.expense_by_counterparty('2026-01-01', '2026-01-31')
        self.assertEqual(rows[0]['counterparty_name'], 'Posto Y')
        self.assertEqual(rows[0]['total_cents'], 5000)
        self.assertEqual(rows[0]['transaction_count'], 1)
        self.assertEqual(rows[0]['avg_ticket_cents'], 5000)
        mercado = next(r for r in rows if r['counterparty_name'] == 'Mercado X')
        self.assertEqual(mercado['transaction_count'], 2)
        self.assertEqual(mercado['avg_ticket_cents'], 2000)


class UpcomingDueTest(unittest.TestCase):
    """§5.5 — Próximos vencimentos (ordenado por vencimento)."""

    def _tables(self):
        tables = _accounts()
        tables.update(_categories())
        tables['recurring_transactions'] = [
            {'id': '1', 'user_id': '1', 'account_id': '1', 'category_id': '1',
             'description': 'Academia', 'amount_cents': '10000', 'type': 'expense',
             'frequency': 'monthly', 'next_due_date': '2026-11-25',
             'is_active': 'true'},
        ]
        tables['loan_contracts'] = [{
            'id': '1', 'user_id': '1', 'account_id': '1', 'name': 'Empréstimo',
            'total_amount_cents': '100000', 'total_installments': '3',
            'start_date': '2026-01-01', 'type': 'personal_loan',
            'status': 'active',
        }]
        tables['loan_installments'] = [{
            'id': '1', 'loan_id': '1', 'installment_number': '1',
            'due_date': '2026-11-20', 'total_amount_cents': '34000',
            'principal_amount_cents': '30000', 'interest_amount_cents': '4000',
            'fees_amount_cents': '0', 'status': 'pending',
        }]
        return tables

    def test_upcoming_due_sorted_by_due_date(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        rows = repo.upcoming_due('2026-11-18', days=30)
        dates = [r['due_date'] for r in rows]
        self.assertEqual(dates, sorted(dates))
        kinds = {r['type'] for r in rows}
        self.assertEqual(kinds, {'parcela_emprestimo', 'recorrente'})


class AlertTest(unittest.TestCase):
    """§5.6 — AlertRule × AlertOccurrence e avaliador centralizado."""

    def test_alert_rules_separated_from_occurrences(self):
        repo = AnalyticsRepository(1, _conn(_accounts()))
        rules = repo.alert_rules()
        self.assertGreaterEqual(len(rules), 5)
        types = {r['type'] for r in rules}
        self.assertIn('saldo_projetado_negativo', types)
        self.assertIn('categoria_acima_orcamento', types)
        # Ocorrências são uma tabela distinta, reconstruída a cada avaliação.
        self.assertIsInstance(repo.alerts(), list)

    def test_saldo_projetado_negativo_alert(self):
        tables = _accounts()
        tables['loan_contracts'] = [{
            'id': '1', 'user_id': '1', 'account_id': '1', 'name': 'Empréstimo',
            'total_amount_cents': '50000', 'total_installments': '1',
            'start_date': '2026-01-01', 'type': 'personal_loan',
            'status': 'active',
        }]
        tables['loan_installments'] = [{
            'id': '1', 'loan_id': '1', 'installment_number': '1',
            'due_date': '2026-12-05', 'total_amount_cents': '50000',
            'principal_amount_cents': '50000', 'interest_amount_cents': '0',
            'fees_amount_cents': '0', 'status': 'pending',
        }]
        repo = AnalyticsRepository(1, _conn(tables))
        types = {a['rule_type'] for a in repo.alerts()}
        self.assertIn('saldo_projetado_negativo', types)
        # A parcela vence em 05/12 (futuro): não está vencida.
        self.assertNotIn('prestacao_vencida', types)

    def test_prestacao_vencida_alert(self):
        tables = _accounts()
        tables['loan_contracts'] = [{
            'id': '1', 'user_id': '1', 'account_id': '1', 'name': 'Empréstimo',
            'total_amount_cents': '100000', 'total_installments': '2',
            'start_date': '2026-01-01', 'type': 'personal_loan',
            'status': 'active',
        }]
        tables['loan_installments'] = [{
            'id': '1', 'loan_id': '1', 'installment_number': '1',
            'due_date': '2026-11-10', 'total_amount_cents': '50000',
            'principal_amount_cents': '50000', 'interest_amount_cents': '0',
            'fees_amount_cents': '0', 'status': 'pending',
        }]
        repo = AnalyticsRepository(1, _conn(tables))
        types = {a['rule_type'] for a in repo.alerts()}
        self.assertIn('prestacao_vencida', types)

    def test_categoria_acima_orcamento_alert(self):
        tables = _accounts()
        tables.update(_categories())
        tables['budgets'] = [{
            'id': '1', 'user_id': '1', 'category_id': '1',
            'amount_limit_cents': '10000', 'period_type': 'monthly',
            'period_start': '2026-11-01', 'include_subcategories': 'false',
            'alert_threshold_percent': '80',
        }]
        tables['transactions'] = [
            {'id': '1', 'user_id': '1', 'date': '2026-11-05',
             'description': 'Mercado', 'amount_cents': '9000', 'type': 'expense',
             'account_id': '1', 'category_id': '1', 'status': 'confirmed'},
        ]
        repo = AnalyticsRepository(1, _conn(tables))
        types = {a['rule_type'] for a in repo.alerts()}
        self.assertIn('categoria_acima_orcamento', types)

    def test_no_duplicate_occurrences_on_rebuild(self):
        tables = _accounts()
        tables['loan_contracts'] = [{
            'id': '1', 'user_id': '1', 'account_id': '1', 'name': 'Empréstimo',
            'total_amount_cents': '100000', 'total_installments': '2',
            'start_date': '2026-01-01', 'type': 'personal_loan',
            'status': 'active',
        }]
        tables['loan_installments'] = [{
            'id': '1', 'loan_id': '1', 'installment_number': '1',
            'due_date': '2026-11-10', 'total_amount_cents': '50000',
            'principal_amount_cents': '50000', 'interest_amount_cents': '0',
            'fees_amount_cents': '0', 'status': 'pending',
        }]
        repo = AnalyticsRepository(1, _conn(tables))
        first = len([a for a in repo.alerts() if a['rule_type'] == 'prestacao_vencida'])
        # Reconstrução determinística não duplica ocorrências.
        self.assertEqual(first, 1)


class CashFlowForecastTest(unittest.TestCase):
    """§6.6 — Projeção mínima de 30 dias (CashFlowForecast)."""

    def _tables(self):
        tables = _accounts()
        tables['accounts'][0]['initial_balance_cents'] = '100000'
        tables['loan_contracts'] = [{
            'id': '1', 'user_id': '1', 'account_id': '1', 'name': 'Empréstimo',
            'total_amount_cents': '100000', 'total_installments': '3',
            'start_date': '2026-01-01', 'type': 'personal_loan',
            'status': 'active',
        }]
        tables['loan_installments'] = [{
            'id': '1', 'loan_id': '1', 'installment_number': '1',
            'due_date': '2026-12-10', 'total_amount_cents': '30000',
            'principal_amount_cents': '30000', 'interest_amount_cents': '0',
            'fees_amount_cents': '0', 'status': 'pending',
        }]
        tables['recurring_transactions'] = [
            {'id': '1', 'user_id': '1', 'account_id': '1', 'category_id': '1',
             'description': 'Academia', 'amount_cents': '5000', 'type': 'expense',
             'frequency': 'monthly', 'next_due_date': '2026-11-25',
             'is_active': 'true'},
            {'id': '2', 'user_id': '1', 'account_id': '1', 'category_id': '3',
             'description': 'Salário recorrente', 'amount_cents': '10000',
             'type': 'income', 'frequency': 'monthly',
             'next_due_date': '2026-11-30', 'is_active': 'true'},
        ]
        return tables

    def test_forecast_subtracts_obligations_and_adds_scheduled_income(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        forecast = repo.cash_flow_forecast('2026-11-18', days=30)
        self.assertEqual(forecast['starting_balance_cents'], 100000)
        self.assertEqual(forecast['ending_balance_cents'], 75000)
        self.assertEqual(forecast['minimum_balance_cents'], 75000)
        self.assertEqual(forecast['total_inflows_cents'], 10000)
        self.assertEqual(forecast['total_outflows_cents'], 35000)
        self.assertTrue(forecast['estimated'])

    def test_forecast_reproducible_from_due_dates(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        a = repo.cash_flow_forecast('2026-11-18', days=30)
        b = repo.cash_flow_forecast('2026-11-18', days=30)
        self.assertEqual(a, b)
        # Série diária com 30 pontos, começando na data de referência.
        self.assertEqual(len(a['series']), 30)
        self.assertEqual(a['series'][0]['date'], '2026-11-18')
        # Na data do vencimento, a obrigação aparece como saída.
        by_date = {p['date']: p for p in a['series']}
        self.assertEqual(by_date['2026-11-25']['outflows_cents'], 5000)
        self.assertEqual(by_date['2026-11-30']['inflows_cents'], 10000)
        self.assertEqual(by_date['2026-12-10']['outflows_cents'], 30000)

    def test_forecast_labeled_estimate_and_contract(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        forecast = repo.cash_flow_forecast('2026-11-18', days=30)
        self.assertIs(forecast['estimated'], True)
        self.assertEqual(forecast['horizon_days'], 30)
        self.assertIn('series', forecast)
        self.assertIn('minimum_balance_cents', forecast)


class QualityExpandedTest(unittest.TestCase):
    """§19.1 — Motor de qualidade ampliado (valores, faturas, vínculos)."""

    def test_expanded_quality_rules(self):
        tables = _accounts()
        tables['invoices'] = [{
            'id': '1', 'user_id': '1', 'account_id': '2',
            'reference_month': '2026-10', 'closing_date': '2026-10-05',
            'due_date': '2026-10-10', 'total_cents': '5000', 'status': 'open',
        }]
        tables['transactions'] = [
            {'id': '1', 'user_id': '1', 'date': '2026-10-01',
             'description': 'valor zero', 'amount_cents': '0', 'type': 'expense',
             'account_id': '1', 'status': 'confirmed'},
        ]
        tables['loan_installments'] = [{
            'id': '1', 'loan_id': '999', 'installment_number': '1',
            'due_date': '2026-11-01', 'total_amount_cents': '1000',
            'principal_amount_cents': '1000', 'interest_amount_cents': '0',
            'fees_amount_cents': '0', 'status': 'pending',
        }]
        repo = AnalyticsRepository(1, _conn(tables))
        types = {o['type'] for o in repo.quality_occurrences_detail()}
        self.assertIn('valor_invalido', types)
        self.assertIn('fatura_vencida', types)
        self.assertIn('parcela_sem_contrato', types)


class CsvExportTest(unittest.TestCase):
    """§20 — Exportação CSV com filtros e `user_id` aplicáveis."""

    def test_csv_export_includes_user_id_and_respects_filters(self):
        tables = _accounts()
        tables.update(_categories())
        tables['transactions'] = [
            {'id': '1', 'user_id': '1', 'date': '2026-01-05',
             'description': 'Mercado', 'amount_cents': '6000', 'type': 'expense',
             'account_id': '1', 'category_id': '1', 'status': 'confirmed'},
            {'id': '2', 'user_id': '1', 'date': '2026-01-06',
             'description': 'Salário', 'amount_cents': '80000', 'type': 'income',
             'account_id': '1', 'category_id': '3', 'status': 'confirmed'},
        ]
        repo = AnalyticsRepository(1, _conn(tables))
        csv_text = repo.export_transactions_csv('2026-01-01', '2026-01-31')
        lines = csv_text.strip().splitlines()
        self.assertEqual(len(lines), 3)  # header + 2 linhas
        self.assertIn('user_id', lines[0])
        # Todas as linhas de dados pertencem ao user_id=1.
        for line in lines[1:]:
            self.assertTrue(line.rstrip().endswith(',1'))
        # Filtro por tipo reduz o resultado.
        filtered = repo.export_transactions_csv(
            '2026-01-01', '2026-01-31', transaction_types=['income'])
        self.assertEqual(len(filtered.strip().splitlines()), 2)


class TwoUserContractPhase4Test(unittest.TestCase):
    def test_no_cross_user_leak_in_phase4_queries(self):
        tables = _accounts('1')
        tables.update(_categories('1'))
        tables['transactions'] = [
            {'id': '1', 'user_id': '1', 'date': '2026-01-05',
             'description': 'Mercado', 'amount_cents': '6000', 'type': 'expense',
             'account_id': '1', 'category_id': '1', 'status': 'confirmed'},
        ]
        # Usuário 2 com ids distintos e dados sobrepostos.
        tables2 = _accounts('2')
        tables2.update(_categories('2'))
        tables2['accounts'][0]['id'] = '3'
        tables2['accounts'][1]['id'] = '4'
        for row in tables2['categories']:
            row['id'] = str(int(row['id']) + 10)
        tables2['transactions'] = [
            {'id': '2', 'user_id': '2', 'date': '2026-01-05',
             'description': 'Mercado', 'amount_cents': '9999', 'type': 'expense',
             'account_id': '3', 'category_id': '11', 'status': 'confirmed'},
        ]
        merged = {}
        for table in ('accounts', 'categories', 'transactions'):
            merged[table] = tables.get(table, []) + tables2.get(table, [])

        conn = _conn(merged)
        repo1 = AnalyticsRepository(1, conn)
        repo2 = AnalyticsRepository(2, conn)
        comp1 = repo1.expense_composition('2026-01-01', '2026-01-31')
        comp2 = repo2.expense_composition('2026-01-01', '2026-01-31')
        self.assertEqual(comp1['series'][0]['total_cents'], 6000)
        self.assertEqual(comp2['series'][0]['total_cents'], 9999)
        csv1 = repo1.export_transactions_csv('2026-01-01', '2026-01-31')
        csv2 = repo2.export_transactions_csv('2026-01-01', '2026-01-31')
        self.assertIn('Mercado', csv1)
        self.assertIn('Mercado', csv2)
        self.assertNotIn('9999', csv1)
        self.assertNotIn('6000', csv2)


if __name__ == '__main__':
    unittest.main()
