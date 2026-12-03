import json
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest import TestCase
from unittest.mock import patch

from fastapi.testclient import TestClient
from app import database
from app.extraction import DocumentError, ExtractedText
from app.main import app
from app.payroll_parser import parse_payroll


def payslip():
    layout = '{:<10}{:<30}{:<6}{:<8}{:<9}{:<25}{:<15}{}'
    return '\n'.join([
        'Órgão de teste', 'DEMONSTRATIVO DE PAGAMENTO   Pagto', '04/09/2026',
        'Nome              Matrícula/DC      Reg.Geral/DC',
        'Pessoa de teste   123 / 01          999',
        'Tipo da Folha                Regime', 'FOLHA NORMAL -08/2026        Local',
        layout.format('Código', 'Denominação','Nat.', 'Qtde','Unidade','Período','Vencimentos','Descontos'),
        layout.format('001.001','SALÁRIO','N','','VALOR','08/2026','1.500,00',''),
        layout.format('002.001','DESCONTO','N','2','DIAS','01/07/2026 02/07/2026','','100,00'),
        '{:<22}{:<22}{}'.format('Total Vencimentos','Total Descontos','Líquido a Receber'),
        '{:<22}{:<22}{}'.format('1.500,00','100,00','1.400,00'),
    ])


class PayrollTest(TestCase):
    def setUp(self):
        root = self.enterContext(TemporaryDirectory())
        self.enterContext(patch.object(database, 'DB', Path(root)/'finance.sqlite3'))
        self.enterContext(patch('app.payroll.extract_document',return_value=ExtractedText(payslip(),1,0)))
        self.client = self.enterContext(TestClient(app))
        self.review = {'account_id':'1','seen':[], 'items':[{},{}]}
        with database.connect() as db:
            for table,row in [('accounts',{'id':'1','type':'checking'}),('transactions',{
                'id':'4','type':'income','amount_cents':'140000','account_id':'1'})]:
                db.execute('INSERT INTO records VALUES(?,?,?)',(table,row['id'],json.dumps(row)))

    def post(self, name, data=b'%PDF-one'):
        return self.client.post('/payroll/'+name,files={'file':('demo.pdf',data,'application/pdf')},
                                data={'review':json.dumps(self.review)})

    def test_totals_and_period(self):
        result = parse_payroll(payslip())
        self.assertEqual(result['net'],140000)
        self.assertEqual(result['items'][1]['period'],'01/07/2026 02/07/2026')
        with self.assertRaises(DocumentError):
            parse_payroll(payslip().replace('1.400,00','1.399,00'))

    def test_archive_revision_and_credit(self):
        self.assertEqual(self.post('preview').status_code,200)
        self.assertEqual(self.client.get('/payroll').json()['sheets'],[])
        first = self.post('confirm').json()['id']
        self.assertTrue(self.post('confirm').json()['duplicate'])
        self.assertEqual(self.post('preview').status_code,409)
        self.assertEqual(self.client.get(f'/payroll/{first}/pdf').content,b'%PDF-one')
        def link(id,version=0):
            return self.client.put(f'/payroll/{id}/credit',json={
                'account_id':'1','credit_id':'4','version':version})
        self.assertEqual(link(first).status_code,200)
        self.assertEqual(link(first).status_code,409)
        self.assertEqual(self.post('confirm',b'%PDF-two').status_code,409)
        self.review['seen']=[first]
        second=self.post('confirm',b'%PDF-two').json()['id']
        self.assertEqual(link(second).status_code,409)
        self.review.update(seen=[first,second],replace=first)
        third=self.post('confirm',b'%PDF-three').json()['id']
        self.assertEqual(link(third).status_code,200)
        history=self.client.get('/payroll').json()['sheets']
        self.assertEqual(len(history),3)
        self.assertEqual(history[-1]['replaced_by'],third)
        self.assertEqual(self.client.get('/payroll/credits').json()['links'],{'4':third})
        self.assertEqual(self.client.put(f'/payroll/{third}/items/0',json={
            'alias':'Salário fixo','version':1}).status_code,200)
        self.assertEqual(self.post('preview',b'%PDF-four').json()['items'][0]['alias'],'Salário fixo')

    def test_rollback(self):
        self.review['items'][1]={'loan_id':'missing'}
        self.assertEqual(self.post('confirm').status_code,422)
        self.assertEqual(self.client.get('/payroll').json()['sheets'],[])
        self.assertEqual(self.post('preview').status_code,200)
