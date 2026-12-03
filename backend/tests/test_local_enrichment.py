import os
import unittest
from unittest.mock import patch

from app.enrichment import EnrichmentRequest, enrich


CATEGORIES = [
    {'id': '1', 'name': 'Transporte', 'type': 'expense'},
    {'id': '2', 'name': 'Uber e 99', 'parent_id': '1', 'type': 'expense'},
    {'id': '3', 'name': 'Trabalho por aplicativo', 'type': 'income'},
    {'id': '4', 'name': 'Uber', 'parent_id': '3', 'type': 'income'},
    {'id': '5', 'name': '99', 'parent_id': '3', 'type': 'income'},
    {'id': '6', 'name': 'Atividade física', 'type': 'expense'},
    {'id': '7', 'name': 'Academia', 'parent_id': '6', 'type': 'expense'},
    {'id': '8', 'name': 'Alimentação', 'type': 'expense'},
    {'id': '9', 'name': 'Mercado', 'parent_id': '8', 'type': 'expense'},
    {'id': '10', 'name': 'Moradia', 'type': 'expense'},
    {'id': '11', 'name': 'Limpeza doméstica', 'parent_id': '10', 'type': 'expense'},
]


class LocalEnrichmentTests(unittest.TestCase):
    def _enrich(self, lines, *, examples=None, counterparties=None):
        request = EnrichmentRequest.model_validate({
            'lines': lines, 'categories': CATEGORIES,
            'counterparties': counterparties or [],
        })
        with patch.dict(os.environ, {'DEEPSEEK_API_KEY': ''}), \
                patch('app.enrichment.catalog', return_value=[]), \
                patch('app.enrichment.examples', return_value=examples or []):
            return enrich(request)

    def test_local_rules_distinguish_income_expense_and_payment(self):
        result = self._enrich([
            {'line': 1, 'description': 'PIX RECEBIDO UBER', 'type': 'income'},
            {'line': 2, 'description': 'COMPRA NO CARTÃO DE CRÉDITO UBER', 'type': 'expense'},
            {'line': 3, 'description': 'MENSALIDADE ACADEMIA', 'type': 'expense'},
            {'line': 4, 'description': 'PIX ENVIADO JOÃO', 'type': 'expense'},
            {'line': 5, 'description': 'PIX RECEBIDO 99 APP', 'type': 'income'},
        ])
        rows = {row['line']: row for row in result['lines']}
        self.assertEqual(rows[1]['category_id'], '4')
        self.assertEqual(rows[1]['payment_method'], 'Pix')
        self.assertEqual(rows[2]['category_id'], '2')
        self.assertEqual(rows[2]['payment_method'], 'Cartão de crédito')
        self.assertEqual(rows[3]['category_id'], '7')
        self.assertEqual(rows[4]['category_id'], '')
        self.assertEqual(rows[5]['category_id'], '5')
        self.assertTrue(result['warnings'])

    def test_confirmed_example_takes_priority_over_generic_merchant_rule(self):
        result = self._enrich([{
            'line': 1, 'description': 'SUPERMERCADO CENTRAL', 'type': 'expense',
        }], examples=[{
            'source_description': 'SUPERMERCADO CENTRAL',
            'description': 'Produto de limpeza',
            'counterparty_name': 'Supermercado Central',
            'type': 'expense',
            'category_path': ['Moradia', 'Limpeza doméstica'],
        }])
        row = result['lines'][0]
        self.assertEqual(row['category_id'], '11')
        self.assertEqual(row['counterparty_name'], 'Supermercado Central')

    def test_known_pix_recipient_does_not_force_habitual_category(self):
        result = self._enrich([{
            'line': 1, 'description': 'PIX ENVIADO MARIA', 'type': 'expense',
        }], counterparties=[{
            'name': 'Maria', 'aliases': [], 'type': 'expense',
            'category_path': ['Alimentação', 'Mercado'],
        }])
        row = result['lines'][0]
        self.assertEqual(row['counterparty_name'], 'Maria')
        self.assertEqual(row['category_id'], '')

    def test_ai_outage_keeps_local_suggestion(self):
        request = EnrichmentRequest.model_validate({
            'lines': [{'line': 1, 'description': 'MENSALIDADE ACADEMIA', 'type': 'expense'}],
            'categories': CATEGORIES,
        })
        with patch.dict(os.environ, {'DEEPSEEK_API_KEY': 'test-key'}), \
                patch('app.enrichment.catalog', return_value=[]), \
                patch('app.enrichment.examples', return_value=[]), \
                patch('app.enrichment.urllib.request.urlopen', side_effect=OSError('offline')):
            result = enrich(request)
        self.assertEqual(result['lines'][0]['category_id'], '7')
        self.assertTrue(result['warnings'])


if __name__ == '__main__':
    unittest.main()
