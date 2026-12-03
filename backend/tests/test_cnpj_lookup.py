import io
import json
import os
import unittest
from unittest.mock import patch

from app.cnpj_lookup import cnpjs_in, lookup_cnpj, valid_cnpj
from app.enrichment import EnrichmentRequest, enrich


CNPJ = '19131243000197'


class CnpjLookupTests(unittest.TestCase):
    def test_numeric_and_alphanumeric_check_digits(self):
        self.assertTrue(valid_cnpj(CNPJ))
        self.assertTrue(valid_cnpj('12.ABC.345/01DE-35'))
        self.assertFalse(valid_cnpj('19.131.243/0001-98'))
        self.assertEqual(cnpjs_in('Pix para 19.131.243/0001-97'), [CNPJ])
        self.assertEqual(cnpjs_in('CNPJ 12ABC34501DE35'), ['12ABC34501DE35'])
        self.assertEqual(cnpjs_in('protocolo 19131243000197'), [])

    def test_provider_receives_only_cnpj(self):
        response = io.BytesIO(json.dumps({
            'cnpj': CNPJ,
            'nome_fantasia': 'REDE PELO CONHECIMENTO LIVRE',
            'razao_social': 'OPEN KNOWLEDGE BRASIL',
            'cnae_fiscal_descricao': 'Atividades de associações',
        }).encode())
        with patch('app.cnpj_lookup.urllib.request.urlopen', return_value=response) as open_url:
            company = lookup_cnpj(CNPJ)
        request = open_url.call_args.args[0]
        self.assertEqual(request.full_url, f'https://brasilapi.com.br/api/cnpj/v1/{CNPJ}')
        self.assertIsNone(request.data)
        self.assertEqual(company['name'], 'Rede Pelo Conhecimento Livre')
        self.assertEqual(company['activity'], 'Atividades de associações')

    def _run(self, *, enabled, description='PIX ENVIADO CNPJ 19.131.243/0001-97',
             examples=None, counterparties=None, context=''):
        payload = {
            'lines': [{'line': 1, 'description': description, 'type': 'expense'}],
            'context': context,
            'counterparties': counterparties or [],
        }
        if enabled is not None:
            payload['lookup_cnpj'] = enabled
        request = EnrichmentRequest.model_validate(payload)
        with patch.dict(os.environ, {'DEEPSEEK_API_KEY': ''}), \
                patch('app.enrichment.catalog', return_value=[]), \
                patch('app.enrichment.examples', return_value=examples or []), \
                patch('app.enrichment.lookup_cnpj', return_value={
                    'name': 'Rede Pelo Conhecimento Livre',
                    'activity': 'Atividades de associações',
                }) as lookup:
            result = enrich(request)
        return result, lookup

    def test_automatic_lookup_uses_only_explicit_cnpj_and_never_infers_category(self):
        off, off_lookup = self._run(enabled=False)
        off_lookup.assert_not_called()
        self.assertEqual(off['lines'][0]['counterparty_name'], '')

        on, on_lookup = self._run(enabled=None)
        on_lookup.assert_called_once_with(CNPJ)
        self.assertEqual(on['lines'][0]['counterparty_name'], 'Rede Pelo Conhecimento Livre')
        self.assertEqual(on['lines'][0]['description'], 'Rede Pelo Conhecimento Livre')
        self.assertEqual(on['lines'][0]['category_id'], '')
        self.assertEqual(on['lines'][0]['payment_method'], 'Pix')

    def test_confirmed_name_prevents_external_lookup(self):
        result, lookup = self._run(enabled=True, examples=[{
            'source_description': 'PIX ENVIADO CNPJ 19.131.243/0001-97',
            'description': 'Pagamento confirmado',
            'counterparty_name': 'Meu fornecedor',
            'type': 'expense', 'category_path': [],
        }])
        lookup.assert_not_called()
        self.assertEqual(result['lines'][0]['counterparty_name'], 'Meu fornecedor')

    def test_receipt_context_with_one_cnpj_can_identify_issuer(self):
        result, lookup = self._run(enabled=True, description='Compra — nota fiscal',
                                   context='CNPJ: 19.131.243/0001-97')
        lookup.assert_called_once_with(CNPJ)
        self.assertEqual(result['lines'][0]['counterparty_name'], 'Rede Pelo Conhecimento Livre')

    def test_confirmed_cnpj_alias_is_reused_without_network(self):
        result, lookup = self._run(enabled=True,
            counterparties=[{'name': 'Fornecedor Corrigido', 'aliases': [CNPJ],
                             'type': 'expense', 'category_path': []}])
        lookup.assert_not_called()
        self.assertEqual(result['lines'][0]['counterparty_name'], 'Fornecedor Corrigido')

    def test_lookup_failure_keeps_manual_review_available(self):
        request = EnrichmentRequest.model_validate({
            'lines': [{'line': 1, 'description': 'CNPJ 19.131.243/0001-97',
                       'type': 'expense'}],
            'lookup_cnpj': True,
        })
        with patch.dict(os.environ, {'DEEPSEEK_API_KEY': ''}), \
                patch('app.enrichment.catalog', return_value=[]), \
                patch('app.enrichment.examples', return_value=[]), \
                patch('app.enrichment.lookup_cnpj', side_effect=OSError('offline')):
            result = enrich(request)
        self.assertEqual(result['lines'][0]['counterparty_name'], '')
        self.assertTrue(any('CNPJ indisponível' in warning for warning in result['warnings']))


if __name__ == '__main__':
    unittest.main()
