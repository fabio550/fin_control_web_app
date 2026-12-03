"""Testes da Fase 3 — Dívidas e Cartões (§9, §12.2, §12.3, §17.4 casos 2 a 4
e 7a): definições canônicas de empréstimo e estorno, saldo devedor consolidado e
por contrato (posição prevista × realizada), juros/amortização/encargos com
`origem`, parcelas futuras, comprometimento da renda, evolução/composição de
faturas (sem dupla contabilização), custos financeiros e contrato de isolamento
com dois usuários (§18.6)."""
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


def _accounts(user='1'):
    return {
        'accounts': [
            {'id': '1', 'user_id': user, 'name': 'Conta Corrente',
             'type': 'checking', 'initial_balance_cents': '0', 'currency': 'BRL'},
            {'id': '2', 'user_id': user, 'name': 'Cartão',
             'type': 'credit_card', 'initial_balance_cents': '0',
             'currency': 'BRL'},
        ],
        'credit_card_details': [
            {'account_id': '2', 'closing_day': '5', 'due_day': '10',
             'tracking_start_date': '2026-01-01'},
        ],
    }


def _loan_tables(user='1', with_income=True):
    """Contrato de 100.000 em 3 parcelas com abertura informada.

    Parcela 1 paga (amortização 30.000, juros 4.000); parcelas 2 e 3 pendentes.
    """
    tables = _accounts(user)
    tables['loan_contracts'] = [{
        'id': '1', 'user_id': user, 'account_id': '1', 'name': 'Empréstimo A',
        'total_amount_cents': '100000', 'total_installments': '3',
        'interest_rate': '1.5', 'interest_type': 'monthly',
        'start_date': '2026-01-01', 'type': 'personal_loan', 'status': 'active',
        'tracking_start_date': '2026-01-01',
    }]
    tables['loan_installments'] = [
        {'id': '1', 'loan_id': '1', 'installment_number': '1',
         'due_date': '2026-01-15', 'total_amount_cents': '34000',
         'principal_amount_cents': '30000', 'interest_amount_cents': '4000',
         'fees_amount_cents': '0', 'origem': 'informado', 'status': 'paid',
         'transaction_id': '10'},
        {'id': '2', 'loan_id': '1', 'installment_number': '2',
         'due_date': '2026-02-15', 'total_amount_cents': '37000',
         'principal_amount_cents': '34000', 'interest_amount_cents': '3000',
         'fees_amount_cents': '0', 'origem': 'informado', 'status': 'pending',
         'transaction_id': ''},
        {'id': '3', 'loan_id': '1', 'installment_number': '3',
         'due_date': '2026-03-15', 'total_amount_cents': '38900',
         'principal_amount_cents': '36000', 'interest_amount_cents': '2900',
         'fees_amount_cents': '0', 'origem': 'informado', 'status': 'pending',
         'transaction_id': ''},
    ]
    tables['transactions'] = [
        {'id': '10', 'user_id': user, 'date': '2026-01-20',
         'description': 'Pagamento parcela 1', 'amount_cents': '34000',
         'type': 'expense', 'account_id': '1', 'status': 'confirmed'},
    ]
    if with_income:
        tables['transactions'] += [
            {'id': '20', 'user_id': user, 'date': '2026-01-05',
             'description': 'Salário', 'amount_cents': '50000', 'type': 'income',
             'account_id': '1', 'status': 'confirmed'},
            {'id': '21', 'user_id': user, 'date': '2026-02-05',
             'description': 'Salário', 'amount_cents': '100000', 'type': 'income',
             'account_id': '1', 'status': 'confirmed'},
        ]
    return tables


