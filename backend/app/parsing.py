"""Conservative, deterministic candidates for explicit human review; no AI."""
from datetime import date
from decimal import Decimal
import re
import unicodedata

from .tabular import _installment

MONTHS = {'janeiro': 1, 'fevereiro': 2, 'marco': 3, 'abril': 4, 'maio': 5,
          'junho': 6, 'julho': 7, 'agosto': 8, 'setembro': 9, 'outubro': 10,
          'novembro': 11, 'dezembro': 12}
MONTHS_ABBR = {'jan': 1, 'fev': 2, 'mar': 3, 'abr': 4, 'mai': 5, 'jun': 6,
               'jul': 7, 'ago': 8, 'set': 9, 'out': 10, 'nov': 11, 'dez': 12}
MONEY = re.compile(r'(?P<sign>[-−+]?)\s*(?:R\$\s*)?(?P<number>\d{1,3}(?:\.\d{3})*,\d{2}|\d+,\d{2})(?:\s*(?P<direction>[DC])\b)?')
LONG_DATE = re.compile(r'(\d{1,2})\s+de\s+(\w+)\s+de\s+(\d{4})', re.I)
SHORT_DATE = re.compile(r'\b(\d{2})/(\d{2})/(\d{4})\b')


def normalized(value: str) -> str:
    return ''.join(c for c in unicodedata.normalize('NFD', value.lower()) if unicodedata.category(c) != 'Mn')


def _date(day: str, month: str | int, year: str) -> str | None:
    try:
        return date(int(year), int(month), int(day)).isoformat()
    except ValueError:
        return None


def _cents(value: str) -> int:
    return int(Decimal(value.replace('.', '').replace(',', '.')) * 100)


def parse_candidates(text: str, kind: str) -> tuple[list[dict], list[str]]:
    if kind == 'receipt':
        return _receipt(text)
    if kind == 'invoice':
        return _invoice(text)
    result = []
    current_date = None
    for number, raw in enumerate(text.splitlines(), 1):
        line = raw.strip()
        lower = normalized(line)
        long_date = LONG_DATE.search(lower)
        if long_date:
            month = MONTHS.get(long_date[2])
            current_date = _date(long_date[1], month, long_date[3]) if month else None
            # Day headers and their balances are never transactions.
            continue
        date_match = SHORT_DATE.match(line)
        transaction_text = line
        if date_match:
            current_date = _date(*date_match.groups())
            transaction_text = line[date_match.end():].strip()
        if not current_date or not transaction_text:
            continue
        if re.match(r'^(saldo|total|valor total|limite|resumo|fale com|ouvidoria|sac|cnpj|cpf|agencia|conta\b|periodo)', normalized(transaction_text)):
            continue
        amounts = list(MONEY.finditer(transaction_text))
        if not amounts:
            continue
        amount = amounts[0]
        description = transaction_text[:amount.start()].strip(' \t:')
        if len(description) < 3:
            continue
        # Require a dated row, an explicit known bank operation, or a statement
        # row with amount + balance. Unknown layouts remain available as raw text.
        known_operation = re.match(r'^(compra|pix|ted|doc\b|pagamento|saque|deposito|transferencia|tarifa|rendimento|resgate|debito|credito)', normalized(description))
        if not date_match and not known_operation and len(amounts) < 2:
            continue
        direction = amount['direction']
        signed = amount['sign'] in {'-', '−'}
        desc = normalized(description)
        type_ = 'expense' if signed or direction == 'D' else 'income' if direction == 'C' or 'recebido' in desc else ''
        if not type_ and known_operation:
            if re.match(r'^(compra|pagamento|saque|tarifa|debito|pix enviado)', desc):
                type_ = 'expense'
            elif re.match(r'^(deposito|rendimento|credito|pix recebido)', desc):
                type_ = 'income'
        record = {'line': number, 'description': description, 'date': current_date,
                       'cents': _cents(amount['number']), 'type': type_,
                       'error': None if type_ else 'Confirme se é receita ou despesa.',
                       'raw_text': raw.strip()}
        installment = _installment(description)
        if installment:
            record['installment_number'], record['installment_total'] = installment
        result.append(record)
    warnings = ['Confira datas, valores e descrições. OCR não determina categorias ou identifica transferências entre suas contas.']
    if not result:
        warnings.append('O texto foi lido, mas o layout não foi reconhecido. Adicione os lançamentos usando o texto extraído como referência.')
    return result, warnings


