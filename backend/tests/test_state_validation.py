import unittest

from fastapi.testclient import TestClient

from app.main import app


def payload(tables):
    return {'revision': 0, 'next_ids': {t: 2 for t in tables}, 'tables': tables}


def change_payload(changes):
    return {'revision': 0,
            'next_ids': {c['table']: 2 for c in changes},
            'changes': changes}


class StateValidationTests(unittest.TestCase):
    def setUp(self):
        self.client = TestClient(app)

    def test_rejects_non_integer_amount_cents(self):
        response = self.client.put('/finance/state', json=payload({
            'transactions': [
                {'id': '1', 'date': '2026-11-14', 'amount_cents': 'abc',
                 'type': 'expense'},
            ],
        }))
        self.assertEqual(response.status_code, 422)

    def test_rejects_non_iso_date(self):
        response = self.client.put('/finance/state', json=payload({
            'transactions': [
                {'id': '1', 'date': '14/11/2026', 'amount_cents': '1000',
                 'type': 'expense'},
            ],
        }))
        self.assertEqual(response.status_code, 422)

    def test_rejects_invalid_boolean(self):
        response = self.client.put('/finance/state', json=payload({
            'accounts': [
                {'id': '1', 'name': 'Conta', 'type': 'checking',
                 'is_archived': 'sim'},
            ],
        }))
        self.assertEqual(response.status_code, 422)

    def test_accepts_valid_records(self):
        # Válido; a validação passa antes de qualquer escrita no banco.
        response = self.client.put('/finance/state', json=payload({
            'accounts': [
                {'id': '1', 'name': 'Conta', 'type': 'checking',
                 'is_archived': 'false'},
            ],
        }))
        self.assertIn(response.status_code, (200, 409))

    def test_incremental_accepts_valid_change(self):
        response = self.client.put('/finance/state', json=change_payload([
            {'table': 'accounts', 'id': '1', 'record': {
                'name': 'Conta', 'type': 'checking', 'is_archived': 'false'}},
        ]))
        self.assertIn(response.status_code, (200, 409))

    def test_incremental_rejects_invalid_value(self):
        response = self.client.put('/finance/state', json=change_payload([
            {'table': 'transactions', 'id': '1', 'record': {
                'date': '2026-11-14', 'amount_cents': 'abc', 'type': 'expense'}},
        ]))
        self.assertEqual(response.status_code, 422)

    def test_incremental_rejects_unknown_table(self):
        response = self.client.put('/finance/state', json=change_payload([
            {'table': 'nao_existe', 'id': '1', 'record': {'name': 'X'}},
        ]))
        self.assertEqual(response.status_code, 422)

    def test_incremental_rejects_duplicate_identifier(self):
        response = self.client.put('/finance/state', json=change_payload([
            {'table': 'accounts', 'id': '1', 'record': {'name': 'A'}},
            {'table': 'accounts', 'id': '1', 'record': {'name': 'B'}},
        ]))
        self.assertEqual(response.status_code, 422)

    def test_requires_exactly_one_of_tables_or_changes(self):
        for body in (
            {'revision': 0, 'next_ids': {}},
            {'revision': 0, 'next_ids': {}, 'tables': {}, 'changes': []},
        ):
            response = self.client.put('/finance/state', json=body)
            self.assertEqual(response.status_code, 422)

    def test_rejects_id_at_or_above_next_id(self):
        # O id deve ser estritamente menor que o próximo id da tabela.
        response = self.client.put('/finance/state', json={
            'revision': 0, 'next_ids': {'accounts': 1},
            'tables': {'accounts': [{'id': '1', 'name': 'Conta'}]},
        })
        self.assertEqual(response.status_code, 422)

    def test_rejects_unknown_table_in_next_ids(self):
        response = self.client.put('/finance/state', json={
            'revision': 0, 'next_ids': {'nao_existe': 2},
            'tables': {},
        })
        self.assertEqual(response.status_code, 422)

    def test_accepts_per_table_ids_reusing_same_value(self):
        # IDs podem repetir entre tabelas (chave composta no backend).
        response = self.client.put('/finance/state', json={
            'revision': 0,
            'next_ids': {'accounts': 2, 'categories': 2},
            'tables': {
                'accounts': [{'id': '1', 'name': 'Conta'}],
                'categories': [{'id': '1', 'name': 'Categoria'}],
            },
        })
        self.assertIn(response.status_code, (200, 409))


if __name__ == '__main__':
    unittest.main()
