"""Conservative, local suggestions for Brazilian bank and card descriptions."""
import re
import unicodedata

from .analysis_rules import clean_description, counterparty_name, name_key


def _fold(value: str) -> str:
    return ''.join(char for char in unicodedata.normalize('NFKD', value).casefold()
                   if not unicodedata.combining(char))


_PAYMENT_PATTERNS = (
    (re.compile(r'\bpix\b'), 'Pix'),
    (re.compile(r'\bted\b'), 'TED'),
    (re.compile(r'\bdoc\b'), 'DOC'),
    (re.compile(r'\bboleto\b'), 'Boleto'),
    (re.compile(r'\bcartao\s+(?:de\s+)?credito\b|\bcredito\s+(?:no\s+)?cartao\b|\bcompra\s+no\s+credito\b'), 'Cartão de crédito'),
    (re.compile(r'\bcartao\s+(?:de\s+)?debito\b|\bdebito\s+(?:no\s+)?cartao\b|\bcompra\s+no\s+debito\b'), 'Cartão de débito'),
)


# A rule only applies when the wording identifies a specific service or bill.
# Broader merchant names are left to confirmed history and AI review.
_CATEGORY_RULES = (
    (re.compile(r'\buber\s*(?:eats|flash)\b'), 'expense', ('Alimentação', 'Delivery'), ''),
    (re.compile(r'\b99\s*food\b'), 'expense', ('Alimentação', 'Delivery'), ''),
    (re.compile(r'\buber\b'), 'income', ('Trabalho por aplicativo', 'Uber'), 'Uber'),
    (re.compile(r'(?<!\d)99\s*(?:app|pop|taxi|tecnologia|mobilidade)\b'), 'income', ('Trabalho por aplicativo', '99'), '99'),
    (re.compile(r'\buber\b'), 'expense', ('Transporte', 'Uber e 99'), 'Uber'),
    (re.compile(r'(?<!\d)99\s*(?:app|pop|taxi|tecnologia|mobilidade)\b'), 'expense', ('Transporte', 'Uber e 99'), '99'),
    (re.compile(r'\bacademia\b|\bmensalidade\s+academia\b'), 'expense', ('Atividade física', 'Academia'), ''),
    (re.compile(r'\biptu\b'), 'expense', ('Impostos e taxas', 'IPTU'), ''),
    (re.compile(r'\bipva\b|\blicenciamento\s+(?:de\s+)?veiculo\b'), 'expense', ('Transporte', 'IPVA e licenciamento'), ''),
    (re.compile(r'\bconta\s+de\s+luz\b|\benergia\s+eletrica\b'), 'expense', ('Moradia', 'Energia elétrica'), ''),
    (re.compile(r'\bconta\s+de\s+agua\b|\bfornecimento\s+de\s+agua\b'), 'expense', ('Moradia', 'Água'), ''),
    (re.compile(r'\bsupermercado\b|\bhipermercado\b'), 'expense', ('Alimentação', 'Mercado'), ''),
    (re.compile(r'\bfarmacia\b|\bdrogaria\b'), 'expense', ('Saúde', 'Medicamentos'), ''),
    (re.compile(r'\bnetflix\b'), 'expense', ('Assinaturas', 'Streaming'), 'Netflix'),
    (re.compile(r'\bspotify\b'), 'expense', ('Assinaturas', 'Streaming'), 'Spotify'),
    (re.compile(r'\bsalario\b|\bremuneracao\b'), 'income', ('Salário', 'Salário principal'), ''),
)


def _category_id(path: list[str] | tuple[str, ...], kind: str, categories: dict) -> str:
    parent = ''
    for name in path:
        match = next((row for row in categories.values()
                      if row.type == kind and row.parent_id == parent
                      and name_key(row.name) == name_key(name)), None)
        if match is None:
            return ''
        parent = match.id
    return parent


def suggest_local(line, categories: dict, known: dict, references: list[dict]) -> dict:
    original = line.description.strip()
    source = _fold(original)
    payment = next((label for pattern, label in _PAYMENT_PATTERNS
                    if pattern.search(source)), '')
    result = dict(line=line.line, description=clean_description(original, ''),
                  category_id='', counterparty_alias='', counterparty_name='',
                  payment_method=payment, product_name='')

    # An exact user-confirmed source line is stronger than a generic rule.
    for reference in references:
        if (reference.get('type') == line.type
                and name_key(reference.get('source_description', '')) == name_key(original)):
            result.update({key: reference.get(key, '') for key in
                           ('description', 'counterparty_alias', 'counterparty_name',
                            'payment_method', 'product_name')})
            result['category_id'] = _category_id(reference.get('category_path', []),
                                                  line.type, categories)
            result['description'] = clean_description(original, result['description'],
                                                       result['counterparty_name'])
            return result

    cleaned_key = name_key(result['description'])
    alias_keys = {cleaned_key}
    if cleaned_key.startswith('cnpj'):
        alias_keys.add(cleaned_key.removeprefix('cnpj'))
    for item in known.values():
        if item.get('type') not in ('', line.type):
            continue
        aliases = [item.get('name', ''), *item.get('aliases', [])]
        if any(cleaned_key and name_key(alias) in alias_keys for alias in aliases if alias):
            result['counterparty_name'] = counterparty_name(item['name'])
            result['counterparty_alias'] = result['description']
            # A Pix recipient alone does not establish the purchase purpose.
            if payment != 'Pix':
                result['category_id'] = _category_id(item.get('category_path', []),
                                                      line.type, categories)
            break

    for pattern, kind, path, merchant in _CATEGORY_RULES:
        if kind != line.type or not pattern.search(source):
            continue
        result['category_id'] = result['category_id'] or _category_id(path, kind, categories)
        if merchant and not result['counterparty_name']:
            result['counterparty_name'] = merchant
            result['counterparty_alias'] = result['description']
        break
    return result