INVOICE_SLASH_DATE = re.compile(r'^(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?\s+(.+?)\s+([-−]?\d{1,3}(?:\.\d{3})*,\d{2})$')
INVOICE_MONTH_DATE = re.compile(r'^(\d{1,2})\s+(jan|fev|mar|abr|mai|jun|jul|ago|set|out|nov|dez)\.?\s+(.+?)\s+([-−]?\d{1,3}(?:\.\d{3})*,\d{2})$', re.I)
INVOICE_CREDIT = re.compile(r'^(pagamento|inclusao\s+de\s+pagamento|credito|estorno|ressarcimento|reembolso|devolucao|antecipacao)')


def _invoice_period(text: str) -> tuple[int | None, int | None]:
    match = re.search(r'(?im)^\s*vencimento\s*:?\s*(\d{2})/(\d{2})/(\d{4})', text)
    if match:
        return int(match[2]), int(match[3])
    match = re.search(r'(?im)^\s*vencimento\s*:?\s*\n\s*(\d{2})/(\d{2})/(\d{4})', text)
    if match:
        return int(match[2]), int(match[3])
    match = SHORT_DATE.search(text)
    if match:
        return int(match[2]), int(match[3])
    norm = normalized(text)
    match = re.search(r'fatura\s+(?:de|referente\s+a)\s+(\w+)\s+de\s+(\d{4})', norm)
    if match and match[1] in MONTHS:
        return MONTHS[match[1]], int(match[2])
    match = re.search(r'(?:vencimento|fatura)\b[^\n]{0,40}?\b(janeiro|fevereiro|marco|abril|maio|junho|julho|agosto|setembro|outubro|novembro|dezembro)\b', norm)
    if match and match[1] in MONTHS:
        return MONTHS[match[1]], date.today().year
    return None, None


def _invoice(text: str) -> tuple[list[dict], list[str]]:
    invoice_month, invoice_year = _invoice_period(text)
    result = []
    for number, raw in enumerate(text.splitlines(), 1):
        line = raw.strip()
        if not line:
            continue
        slash = INVOICE_SLASH_DATE.match(line)
        month_date = INVOICE_MONTH_DATE.match(line) if slash is None else None
        if slash is None and month_date is None:
            continue
        if slash is not None:
            day, month = int(slash[1]), int(slash[2])
            year = int(slash[3]) + (2000 if int(slash[3]) < 100 else 0) if slash[3] else None
            description = slash[4]
            amount_text = slash[5]
        else:
            day, month = int(month_date[1]), MONTHS_ABBR[month_date[2].lower()]
            year = None
            description = month_date[3]
            amount_text = month_date[4]
        if year is None and invoice_year is not None:
            year = invoice_year - (1 if invoice_month and month > invoice_month else 0)
        date_str = _date(str(day), month, str(year)) if year is not None else None
        cents = abs(_cents(amount_text.replace('−', '-')))
        type_ = 'income' if INVOICE_CREDIT.match(normalized(description)) else 'expense'
        record = {'line': number, 'description': ' '.join(description.split()),
                  'date': date_str or '', 'cents': cents, 'type': type_,
                  'error': None if date_str else 'Confirme a data.',
                  'raw_text': raw.strip()}
        installment = _installment(description)
        if installment:
            record['installment_number'], record['installment_total'] = installment
        result.append(record)
    warnings = ['Confira datas, valores e descrições. Pagamentos e encargos da fatura também aparecem na lista e podem ser excluídos.']
    if not result:
        warnings.append('O texto foi lido, mas o layout não foi reconhecido. Adicione os lançamentos usando o texto extraído como referência.')
    return result, warnings


