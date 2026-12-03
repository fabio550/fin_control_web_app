"""Testes da Fase 6 — Patrimônio e reserva de emergência (§8, §5.2, §18.3).

Cobrem: avaliações datadas (`asset_valuation`), reconstrução direta de posições
(fotografia no fechamento, nunca soma de fechamentos de meses diferentes),
ativos × passivos × patrimônio líquido, composições, variação do PL, cobertura
da reserva de emergência (ativos líquidos elegíveis, designação via flag,
bases essencial/consumo, horizontes e métrica em meses) e o contrato de
isolamento com dois usuários (§18.6).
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


def _accounts(user='1', initial='0', extra=None):
    rows = [
        {'id': '1', 'user_id': user, 'name': 'Conta Corrente',
         'type': 'checking', 'initial_balance_cents': initial,
         'currency': 'BRL'},
    ]
    if extra:
        rows.extend(extra)
    return {'accounts': rows}


class AssetValuationTest(unittest.TestCase):
    def test_valuation_has_source_and_reference_date(self):
        tables = _accounts()
        tables['asset_valuation'] = [
            {'id': '1', 'user_id': '1', 'name': 'HB20 2022',
             'asset_type': 'vehicle', 'reference_date': '2026-01-10',
             'value_cents': '50000', 'source': 'fipe'},
        ]
        conn = _conn(tables)
        row = conn.execute(
            "SELECT * FROM asset_valuation WHERE user_id = 1").fetchone()
        self.assertEqual(row['source'], 'fipe')
        self.assertEqual(row['reference_date'], '2026-01-10')
        self.assertEqual(row['value_cents'], 50000)

    def test_valuation_is_latest_at_reference_date(self):
        """Posição de ativo não monetário = avaliação mais recente até a data."""
        tables = _accounts()
        tables['asset_valuation'] = [
            {'id': '1', 'user_id': '1', 'name': 'HB20 2022',
             'asset_type': 'vehicle', 'reference_date': '2026-01-10',
             'value_cents': '50000', 'source': 'fipe'},
            {'id': '2', 'user_id': '1', 'name': 'HB20 2022',
             'asset_type': 'vehicle', 'reference_date': '2026-03-10',
             'value_cents': '48000', 'source': 'fipe'},
        ]
        repo = AnalyticsRepository(1, _conn(tables))
        feb = {c['class']: c['value_cents']
               for c in repo.asset_composition('2026-02-28')}
        mar = {c['class']: c['value_cents']
               for c in repo.asset_composition('2026-03-31')}
        self.assertEqual(feb['vehicles'], 50000)
        self.assertEqual(mar['vehicles'], 48000)

    def test_asset_composition_includes_only_classes_with_data(self):
        tables = _accounts(initial='50000')
        tables['asset_valuation'] = [
            {'id': '1', 'user_id': '1', 'name': 'HB20 2022',
             'asset_type': 'vehicle', 'reference_date': '2026-01-10',
             'value_cents': '20000', 'source': 'fipe'},
        ]
        repo = AnalyticsRepository(1, _conn(tables))
        classes = [c['class'] for c in repo.asset_composition('2026-01-31')]
        self.assertIn('cash_and_accounts', classes)
        self.assertIn('vehicles', classes)
        self.assertNotIn('real_estate', classes)
        self.assertNotIn('investments', classes)
        self.assertNotIn('other', classes)


class NetWorthTest(unittest.TestCase):
    def _fixture(self):
        tables = _accounts(initial='50000')
        tables['asset_valuation'] = [
            {'id': '1', 'user_id': '1', 'name': 'HB20 2022',
             'asset_type': 'vehicle', 'reference_date': '2026-01-01',
             'value_cents': '20000', 'source': 'fipe'},
        ]
        tables['loan_contracts'] = [
            {'id': '1', 'user_id': '1', 'account_id': '1', 'name': 'Empréstimo',
             'total_amount_cents': '30000', 'total_installments': '3',
             'start_date': '2026-01-01', 'type': 'personal_loan',
             'status': 'active'},
        ]
        tables['loan_installments'] = [
            {'id': '1', 'loan_id': '1', 'installment_number': '1',
             'due_date': '2026-02-01', 'total_amount_cents': '10000',
             'principal_amount_cents': '10000', 'interest_amount_cents': '0',
             'fees_amount_cents': '0', 'status': 'paid'},
            {'id': '2', 'loan_id': '1', 'installment_number': '2',
             'due_date': '2026-03-01', 'total_amount_cents': '10000',
             'principal_amount_cents': '10000', 'interest_amount_cents': '0',
             'fees_amount_cents': '0', 'status': 'paid'},
            {'id': '3', 'loan_id': '1', 'installment_number': '3',
             'due_date': '2026-04-01', 'total_amount_cents': '10000',
             'principal_amount_cents': '10000', 'interest_amount_cents': '0',
             'fees_amount_cents': '0', 'status': 'pending'},
        ]
        return tables

    def test_net_worth_equals_assets_minus_liabilities(self):
        repo = AnalyticsRepository(1, _conn(self._fixture()))
        out = repo.net_worth_summary('2026-01-31')
        # Ativos = 50000 (conta) + 20000 (veículo); passivos = 30000.
        self.assertEqual(out['total_assets_cents'], 70000)
        self.assertEqual(out['total_liabilities_cents'], 30000)
        self.assertEqual(out['net_worth_cents'], 40000)

    def test_evolution_is_position_not_sum_of_closings(self):
        """§12.4/§8.2 — cada fechamento é uma fotografia; não somar meses."""
        repo = AnalyticsRepository(1, _conn(self._fixture()))
        out = repo.net_worth_evolution('2026-01-01', '2026-04-30')
        liabilities = [p['liabilities_cents'] for p in out['series']]
        net = [p['net_worth_cents'] for p in out['series']]
        # Posição no fechamento: parcelas pagas deixam de ser obrigação.
        self.assertEqual(liabilities, [30000, 20000, 10000, 10000])
        self.assertEqual(net, [40000, 50000, 60000, 60000])

    def test_net_worth_variation_is_closing_difference(self):
        repo = AnalyticsRepository(1, _conn(self._fixture()))
        out = repo.net_worth_variation('2026-01-01', '2026-04-30')
        periods = {p['period']: p['variation_cents'] for p in out['series']}
        self.assertIsNone(periods['2026-01'])
        self.assertEqual(periods['2026-02'], 10000)
        self.assertEqual(periods['2026-03'], 10000)
        self.assertEqual(periods['2026-04'], 0)

    def test_liability_composition_no_double_count(self):
        repo = AnalyticsRepository(1, _conn(self._fixture()))
        comp = {c['class']: c['value_cents']
                for c in repo.liability_composition('2026-01-31')}
        self.assertEqual(comp['loans'], 30000)
        self.assertNotIn('cards', comp)
        self.assertNotIn('other', comp)


class EmergencyReserveTest(unittest.TestCase):
    def _fixture(self, reserve_flag='false', investment_initial='0'):
        tables = {
            'accounts': [
                {'id': '1', 'user_id': '1', 'name': 'Conta Corrente',
                 'type': 'checking', 'initial_balance_cents': '30000',
                 'currency': 'BRL',
                 'is_emergency_reserve': reserve_flag},
                {'id': '2', 'user_id': '1', 'name': 'CDB liquidez diária',
                 'type': 'investment', 'initial_balance_cents': investment_initial,
                 'currency': 'BRL', 'is_emergency_reserve': 'false'},
                # Cartão só hospeda as despesas de referência; não é ativo líquido.
                {'id': '3', 'user_id': '1', 'name': 'Cartão',
                 'type': 'credit_card', 'initial_balance_cents': '0',
                 'currency': 'BRL', 'is_emergency_reserve': 'false'},
            ],
            'categories': [
                {'id': '1', 'user_id': '1', 'name': 'Moradia', 'type': 'expense'},
                {'id': '2', 'user_id': '1', 'name': 'Entretenimento',
                 'type': 'expense'},
            ],
            'transactions': [],
        }
        # Três meses de despesa: essencial 10000/mês + discricionária 5000/mês.
        tx_id = 1
        for month in ('2026-01', '2026-02', '2026-03'):
            tables['transactions'].append({
                'id': str(tx_id), 'user_id': '1', 'date': f'{month}-05',
                'description': 'Aluguel', 'amount_cents': '10000',
                'type': 'expense', 'account_id': '3', 'category_id': '1',
                'status': 'confirmed'})
            tx_id += 1
            tables['transactions'].append({
                'id': str(tx_id), 'user_id': '1', 'date': f'{month}-20',
                'description': 'Cinema', 'amount_cents': '5000',
                'type': 'expense', 'account_id': '3', 'category_id': '2',
                'status': 'confirmed'})
            tx_id += 1
        return tables

    def test_eligible_liquid_assets_checking_cash_investment(self):
        repo = AnalyticsRepository(1, _conn(self._fixture(
            investment_initial='10000')))
        out = repo.emergency_reserve('2026-03-31', horizon_months=6)
        # checking 30000 + investment 10000 = 40000 (sem veículos/imóveis).
        self.assertEqual(out['liquid_assets_cents'], 40000)

    def test_designated_reserve_via_flag(self):
        repo = AnalyticsRepository(1, _conn(self._fixture(
            reserve_flag='true', investment_initial='10000')))
        out = repo.emergency_reserve('2026-03-31', horizon_months=6)
        self.assertEqual(out['designated_reserve_cents'], 30000)
        self.assertEqual(out['reserve_source'], 'designada')
        self.assertEqual(out['reserve_cents'], 30000)

    def test_reserve_falls_back_to_liquid_when_not_designated(self):
        repo = AnalyticsRepository(1, _conn(self._fixture(
            investment_initial='10000')))
        out = repo.emergency_reserve('2026-03-31', horizon_months=6)
        self.assertEqual(out['designated_reserve_cents'], 0)
        self.assertEqual(out['reserve_source'], 'liquida')
        self.assertEqual(out['reserve_cents'], 40000)

    def test_essential_vs_consumption_reference(self):
        repo = AnalyticsRepository(1, _conn(self._fixture()))
        out = repo.emergency_reserve('2026-03-31', horizon_months=6)
        refs = {r['base']: r for r in out['references']}
        self.assertEqual(refs['essential']['monthly_cents'], 10000)
        self.assertEqual(refs['consumption']['monthly_cents'], 15000)

    def test_reserve_in_months_and_horizon(self):
        repo = AnalyticsRepository(1, _conn(self._fixture()))
        out = repo.emergency_reserve('2026-03-31', horizon_months=6)
        refs = {r['base']: r for r in out['references']}
        # reserva 30000 / essencial 10000 = 3 meses; / consumo 15000 = 2 meses.
        self.assertEqual(refs['essential']['coverage_months'], 3.0)
        self.assertEqual(refs['consumption']['coverage_months'], 2.0)
        # Meta de 6 meses do consumo: 15000 * 6 = 90000; cobertura 30000/90000.
        self.assertEqual(refs['consumption']['target_cents'], 90000)
        self.assertAlmostEqual(refs['consumption']['coverage_percent'],
                               33.33, places=2)

    def test_zero_denominator_not_calculable(self):
        tables = {
            'accounts': [
                {'id': '1', 'user_id': '1', 'name': 'Conta Corrente',
                 'type': 'checking', 'initial_balance_cents': '0',
                 'currency': 'BRL', 'is_emergency_reserve': 'false'},
            ],
            'categories': [],
            'transactions': [],
        }
        repo = AnalyticsRepository(1, _conn(tables))
        out = repo.emergency_reserve('2026-03-31', horizon_months=6)
        for ref in out['references']:
            self.assertIsNone(ref['monthly_cents'])
            self.assertIsNone(ref['coverage_months'])
            self.assertIsNone(ref['target_cents'])
            self.assertIsNone(ref['coverage_percent'])


class TwoUserContractPhase6Test(unittest.TestCase):
    def test_no_cross_user_leak_in_net_worth_and_reserve(self):
        tables = {
            'accounts': [
                {'id': '1', 'user_id': '1', 'name': 'Conta A',
                 'type': 'checking', 'initial_balance_cents': '100000',
                 'currency': 'BRL', 'is_emergency_reserve': 'true'},
                {'id': '2', 'user_id': '2', 'name': 'Conta B',
                 'type': 'checking', 'initial_balance_cents': '900000',
                 'currency': 'BRL', 'is_emergency_reserve': 'true'},
            ],
            'asset_valuation': [
                {'id': '1', 'user_id': '1', 'name': 'Carro A',
                 'asset_type': 'vehicle', 'reference_date': '2026-01-01',
                 'value_cents': '10000', 'source': 'fipe'},
                {'id': '2', 'user_id': '2', 'name': 'Carro B',
                 'asset_type': 'vehicle', 'reference_date': '2026-01-01',
                 'value_cents': '90000', 'source': 'fipe'},
            ],
        }
        conn = _conn(tables)
        repo1 = AnalyticsRepository(1, conn)
        repo2 = AnalyticsRepository(2, conn)
        s1 = repo1.net_worth_summary('2026-01-31')
        s2 = repo2.net_worth_summary('2026-01-31')
        self.assertEqual(s1['total_assets_cents'], 110000)
        self.assertEqual(s2['total_assets_cents'], 990000)
        r1 = repo1.emergency_reserve('2026-01-31')
        r2 = repo2.emergency_reserve('2026-01-31')
        self.assertEqual(r1['liquid_assets_cents'], 100000)
        self.assertEqual(r2['liquid_assets_cents'], 900000)


if __name__ == '__main__':
    unittest.main()
