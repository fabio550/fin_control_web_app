"""Brazilian CSV and OFX statement parsers. All output requires user review."""
import csv
from datetime import datetime
from decimal import Decimal, InvalidOperation
from html import unescape
import io
import re
import unicodedata

from .extraction import DocumentError, MAX_TEXT

MAX_TABULAR_ROWS = 10_000


def _fold(value: str) -> str:
    value = unicodedata.normalize('NFKD', value).casefold()
    return ''.join(char for char in value if not unicodedata.combining(char))


def _header(value: str) -> str:
    return re.sub(r'[^a-z0-9]+', ' ', _fold(value)).strip()


def decode_text(data: bytes) -> str:
    for encoding in ('utf-8-sig', 'cp1252'):
        try:
            return data.decode(encoding)
        except UnicodeDecodeError:
            continue
    raise DocumentError('Não foi possível ler a codificação do arquivo. Use UTF-8 ou Windows-1252.')


def _date(value: str) -> str:
    value = value.strip()
    for pattern in ('%d/%m/%Y', '%Y-%m-%d', '%d-%m-%Y', '%d/%m/%Y %H:%M:%S'):
        try:
            return datetime.strptime(value, pattern).date().isoformat()
        except ValueError:
            pass
    return ''


def _amount(value: str) -> int | None:
    value = value.strip().replace('R$', '').replace('\xa0', '').replace(' ', '')
    negative = value.startswith('(') and value.endswith(')')
    if negative:
        value = value[1:-1]
    debit = value[-1:].upper() == 'D'
    credit = value[-1:].upper() == 'C'
    if debit or credit:
        value = value[:-1]
    if not re.fullmatch(r'[+-]?(?:\d{1,3}(?:\.\d{3})*,\d{1,2}|\d+,\d{1,2}|\d+(?:\.\d{1,2})?)', value):
        return None
    if ',' in value:
        value = value.replace('.', '').replace(',', '.')
    try:
        cents = int(Decimal(value) * 100)
    except InvalidOperation:
        return None
    return -abs(cents) if negative or debit else abs(cents) if credit else cents


def _installment(description: str) -> tuple[int, int] | None:
    match = re.search(r'(?i)(?:\bparc(?:ela)?\.?\s*|\s)(\d{1,2})\s*/\s*(\d{1,2})\s*$', description)
    if not match:
        return None
    number, total = map(int, match.groups())
    return (number, total) if 1 <= number <= total <= 60 else None


def _line(number: int, description: str, date: str, signed: int | None,
          kind: str, *, external_id: str = '', raw_text: str = '',
          forced_error: str = '') -> dict:
    description = ' '.join(description.split())
    error = forced_error or None
    if not error and not description:
        error = 'Descrição ausente'
    if not error and not date:
        error = 'Data inválida'
    if not error and not signed:
        error = 'Valor inválido'
    if not error and not kind:
        error = 'Confirme se é receita ou despesa.'
    row = {'line': number, 'description': description, 'date': date,
           'cents': abs(signed or 0), 'type': kind, 'error': error,
           'raw_text': raw_text or description}
    if external_id:
        row['external_id'] = external_id
    installment = _installment(description)
    if installment:
        row['installment_number'], row['installment_total'] = installment
    return row