def _invoice_due_date(text: str, year: int | None) -> str:
    for pattern in (
        r'(?im)^\s*vencimento\s*:?\s*(\d{1,2})/(\d{1,2})/(\d{4})',
        r'(?im)^\s*vencimento\s*:?\s*\n\s*(\d{1,2})/(\d{1,2})/(\d{4})',
    ):
        match = re.search(pattern, text)
        if match:
            return _date(match[1], match[2], match[3]) or ''
    match = re.search(r'(?i)(?:data\s+do\s+)?vencimento[^\n]{0,20}?(\d{1,2})\s+de\s+(\w+)', normalized(text))
    if match and match[2] in MONTHS and year:
        return _date(match[1], MONTHS[match[2]], str(year)) or ''
    return ''


def _invoice_closing_date(text: str) -> str:
    match = re.search(r'(?i)fechamento[^\n]{0,40}?(\d{1,2})/(\d{1,2})/(\d{2,4})', text)
    if match:
        year = int(match[3]) + (2000 if int(match[3]) < 100 else 0)
        return _date(match[1], match[2], str(year)) or ''
    return ''


def _invoice_total(text: str) -> int:
    for pattern in (
        r'(?is)valor\s+da\s+fatura\s*:?\s*(?:R\$\s*)?(\d{1,3}(?:\.\d{3})*,\d{2})',
        r'(?is)total\s+a\s+pagar\s*(?:R\$\s*)?(\d{1,3}(?:\.\d{3})*,\d{2})',
        r'(?is)chegou\s+no\s+valor\s+de\s*(?:R\$\s*)?(\d{1,3}(?:\.\d{3})*,\d{2})',
    ):
        match = re.search(pattern, text)
        if match:
            return abs(_cents(match[1]))
    return 0


def _invoice_card(text: str) -> str:
    match = re.search(r'(?i)\bcart[ãa]o\s+([A-Za-zÀ-ÿ][A-Za-zÀ-ÿ0-9]{1,20})', text)
    return match[1].strip() if match else ''


def invoice_sheet(text: str) -> tuple[dict, list[dict], list[str]]:
    """Cabeçalho da fatura + lançamentos, para importação automática."""
    month, year = _invoice_period(text)
    header = {
        'reference_month': f'{year}-{month:02d}' if month and year else '',
        'due_date': _invoice_due_date(text, year),
        'closing_date': _invoice_closing_date(text),
        'total_cents': _invoice_total(text),
        'card': _invoice_card(text),
    }
    items, warnings = _invoice(text)
    return header, items, warnings


def _receipt(text: str) -> tuple[list[dict], list[str]]:
    found_date = None
    for match in SHORT_DATE.finditer(text):
        found_date = _date(*match.groups())
        if found_date:
            break
    totals = []
    # Avoid treating cash tendered or change as the purchase total.
    for number, line in enumerate(text.splitlines(), 1):
        if re.search(r'\b(valor\s+(?:total|a\s+pagar)|total\s+a\s+pagar|total\s+r\$)', normalized(line)):
            matches = list(MONEY.finditer(line))
            if matches:
                totals.append((number, line, _cents(matches[-1]['number'])))
    warnings = ['Confira o total e a data da nota. Os itens da compra ainda precisam ser conferidos e cadastrados separadamente.']
    unique = {amount for _, _, amount in totals}
    if len(unique) != 1:
        return [], warnings + ['Não foi possível identificar um total único com segurança. Adicione uma movimentação com base no texto extraído.']
    number, raw, amount = totals[-1]
    return [{'line': number, 'description': 'Compra — nota fiscal', 'date': found_date or '',
             'cents': amount, 'type': 'expense',
             'error': None if found_date else 'Informe a data da compra.', 'raw_text': raw.strip()}], warnings
