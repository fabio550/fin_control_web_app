import unittest

from fastapi.testclient import TestClient

from app.main import app
from app.parsing import invoice_sheet, parse_candidates
from app.tabular import parse_csv, parse_ofx


class TabularParserTests(unittest.TestCase):
    def test_brazilian_csv_with_debit_credit_and_windows_encoding(self):
        data = ('Data Lançamento;Histórico;Débito;Crédito;ID Transação\n'
                '14/11/2026;Farmácia São João;25,90;;a-1\n'
                '15/11/2026;Salário;;5.000,00;a-2\n').encode('cp1252')
        text, rows, _ = parse_csv(data, 'statement')
        self.assertIn('Farmácia', text)
        self.assertEqual([(row['type'], row['cents']) for row in rows],
                         [('expense', 2590), ('income', 500000)])
        self.assertEqual(rows[0]['external_id'], 'a-1')

    def test_invoice_csv_positive_charge_and_installment(self):
        data = 'Data,Estabelecimento,Valor\n14/11/2026,LOJA 03/12,"42,00"\n'.encode()
        _, rows, _ = parse_csv(data, 'invoice')
        self.assertEqual(rows[0]['type'], 'expense')
        self.assertEqual((rows[0]['installment_number'], rows[0]['installment_total']), (3, 12))

    def test_ofx_uses_name_with_generic_memo_and_preserves_fitid(self):
        data = (b'<OFX><STMTTRN><TRNTYPE>DEBIT\n<DTPOSTED>20261114120000[-3:BRT]\n'
                b'<TRNAMT>-25.90\n<FITID>bank-1\n<NAME>UBER\n<MEMO>COMPRA NO DEBITO\n'
                b'</STMTTRN><STMTTRN><TRNTYPE>XFER\n<DTPOSTED>20261115\n'
                b'<TRNAMT>100\n<NAME>TRANSFERENCIA\n</STMTTRN></OFX>')
        _, rows, _ = parse_ofx(data)
        self.assertIn('UBER', rows[0]['description'])
        self.assertEqual(rows[0]['external_id'], 'bank-1')
        self.assertEqual(rows[0]['cents'], 2590)
        self.assertEqual(rows[1]['error'], 'Confirme se é receita ou despesa.')

    def test_invoice_pdf_infers_year_from_due_date(self):
        rows, _ = parse_candidates('Vencimento 15/01/2027\n'
                                    '20/12 LOJA 03/12 42,00\n', 'invoice')
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0]['date'], '2026-12-20')
        self.assertEqual(rows[0]['type'], 'expense')
        self.assertEqual(rows[0]['installment_number'], 3)

    def test_invoice_pdf_abbreviated_month_dates_and_payment(self):
        rows, _ = parse_candidates(
            'Vencimento:\n10/11/2026\n'
            '08 out   MERCADOLIVRE*MERCADOL - Parcela 1/12   13,81\n'
            '03 nov   Encargos   20,09\n'
            '08 out   Inclusao de Pagamento   242,29\n', 'invoice')
        self.assertEqual(len(rows), 3)
        self.assertEqual(rows[0]['date'], '2026-10-08')
        self.assertEqual(rows[0]['type'], 'expense')
        self.assertEqual((rows[0]['installment_number'], rows[0]['installment_total']), (1, 12))
        self.assertEqual(rows[1]['date'], '2026-11-03')
        self.assertEqual(rows[1]['type'], 'expense')
        self.assertEqual(rows[2]['type'], 'income')
        self.assertEqual(rows[2]['cents'], 24229)

    def test_invoice_sheet_extracts_header_and_items(self):
        header, rows, _ = invoice_sheet(
            'Olá! Sua fatura com vencimento em Novembro chegou no valor de R$ 207,39.\n'
            'Data do vencimento: 10 de Novembro\n'
            'Vencimento:\n10/11/2026\n'
            'Cartão C6\n'
            'Compras feitas até o fechamento desta fatura em 03/11/26.\n'
            '08 out   MERCADOLIVRE*MERCADOL - Parcela 1/12   13,81\n'
            '03 nov   Encargos   20,09\n')
        self.assertEqual(header['reference_month'], '2026-11')
        self.assertEqual(header['due_date'], '2026-11-10')
        self.assertEqual(header['closing_date'], '2026-11-03')
        self.assertEqual(header['total_cents'], 20739)
        self.assertEqual(header['card'], 'C6')
        self.assertEqual(len(rows), 2)

    def test_endpoint_routes_csv_to_backend_parser(self):
        result = TestClient(app).post('/documents/extract', data={'kind': 'statement'},
            files={'file': ('extrato.csv', b'Data;Descricao;Valor\n14/11/2026;Compra;-10,00\n', 'text/csv')})
        self.assertEqual(result.status_code, 200)
        payload = result.json()
        self.assertEqual(payload['pages'], 0)
        self.assertEqual(payload['lines'][0]['cents'], 1000)
        self.assertEqual(len(payload['file_hash']), 64)


if __name__ == '__main__':
    unittest.main()