def parse_csv(data: bytes, kind: str) -> tuple[str, list[dict], list[str]]:
    text = decode_text(data)
    first = next((line for line in text.splitlines() if line.strip()), '')
    delimiter = ';' if first.count(';') > first.count(',') else ','
    try:
        reader = csv.reader(io.StringIO(text, newline=''), delimiter=delimiter, strict=True)
        headers = next(reader, [])
        names = [_header(value) for value in headers]
        def column(*options: str) -> int:
            return next((index for index, name in enumerate(names) if name in options), -1)
        date_col = column('data', 'date', 'data lancamento', 'data transacao',
                          'data da transacao', 'data compra', 'data da compra',
                          'data do lancamento')
        desc_col = column('descricao', 'description', 'lancamento', 'historico',
                          'estabelecimento', 'nome', 'detalhes', 'memo')
        amount_col = column('valor', 'amount', 'valor r', 'valor rs',
                            'valor lancamento', 'valor da transacao', 'valor da compra')
        debit_col = column('debito', 'debitos', 'saida', 'saidas', 'valor debito')
        credit_col = column('credito', 'creditos', 'entrada', 'entradas', 'valor credito')
        type_col = column('tipo', 'type', 'natureza')
        id_col = column('id', 'external id', 'id transacao', 'identificador', 'fitid')
        if date_col < 0 or desc_col < 0 or (amount_col < 0 and (debit_col < 0 or credit_col < 0)):
            raise DocumentError('O CSV precisa de data, descrição e valor ou colunas de débito e crédito.')
        lines = []
        for number, row in enumerate(reader, 2):
            if not any(cell.strip() for cell in row):
                continue
            if len(lines) >= MAX_TABULAR_ROWS:
                raise DocumentError(
                    f'O arquivo tem mais de {MAX_TABULAR_ROWS} lançamentos. '
                    'Divida-o em arquivos menores.'
                )
            def cell(index: int) -> str:
                return row[index].strip() if 0 <= index < len(row) else ''
            date = _date(cell(date_col))
            forced_error = ''
            if amount_col >= 0:
                signed = _amount(cell(amount_col))
                raw_type = _header(cell(type_col))
                if raw_type in {'despesa', 'debito', 'saida', 'expense'}:
                    transaction_type = 'expense'
                elif raw_type in {'receita', 'credito', 'entrada', 'income'}:
                    transaction_type = 'income'
                elif raw_type:
                    transaction_type = ''
                else:
                    transaction_type = 'expense' if signed is not None and signed < 0 else \
                                       'expense' if kind == 'invoice' else 'income'
            else:
                debit, credit = cell(debit_col), cell(credit_col)
                if bool(debit) == bool(credit):
                    signed, transaction_type = None, ''
                    forced_error = 'Preencha somente débito ou crédito.'
                elif debit:
                    signed, transaction_type = _amount(debit), 'expense'
                else:
                    signed, transaction_type = _amount(credit), 'income'
            lines.append(_line(number, cell(desc_col), date, signed,
                               transaction_type, external_id=cell(id_col),
                               raw_text=cell(desc_col), forced_error=forced_error))
    except csv.Error as error:
        raise DocumentError('O CSV está malformado. Verifique separadores e aspas.') from error
    if not lines:
        raise DocumentError('Nenhuma movimentação CSV encontrada.')
    warnings = ['Confira os valores e a natureza dos lançamentos antes de confirmar.']
    if len(text) > MAX_TEXT:
        warnings.append('A prévia do texto foi abreviada; todos os lançamentos foram lidos.')
    return text[:MAX_TEXT], lines, warnings


def parse_ofx(data: bytes, kind: str = 'statement') -> tuple[str, list[dict], list[str]]:
    text = decode_text(data)
    blocks = list(re.finditer(r'<STMTTRN>(.*?)</STMTTRN>', text, re.I | re.S))
    if not blocks:
        raise DocumentError('Nenhuma movimentação OFX encontrada.')
    if len(blocks) > MAX_TABULAR_ROWS:
        raise DocumentError(
            f'O arquivo tem mais de {MAX_TABULAR_ROWS} lançamentos. '
            'Divida-o em arquivos menores.'
        )
    lines = []
    for number, block in enumerate(blocks, 1):
        def tag(name: str) -> str:
            match = re.search(rf'<{name}>\s*([^<\r\n]*)', block[1], re.I)
            return unescape(match[1].strip()) if match else ''
        posted = tag('DTPOSTED')
        date = _date(f'{posted[:4]}-{posted[4:6]}-{posted[6:8]}') if len(posted) >= 8 else ''
        amount = _amount(tag('TRNAMT'))
        name, memo = tag('NAME'), tag('MEMO')
        if name and memo and _fold(name) not in _fold(memo) and re.match(
                r'^(compra|pagamento|pix|ted|doc|debito|credito|transferencia)\b', _fold(memo)):
            description = f'{memo} {name}'
        else:
            description = memo or name
        bank_type = tag('TRNTYPE').upper()
        transfer = bank_type in {'XFER', 'TRANSFER'}
        transaction_type = '' if transfer else \
            'expense' if bank_type in {'DEBIT', 'PAYMENT', 'POS', 'ATM', 'FEE'} else \
            'income' if bank_type in {'CREDIT', 'DEP', 'INT', 'DIV', 'DIRECTDEP'} else \
            'expense' if amount is not None and amount < 0 else \
            'expense' if kind == 'invoice' else 'income'
        lines.append(_line(number, description, date, amount, transaction_type,
                           external_id=tag('FITID'),
                           raw_text=' | '.join(value for value in (name, memo) if value)))
    warnings = ['Confira transferências entre contas e pagamentos de fatura antes de confirmar.']
    if len(text) > MAX_TEXT:
        warnings.append('A prévia do texto foi abreviada; todos os lançamentos foram lidos.')
    return text[:MAX_TEXT], lines, warnings
