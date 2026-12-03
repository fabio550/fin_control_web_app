"""DeepSeek metadata suggestions. Financial fields remain untouched."""
import json
import os
import time
from pathlib import Path
import urllib.error
import urllib.request

from pydantic import BaseModel, ConfigDict, Field, StrictInt

from .analysis_rules import counterparty_name, name_key, clean_description
from .knowledge import catalog, examples
from .local_enrichment import suggest_local
from .cnpj_lookup import cnpjs_in, lookup_cnpj


def load_local_env():
    path = Path(__file__).resolve().parents[1] / '.env'
    if path.exists():
        for line in path.read_text().splitlines():
            key, sep, value = line.strip().partition('=')
            if sep and key in {'DEEPSEEK_API_KEY', 'DEEPSEEK_MODEL'}:
                os.environ.setdefault(key, value.strip().strip('\"\''))


load_local_env()


class EnrichmentLine(BaseModel):
    model_config = ConfigDict(extra='forbid')
    line: StrictInt
    description: str = Field(max_length=4000)
    raw_text: str = Field(default='', max_length=8000)
    type: str = Field(default='', max_length=30)


class CategoryOption(BaseModel):
    id: str = Field(max_length=100)
    name: str = Field(max_length=300)
    parent_id: str = Field(default='', max_length=100)
    type: str = Field(pattern='^(expense|income)$')


class CounterpartyOption(BaseModel):
    name: str = Field(max_length=200)
    aliases: list[str] = Field(default_factory=list, max_length=100)
    category_path: list[str] = Field(default_factory=list, max_length=20)
    type: str = Field(default='', max_length=30)


class EnrichmentRequest(BaseModel):
    model_config = ConfigDict(extra='forbid')
    lines: list[EnrichmentLine] = Field(max_length=1000)
    context: str = Field(default='', max_length=12000)
    categories: list[CategoryOption] = Field(default_factory=list, max_length=1000)
    counterparties: list[CounterpartyOption] = Field(default_factory=list, max_length=1000)
    lookup_cnpj: bool = True


class Suggestion(BaseModel):
    model_config = ConfigDict(extra='forbid')
    line: StrictInt
    description: str = Field(default='', max_length=4000)
    category_id: str = Field(default='', max_length=100)
    counterparty_alias: str = Field(default='', max_length=300)
    counterparty_name: str = Field(default='', max_length=200)
    payment_method: str = Field(default='', max_length=100)
    product_name: str = Field(default='', max_length=300)


class Suggestions(BaseModel):
    model_config = ConfigDict(extra='forbid')
    lines: list[Suggestion] = Field(max_length=25)


PROMPT = (Path(__file__).parent / 'prompts' / 'import_analysis.txt').read_text()