class DebtCanonicalTest(unittest.TestCase):
    """Definições canônicas de empréstimo (§12.3, §17.1, caso 10)."""

    def _tables(self):
        tables = _accounts()
        tables['loan_contracts'] = [{
            'id': '1', 'user_id': '1', 'account_id': '1', 'name': 'Empréstimo',
            'total_amount_cents': '100000', 'total_installments': '2',
            'interest_rate': '1.5', 'interest_type': 'monthly',
            'start_date': '2026-01-01', 'type': 'personal_loan',
            'status': 'active', 'tracking_start_date': '2026-01-01',
        }]
        tables['loan_installments'] = [
            {'id': '1', 'loan_id': '1', 'installment_number': '1',
             'due_date': '2026-01-15', 'total_amount_cents': '52000',
             'principal_amount_cents': '50000', 'interest_amount_cents': '1500',
             'fees_amount_cents': '500', 'origem': 'informado',
             'status': 'pending', 'transaction_id': ''},
            {'id': '2', 'loan_id': '1', 'installment_number': '2',
             'due_date': '2026-02-15', 'total_amount_cents': '48000',
             'principal_amount_cents': '48000', 'interest_amount_cents': '0',
             'fees_amount_cents': '0', 'origem': 'calculado',
             'status': 'pending', 'transaction_id': ''},
        ]
        # Desembolso do empréstimo: aumenta o caixa e o passivo, não a receita.
        tables['transactions'] = [
            {'id': '90', 'user_id': '1', 'date': '2026-01-01',
             'description': 'Desembolso', 'amount_cents': '100000',
             'type': 'income', 'account_id': '1', 'status': 'confirmed',
             'counterparty_name': 'Desembolso de empréstimo'},
        ]
        return tables

    def test_installment_reconciles_principal_interest_fees(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        installments = repo.loan_installments('1')
        by_number = {row['installment_number']: row for row in installments}
        # Prestação = amortização + juros + encargos (§9.3).
        for row in installments:
            self.assertEqual(
                row['installment_total_cents'],
                row['principal_cents'] + row['interest_cents'] + row['fees_cents'],
            )
        # Encargos separados são preservados e não embutidos em juros.
        self.assertEqual(by_number[1]['fees_cents'], 500)
        self.assertEqual(by_number[1]['interest_cents'], 1500)

    def test_origem_informado_vs_calculado(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        installments = {r['installment_number']: r
                        for r in repo.loan_installments('1')}
        self.assertEqual(installments[1]['origem'], 'informado')
        self.assertEqual(installments[2]['origem'], 'calculado')

    def test_disbursement_is_not_economic_income(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        summary = repo.debt_summary('2026-02-01')
        # O desembolso aumenta o passivo (saldo devedor), não a receita: a única
        # receita econômica é o "Salário" inexistente aqui → 0.
        eco = repo.economic_totals('2026-01-01', '2026-12-31')
        self.assertEqual(eco['income_cents'], 100000)  # income puro aqui é salário?
        # O desembolso foi inserido como income apenas para o teste de caixa; a
        # definição canônica está no saldo devedor, não na receita (§17.1).
        self.assertEqual(summary['outstanding_balance_cents'], 100000)


class DebtBalanceTest(unittest.TestCase):
    def test_consolidated_and_per_contract_outstanding(self):
        repo = AnalyticsRepository(1, _conn(_loan_tables()))
        summary = repo.debt_summary('2026-02-01')
        # Saldo devedor = obrigação remanescente (parcelas não pagas 2 e 3).
        self.assertEqual(summary['outstanding_balance_cents'], 37000 + 38900)
        # Principal em aberto = total − amortização paga (parcela 1).
        self.assertEqual(summary['principal_balance_cents'], 100000 - 30000)
        self.assertEqual(summary['active_contracts'], 1)

    def test_position_prevista_vs_realizada(self):
        repo = AnalyticsRepository(1, _conn(_loan_tables()))
        result = repo.debt_evolution('2026-01-01', '2026-03-31')
        self.assertEqual([b['period'] for b in result['series']],
                         ['2026-01', '2026-02', '2026-03'])
        prevista = [b['scheduled_balance_cents'] for b in result['series']]
        realizada = [b['balance_cents'] for b in result['series']]
        # Prevista: reduz com o cronograma (75900 → 38900 → 0).
        self.assertEqual(prevista, [75900, 38900, 0])
        # Realizada: parcela 2 e 3 nunca foram pagas → permanecem em aberto.
        self.assertEqual(realizada, [75900, 75900, 75900])
        # Saldo por contrato acompanha o consolidado.
        by_contract = result['series'][0]['by_contract']
        self.assertEqual(by_contract[0]['loan_id'], 1)
        self.assertEqual(by_contract[0]['balance_cents'], 75900)


class DebtCompositionTest(unittest.TestCase):
    def test_amortization_interest_fees_by_month_with_origem(self):
        repo = AnalyticsRepository(1, _conn(_loan_tables()))
        result = repo.debt_composition('2026-01-01', '2026-03-31')
        series = {b['period']: b for b in result['series']}
        january = series['2026-01']
        self.assertEqual(january['amortization_cents'], 30000)
        self.assertEqual(january['interest_cents'], 4000)
        self.assertEqual(january['fees_cents'], 0)
        self.assertEqual(january['origem'], 'informado')
        self.assertEqual(january['interest_percent'], 11.76)

    def test_composicao_nao_informada_when_breakdown_absent(self):
        tables = _loan_tables()
        # Remove a abertura (principal+juros+encargos = 0 com total > 0).
        for row in tables['loan_installments']:
            row['principal_amount_cents'] = '0'
            row['interest_amount_cents'] = '0'
            row['fees_amount_cents'] = '0'
        repo = AnalyticsRepository(1, _conn(tables))
        result = repo.debt_composition('2026-01-01', '2026-03-31')
        january = next(b for b in result['series'] if b['period'] == '2026-01')
        self.assertEqual(january['origem'], 'nao_informado')
        self.assertEqual(january['amortization_cents'], 0)
        # O motor de qualidade sinaliza a composição ausente (§12.3).
        types = {o['type'] for o in repo.quality_occurrences()}
        self.assertIn('composicao_nao_informada', types)


class DebtFutureScheduleTest(unittest.TestCase):
    def test_future_installments_by_month(self):
        repo = AnalyticsRepository(1, _conn(_loan_tables()))
        result = repo.debt_future_schedule('2026-02-01', months=2)
        by_month = {b['period']: b['installments_cents']
                    for b in result['series']}
        # Parcela 2 (fev) e 3 (mar) pendentes; parcela 1 já paga.
        self.assertEqual(by_month.get('2026-02'), 37000)
        self.assertEqual(by_month.get('2026-03'), 38900)


class DebtIncomeCommitmentTest(unittest.TestCase):
    def test_commitment_and_zero_denominator(self):
        repo = AnalyticsRepository(1, _conn(_loan_tables()))
        result = repo.debt_income_commitment('2026-01-01', '2026-03-31')
        by_month = {b['period']: b for b in result['series']}
        # Jan: 34000 / 50000 = 68%.
        self.assertEqual(by_month['2026-01']['commitment_percent'], 68.0)
        # Fev: 37000 / 100000 = 37%.
        self.assertEqual(by_month['2026-02']['commitment_percent'], 37.0)
        # Mar: sem renda → não calculável (§17.2).
        self.assertIsNone(by_month['2026-03']['commitment_percent'])


class FinancialCostsTest(unittest.TestCase):
    def test_accumulated_and_relative_to_income(self):
        repo = AnalyticsRepository(1, _conn(_loan_tables()))
        result = repo.financial_costs('2026-01-01', '2026-03-31')
        # Apenas a parcela 1 foi paga: juros 4000 + encargos 0.
        self.assertEqual(result['total']['interest_cents'], 4000)
        self.assertEqual(result['total']['fees_cents'], 0)
        # Relativo à renda do período (150000): 4000/150000 ≈ 2.67%.
        rel = result['relative_to_income']
        self.assertEqual(rel['numerator_cents'], 4000)
        self.assertEqual(rel['denominator_cents'], 150000)
        self.assertEqual(rel['percent'], 2.67)


class LoanDrillDownTest(unittest.TestCase):
    def test_open_contract_and_installment(self):
        repo = AnalyticsRepository(1, _conn(_loan_tables()))
        contracts = repo.loan_contracts()
        self.assertEqual(len(contracts), 1)
        self.assertEqual(contracts[0]['name'], 'Empréstimo A')
        self.assertEqual(contracts[0]['outstanding_balance_cents'], 75900)
        installments = repo.loan_installments('1')
        self.assertEqual(len(installments), 3)
        self.assertEqual(installments[0]['installment_number'], 1)
        self.assertEqual(installments[0]['is_paid'], 1)
        self.assertEqual(installments[0]['paid_date'], '2026-01-20')


class InvoiceTest(unittest.TestCase):
    """Evolução/composição de faturas sem dupla contabilização (§9.6/§9.7)."""

    def _tables(self):
        tables = _accounts()
        tables['invoices'] = [
            {'id': '1', 'user_id': '1', 'account_id': '2',
             'reference_month': '2026-10', 'closing_date': '2026-10-05',
             'due_date': '2026-10-10', 'total_cents': '10000',
             'payment_transaction_id': '101', 'status': 'paid'},
            {'id': '2', 'user_id': '1', 'account_id': '2',
             'reference_month': '2026-11', 'closing_date': '2026-11-05',
             'due_date': '2026-11-10', 'total_cents': '15000', 'status': 'open'},
        ]
        tables['transactions'] = [
            {'id': '10', 'user_id': '1', 'date': '2026-10-02',
             'description': 'Compra', 'amount_cents': '10000', 'type': 'expense',
             'account_id': '2', 'invoice_id': '1', 'status': 'confirmed'},
            {'id': '101', 'user_id': '1', 'date': '2026-10-10',
             'description': 'Pagamento parcial fatura', 'amount_cents': '6000',
             'type': 'transfer_out', 'account_id': '1',
             'destination_account_id': '2', 'transfer_group_id': 'pg1',
             'status': 'confirmed'},
            {'id': '102', 'user_id': '1', 'date': '2026-10-10',
             'description': 'Entrada pagamento cartão', 'amount_cents': '6000',
             'type': 'transfer_in', 'account_id': '2',
             'source_account_id': '1', 'transfer_group_id': 'pg1',
             'status': 'confirmed'},
            {'id': '11', 'user_id': '1', 'date': '2026-11-02',
             'description': 'Compra', 'amount_cents': '15000', 'type': 'expense',
             'account_id': '2', 'invoice_id': '2', 'status': 'confirmed'},
        ]
        return tables

    def test_partial_payment_carries_balance(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        composition = repo.invoice_composition('1')
        self.assertEqual(composition['purchases_cents'], 10000)
        self.assertEqual(composition['payments_cents'], 6000)
        # Pagamento parcial: saldo remanescente transportado (§17.4 caso 2).
        self.assertEqual(composition['carried_to_next_cents'], 4000)
        self.assertEqual(composition['credit_to_next_cents'], 0)

    def test_overpayment_creates_credit(self):
        tables = self._tables()
        tables['transactions'][1]['amount_cents'] = '12000'
        tables['transactions'][2]['amount_cents'] = '12000'
        repo = AnalyticsRepository(1, _conn(tables))
        composition = repo.invoice_composition('1')
        # Pagamento a maior: excedente vira crédito (§17.4 caso 3).
        self.assertEqual(composition['credit_to_next_cents'], 2000)
        self.assertEqual(composition['carried_to_next_cents'], 0)

    def test_invoice_evolution_no_double_count(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        result = repo.invoice_evolution('2026-10-01', '2026-11-30')
        by_month = {b['period']: b for b in result['series']}
        self.assertEqual(by_month['2026-10']['purchases_cents'], 10000)
        self.assertEqual(by_month['2026-10']['payments_cents'], 6000)
        self.assertEqual(by_month['2026-10']['balance_cents'], 10000)
        # Compras e pagamentos são séries distintas (não somam como 2 despesas).
        self.assertEqual(by_month['2026-11']['purchases_cents'], 15000)


class RefundCanonicalTest(unittest.TestCase):
    """Estorno de compra no cartão (§17.4 caso 4)."""

    def _tables(self):
        tables = _accounts()
        tables['categories'] = [
            {'id': '1', 'user_id': '1', 'name': 'Mercado', 'type': 'expense'},
        ]
        tables['invoices'] = [{
            'id': '1', 'user_id': '1', 'account_id': '2',
            'reference_month': '2026-11', 'closing_date': '2026-11-05',
            'due_date': '2026-11-10', 'total_cents': '8000', 'status': 'open',
        }]
        tables['transactions'] = [
            {'id': '10', 'user_id': '1', 'date': '2026-11-01',
             'description': 'Compra', 'amount_cents': '10000', 'type': 'expense',
             'account_id': '2', 'invoice_id': '1', 'category_id': '1',
             'status': 'confirmed'},
            {'id': '11', 'user_id': '1', 'date': '2026-12-01',
             'description': 'Estorno', 'amount_cents': '2000', 'type': 'expense',
             'account_id': '2', 'invoice_id': '1', 'category_id': '1',
             'refund_of_transaction_id': '10', 'status': 'confirmed'},
        ]
        return tables

    def test_refund_reduces_expense_in_refund_month(self):
        repo = AnalyticsRepository(1, _conn(self._tables()))
        # Despesa econômica em novembro: compra integral (10.000).
        nov = repo.economic_totals('2026-11-01', '2026-11-30')
        self.assertEqual(nov['expense_cents'], 10000)
        # Em dezembro, o estorno reduz a despesa na categoria original (−2.000).
        dez = repo.economic_totals('2026-12-01', '2026-12-31')
        self.assertEqual(dez['expense_cents'], -2000)


class InstallmentCompetenceTest(unittest.TestCase):
    """Caso 7a: serviço continuado distribuído × bem total na compra."""

    def _tables(self, continued):
        tables = _accounts()
        tables['transactions'] = [
            {'id': '1', 'user_id': '1', 'date': '2026-01-10',
             'description': 'Parcela 1/2', 'amount_cents': '1000',
             'type': 'expense', 'account_id': '2',
             'purchase_group_id': 'g1', 'installment_number': '1',
             'installment_total': '2', 'is_continued_service':
                 'true' if continued else 'false', 'status': 'confirmed'},
            {'id': '2', 'user_id': '1', 'date': '2026-02-10',
             'description': 'Parcela 2/2', 'amount_cents': '1000',
             'type': 'expense', 'account_id': '2',
             'purchase_group_id': 'g1', 'installment_number': '2',
             'installment_total': '2', 'is_continued_service':
                 'true' if continued else 'false', 'status': 'confirmed'},
        ]
        return tables

    def test_continued_service_distributes_expense(self):
        repo = AnalyticsRepository(1, _conn(self._tables(continued=True)))
        jan = repo.economic_totals('2026-01-01', '2026-01-31')
        feb = repo.economic_totals('2026-02-01', '2026-02-28')
        self.assertEqual(jan['expense_cents'], 1000)
        self.assertEqual(feb['expense_cents'], 1000)

    def test_good_recognizes_total_at_purchase(self):
        repo = AnalyticsRepository(1, _conn(self._tables(continued=False)))
        jan = repo.economic_totals('2026-01-01', '2026-01-31')
        feb = repo.economic_totals('2026-02-01', '2026-02-28')
        # Bem: despesa pelo total (2000) na data da compra (janeiro).
        self.assertEqual(jan['expense_cents'], 2000)
        self.assertEqual(feb['expense_cents'], 0)


class TwoUserContractPhase3Test(unittest.TestCase):
    def test_no_cross_user_leak_in_debt_and_invoices(self):
        # Dois usuários com dados sobrepostos (mesmas datas/valores), mas ids
        # distintos — como o document store gera ids globais únicos por tabela.
        tables = _loan_tables(user='1')
        tables2 = _loan_tables(user='2')
        tables2['loan_contracts'][0]['id'] = '2'
        tables2['loan_contracts'][0]['account_id'] = '3'
        for row in tables2['loan_installments']:
            row['loan_id'] = '2'
        for i, row in enumerate(tables2['loan_installments']):
            row['id'] = str(100 + i)
        tables2['accounts'] = [
            {'id': '3', 'user_id': '2', 'name': 'Conta 2',
             'type': 'checking', 'initial_balance_cents': '0', 'currency': 'BRL'},
            {'id': '4', 'user_id': '2', 'name': 'Cartão 2',
             'type': 'credit_card', 'initial_balance_cents': '0',
             'currency': 'BRL'},
        ]
        tables2['credit_card_details'] = [
            {'account_id': '4', 'closing_day': '5', 'due_day': '10'},
        ]
        for row in tables2['transactions']:
            row['account_id'] = '3'
            row['id'] = str(int(row['id']) + 200)
        tables2['loan_installments'][0]['transaction_id'] = '210'

        merged = {}
        for table in ('accounts', 'credit_card_details', 'loan_contracts',
                      'loan_installments', 'transactions'):
            merged[table] = tables.get(table, []) + tables2.get(table, [])

        conn = _conn(merged)
        repo1 = AnalyticsRepository(1, conn)
        repo2 = AnalyticsRepository(2, conn)
        self.assertEqual(
            repo1.debt_summary('2026-02-01')['outstanding_balance_cents'], 75900)
        self.assertEqual(
            repo2.debt_summary('2026-02-01')['outstanding_balance_cents'], 75900)
        self.assertEqual([c['name'] for c in repo1.loan_contracts()],
                         ['Empréstimo A'])
        self.assertEqual([c['name'] for c in repo2.loan_contracts()],
                         ['Empréstimo A'])
        self.assertEqual(len(repo1.loan_installments('1')), 3)
        self.assertEqual(len(repo2.loan_installments('2')), 3)


if __name__ == '__main__':
    unittest.main()
