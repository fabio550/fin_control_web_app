"""Read the fixed-column digital Prodesp demonstrativo, in integer centavos."""
from datetime import datetime
import re

from .extraction import DocumentError

MONEY = r'-?(?:\d{1,3}(?:\.\d{3})+|\d+),\d{2}'


def cents(value):
    if not re.fullmatch(MONEY, value):
        raise DocumentError('Valor monetário inválido na folha.')
    return int(value.replace('.', '').replace(',', ''))


def parse_payroll(text):
    lines = text.splitlines()

    def header(label):
        for index, line in enumerate(lines):
            if label in line:
                return index
        raise DocumentError(f'Campo ausente no demonstrativo: {label}.')

    def next_field(index, start, end):
        for line in lines[index + 1:index + 5]:
            field = line[start:end].strip()
            if field:
                return field
        raise DocumentError('Cabeçalho incompleto no demonstrativo.')

    title = header('DEMONSTRATIVO DE PAGAMENTO')
    head = header('Tipo da Folha')
    kind = next_field(head, 0, lines[head].index('Regime'))
    match = re.fullmatch(r'(.+?)\s*-\s*(0[1-9]|1[0-2])/(\d{4})', kind)
    if not match:
        raise DocumentError('Tipo ou competência da folha não reconhecido.')
    name, month, year = match.groups()
    employers = [line.strip() for line in lines[:title] if line.strip()
                 and 'http' not in line.lower() and 'DemPagto' not in line
                 and 'Org.Pessoal' not in line and not re.match(r'\d', line.strip())]
    if not employers:
        raise DocumentError('Órgão pagador ausente.')
    employee = header('Matrícula')
    registration = next_field(employee, lines[employee].index('Matrícula'),
                              lines[employee].index('Reg.Geral'))
    payment = re.search(r'\b\d{2}/\d{2}/\d{4}\b', '\n'.join(lines[title:title + 4]))
    if not payment:
        raise DocumentError('Data de pagamento ausente.')
    paid = datetime.strptime(payment[0], '%d/%m/%Y').date().isoformat()
    items = []
    columns = None
    totals = None
    for index, line in enumerate(lines):
        if 'Denominação' in line and 'Vencimentos' in line:
            columns = [line.index(label) for label in
                       ('Denominação', 'Nat.', 'Qtde', 'Unidade', 'Período', 'Vencimentos', 'Descontos')]
        elif 'Total Vencimentos' in line and 'Líquido a Receber' in line:
            if totals is not None:
                raise DocumentError('Selecione um demonstrativo por arquivo.')
            values = next((v for v in lines[index+1:index+5] if v.strip()), '')
            totals = [cents(x.strip()) for x in (
                values[line.index('Total Vencimentos'):line.index('Total Descontos')],
                values[line.index('Total Descontos'):line.index('Líquido a Receber')],
                values[line.index('Líquido a Receber'):])]
            columns = None
        elif columns and line.strip():
            code = line[:columns[0]].strip()
            if not re.fullmatch(r'\d+\.\d+', code):
                if re.match(r'^\s*\d+\.\d+', line):
                    raise DocumentError('Código de rubrica fora da coluna esperada.')
                continue
            fields = [line[start:end].strip() for start, end in zip(columns, [*columns[1:], None])]
            label, nature, quantity, unit, period, earnings, deductions = fields
            if not label or bool(earnings) == bool(deductions):
                raise DocumentError(f'Colunas ambíguas na rubrica {code}.')
            items.append(dict(code=code, label=label, nature=nature, quantity=quantity,
                              unit=unit, period=' '.join(period.split()), side='income' if earnings else 'expense',
                              amount=cents(earnings or deductions)))
    gross, discounts = [sum(i['amount'] for i in items if i['side'] == side) for side in ('income', 'expense')]
    if not items or totals != [gross, discounts, gross - discounts]:
        raise DocumentError('As rubricas não conferem com os totais impressos. Confira o PDF original.')
    return dict(employer=employers[0], registration=registration, kind=name.strip(),
                month=f'{year}-{month}', pay_date=paid, gross=gross, discounts=discounts,
                net=gross-discounts, items=items)