def enrich(request: EnrichmentRequest) -> dict:
    api_key = os.environ.get('DEEPSEEK_API_KEY', '').strip()
    known = {name_key(row['name']): row for row in catalog()}
    for row in request.counterparties:
        key_name = name_key(row.name)
        existing = known.get(key_name, {})
        known[key_name] = {
            **existing, **row.model_dump(),
            'category_path': row.category_path,
            'type': row.type,
            'aliases': list(dict.fromkeys([*existing.get('aliases', []), *row.aliases])),
        }
    references = examples()
    categories = {row.id: row for row in request.categories}
    local = {line.line: suggest_local(line, categories, known, references)
             for line in request.lines}
    result = dict(local)
    warnings = []
    cnpj_references = {}
    if request.lookup_cnpj:
        looked_up = {}
        for line in request.lines:
            if local[line.line]['counterparty_name']:
                continue
            candidates = cnpjs_in(line.description)
            if not candidates and len(request.lines) == 1:
                candidates = cnpjs_in(request.context)
            if len(candidates) != 1:
                continue
            cnpj = candidates[0]
            if cnpj not in looked_up:
                if len(looked_up) >= 5:
                    warning = 'Limite de cinco consultas de CNPJ por lote; revise os demais nomes.'
                    if warning not in warnings:
                        warnings.append(warning)
                    continue
                try:
                    looked_up[cnpj] = lookup_cnpj(cnpj)
                except OSError:
                    looked_up[cnpj] = None
                    if 'Consulta de CNPJ indisponível. Revise os nomes manualmente.' not in warnings:
                        warnings.append('Consulta de CNPJ indisponível. Revise os nomes manualmente.')
            company = looked_up[cnpj]
            if not company:
                continue
            local[line.line]['counterparty_name'] = company['name']
            local[line.line]['counterparty_alias'] = cnpj
            canonical_key = name_key(cnpj)
            if name_key(local[line.line]['description']) in {canonical_key, f'cnpj{canonical_key}'}:
                local[line.line]['description'] = company['name']
            cnpj_references[line.line] = company
    pending = [line for line in request.lines
               if not (local[line.line]['category_id'] and
                       local[line.line]['counterparty_name'])]
    if not api_key:
        if pending:
            warnings.append('DeepSeek não configurada. Sugestões locais aplicadas; revise os detalhes restantes.')
        return {'lines': list(result.values()), 'warnings': warnings}
    deadline = time.monotonic() + 120
    for start in range(0, len(pending), 25):
        if time.monotonic() >= deadline:
            warnings.append('Alguns detalhes não foram preenchidos no tempo disponível. Complete-os manualmente.')
            break
        batch = pending[start:start + 25]
        payload = {
            'model': os.environ.get('DEEPSEEK_MODEL', 'deepseek-flash'),
            'thinking': {'type': 'disabled'},
            'response_format': {'type': 'json_object'},
            'max_tokens': 6000,
            'messages': [
                {'role': 'system', 'content': PROMPT},
                {'role': 'user', 'content': json.dumps({
                    'lines': [line.model_dump() for line in batch],
                    'context': request.context,
                    'categories': [row.model_dump() for row in request.categories],
                    'known_counterparties': list(known.values()),
                    'confirmed_examples': references,
                    'cnpj_references': {str(line.line): cnpj_references[line.line]
                                        for line in batch if line.line in cnpj_references},
                }, ensure_ascii=False)},
            ],
        }
        try:
            call = urllib.request.Request(
                'https://api.deepseek.com/chat/completions',
                data=json.dumps(payload).encode(),
                headers={'Authorization': f'Bearer {api_key}', 'Content-Type': 'application/json'},
                method='POST',
            )
            with urllib.request.urlopen(call, timeout=60) as response:
                body = json.load(response)
            choice = body['choices'][0]
            if choice.get('finish_reason') != 'stop':
                raise ValueError('Incomplete response')
            suggestions = Suggestions.model_validate_json(choice['message']['content'])
            expected = {line.line for line in batch}
            ids = [line.line for line in suggestions.lines]
            if len(ids) != len(set(ids)) or set(ids) != expected:
                raise ValueError('Invalid line identifiers')
            originals = {line.line: line for line in batch}
            for suggestion in suggestions.lines:
                original = originals[suggestion.line]
                canonical = next((row for row in known.values()
                    if name_key(suggestion.counterparty_name) == name_key(row['name'])
                    or any(name_key(value) in {
                        name_key(alias) for alias in row.get('aliases', []) if alias}
                        for value in (suggestion.counterparty_name, suggestion.counterparty_alias) if value)), None)
                suggestion.counterparty_name = counterparty_name(canonical['name'] if canonical else suggestion.counterparty_name)
                suggestion.description = clean_description(original.description, suggestion.description, suggestion.counterparty_name)
                category = categories.get(suggestion.category_id)
                if category is None or category.type != original.type:
                    suggestion.category_id = ''
                merged = suggestion.model_dump()
                fallback = local[suggestion.line]
                for field in ('category_id', 'counterparty_name', 'counterparty_alias',
                              'payment_method', 'product_name'):
                    merged[field] = fallback[field] or merged[field]
                result[suggestion.line] = merged
        except urllib.error.HTTPError as error:
            message = {
                401: 'Chave da DeepSeek inválida.',
                402: 'Saldo insuficiente na DeepSeek.',
                429: 'Limite de requisições da DeepSeek atingido.',
            }.get(error.code, 'A DeepSeek não conseguiu preencher os detalhes.')
            warnings.append(f'{message} Os lançamentos continuam disponíveis para edição manual.')
            break
        except (OSError, ValueError, KeyError, IndexError, TypeError):
            warnings.append('Resposta da DeepSeek indisponível ou inválida. Confira e preencha os detalhes manualmente.')
            break
    return {'lines': list(result.values()), 'warnings': warnings}
