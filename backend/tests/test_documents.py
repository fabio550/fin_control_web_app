import io
import unittest
from unittest.mock import patch

import pikepdf
from fastapi.testclient import TestClient
from app.main import app
from app.extraction import DocumentError, ExtractedText, PasswordRequired, extract_document
from app.parsing import parse_candidates

SAMPLE = '''14 de Outubro de 2026 Saldo do dia: R$ 981,19
Compra no debito: "No pessoa ou estabelecimento MERCADO"       -R$ 64,00       R$ 1.095,69
Pix recebido: "PESSOA"                              R$ 195,16       R$ 1.290,85
15 de Outubro de 2026 Saldo do dia: R$ 858,00
Pix enviado: "TRANSPORTE"                           -R$ 10,80       R$ 858,00
'''


def minimal_pdf() -> bytes:
    """A single-page PDF whose page text is long enough to skip OCR."""
    content = 'BT /F1 12 Tf 50 750 Td (Invoice transaction 42,00 paid on 2026-11-10) Tj ET'
    objects = [
        '<< /Type /Catalog /Pages 2 0 R >>',
        '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
        '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] '
        '/Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>',
        '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
        f'<< /Length {len(content)} >>\nstream\n{content}\nendstream',
    ]
    pdf = '%PDF-1.4\n'
    offsets = [0]
    for index, obj in enumerate(objects):
        offsets.append(len(pdf))
        pdf += f'{index + 1} 0 obj\n{obj}\nendobj\n'
    xref = len(pdf)
    pdf += f'xref\n0 {len(objects) + 1}\n0000000000 65535 f \n'
    for offset in offsets[1:]:
        pdf += f'{offset:010d} 00000 n \n'
    pdf += (f'trailer\n<< /Size {len(objects) + 1} /Root 1 0 R >>\n'
            f'startxref\n{xref}\n%%EOF')
    return pdf.encode('ascii')


def encrypted_pdf(password: str) -> bytes:
    with pikepdf.open(io.BytesIO(minimal_pdf())) as pdf:
        buffer = io.BytesIO()
        pdf.save(buffer, encryption=pikepdf.Encryption(user=password, owner=password, R=6))
        return buffer.getvalue()


class ParserTests(unittest.TestCase):
    def test_grouped_date_statement_uses_transaction_amount_not_balance(self):
        rows, warnings = parse_candidates(SAMPLE, 'statement')
        self.assertEqual(len(rows), 3)
        self.assertEqual(rows[0]['cents'], 6400)
        self.assertEqual(rows[0]['type'], 'expense')
        self.assertEqual(rows[1]['type'], 'income')
        self.assertEqual(rows[2]['date'], '2026-10-15')
        self.assertTrue(warnings)

    def test_unknown_unsigned_direction_requires_review(self):
        rows, _ = parse_candidates('14/11/2026 Operação não identificada 25,00', 'statement')
        self.assertEqual(len(rows), 1)
        self.assertIsNotNone(rows[0]['error'])

    def test_balances_and_headers_never_become_transactions(self):
        rows, _ = parse_candidates('14/11/2026 Saldo anterior R$ 900,00\nSaldo do dia R$ 800,00\nTotal R$ 100,00', 'statement')
        self.assertEqual(rows, [])

    def test_receipt_total_and_date(self):
        rows, _ = parse_candidates('EMISSÃO 14/11/2026\nVALOR TOTAL R$ 52,90\nDINHEIRO 100,00\nTROCO 47,10', 'receipt')
        self.assertEqual(rows[0]['cents'], 5290)
        self.assertEqual(rows[0]['date'], '2026-11-14')
        self.assertEqual(rows[0]['type'], 'expense')

    def test_receipt_ambiguous_total_is_not_guessed(self):
        rows, warnings = parse_candidates('VALOR TOTAL R$ 20,00\nTOTAL R$ 30,00', 'receipt')
        self.assertEqual(rows, [])
        self.assertIn('total único', warnings[-1])

    def test_invalid_file_signature(self):
        with self.assertRaises(DocumentError):
            extract_document(b'not-a-document')

    def test_encrypted_pdf_requires_password_and_accepts_it(self):
        with self.assertRaises(PasswordRequired):
            extract_document(encrypted_pdf('123456'))
        with self.assertRaises(PasswordRequired):
            extract_document(encrypted_pdf('123456'), password='999999')
        result = extract_document(encrypted_pdf('123456'), password='123456')
        self.assertEqual(result.pages, 1)
        self.assertIn('42,00', result.text)


class EndpointTests(unittest.TestCase):
    def setUp(self):
        self.client = TestClient(app)

    def test_extraction_returns_review_candidates_and_provenance(self):
        with patch('app.main.extract_document', return_value=ExtractedText(SAMPLE, 1, 0)):
            result = self.client.post('/documents/extract', data={'kind': 'statement'},
                                      files={'file': ('test.pdf', b'%PDF-test', 'application/pdf')})
        self.assertEqual(result.status_code, 200)
        payload = result.json()
        self.assertEqual(len(payload['file_hash']), 64)
        self.assertEqual(len(payload['lines']), 3)
        self.assertEqual(payload['ocr_pages'], 0)

    def test_bad_file_is_specific(self):
        result = self.client.post('/documents/extract', files={'file': ('a.txt', b'invalid')})
        self.assertEqual(result.status_code, 422)
        self.assertIn('Formato inválido', result.json()['detail'])

    def test_cors_accepts_local_flutter_and_rejects_remote_origins(self):
        allowed = self.client.options('/documents/extract', headers={
            'Origin': 'http://localhost:43210', 'Access-Control-Request-Method': 'POST'})
        self.assertEqual(allowed.headers.get('access-control-allow-origin'), 'http://localhost:43210')
        denied = self.client.options('/documents/extract', headers={
            'Origin': 'https://untrusted.example', 'Access-Control-Request-Method': 'POST'})
        self.assertNotIn('access-control-allow-origin', denied.headers)

    def test_password_protected_pdf_reports_password_required(self):
        result = self.client.post('/documents/extract', data={'kind': 'invoice'},
                                  files={'file': ('fatura.pdf', encrypted_pdf('123456'), 'application/pdf')})
        self.assertEqual(result.status_code, 422)
        self.assertEqual(result.json()['code'], 'password_required')
        opened = self.client.post('/documents/extract', data={'kind': 'invoice', 'password': '123456'},
                                  files={'file': ('fatura.pdf', encrypted_pdf('123456'), 'application/pdf')})
        self.assertEqual(opened.status_code, 200)
        self.assertIn('42,00', opened.json()['text'])


if __name__ == '__main__':
    unittest.main()
