"""Optional CNPJ lookup. Only the identifier leaves the local backend."""
import json
import re
import time
import urllib.error
import urllib.request

from .analysis_rules import counterparty_name


_FORMATTED = re.compile(
    r'(?<![A-Z0-9])([A-Z0-9]{2}\.[A-Z0-9]{3}\.[A-Z0-9]{3}/[A-Z0-9]{4}-\d{2})(?![A-Z0-9])',
    re.I,
)
_LABELLED = re.compile(r'\bcnpj\s*[:#-]?\s*([A-Z0-9]{12}\d{2})(?![A-Z0-9])', re.I)
_CACHE: dict[str, tuple[float, dict | None]] = {}
_CACHE_SECONDS = 24 * 60 * 60


def valid_cnpj(value: str) -> bool:
    canonical = re.sub(r'[^A-Z0-9]', '', value.upper())
    if not re.fullmatch(r'[A-Z0-9]{12}\d{2}', canonical):
        return False
    if canonical[:12].isdigit() and len(set(canonical)) == 1:
        return False
    numbers = [ord(char) - 48 for char in canonical]
    for length, weights in ((12, [5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2]),
                            (13, [6, 5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2])):
        remainder = sum(a * b for a, b in zip(numbers[:length], weights)) % 11
        if numbers[length] != (0 if remainder < 2 else 11 - remainder):
            return False
    return True


def cnpjs_in(value: str) -> list[str]:
    candidates = [match[1] for match in _FORMATTED.finditer(value)]
    candidates += [match[1] for match in _LABELLED.finditer(value)]
    return list(dict.fromkeys(canonical for candidate in candidates
                              if valid_cnpj(candidate)
                              for canonical in [re.sub(r'[^A-Z0-9]', '', candidate.upper())]))


def lookup_cnpj(cnpj: str) -> dict | None:
    """Return minimal public business data; 404 is an ordinary missing match."""
    if not valid_cnpj(cnpj):
        return None
    now = time.monotonic()
    cached = _CACHE.get(cnpj)
    if cached and now - cached[0] < _CACHE_SECONDS:
        return cached[1]
    request = urllib.request.Request(
        f'https://brasilapi.com.br/api/cnpj/v1/{cnpj}',
        headers={'User-Agent': 'FinControl/1.0', 'Accept': 'application/json'},
    )
    try:
        with urllib.request.urlopen(request, timeout=5) as response:
            data = json.load(response)
    except urllib.error.HTTPError as error:
        if error.code == 404:
            _CACHE[cnpj] = (now, None)
            return None
        raise OSError('CNPJ lookup unavailable') from error
    except (urllib.error.URLError, TimeoutError, ValueError) as error:
        raise OSError('CNPJ lookup unavailable') from error
    returned = re.sub(r'[^A-Z0-9]', '', str(data.get('cnpj', '')).upper()) if isinstance(data, dict) else ''
    if returned != cnpj:
        raise OSError('Invalid CNPJ response')
    fantasy = data.get('nome_fantasia')
    legal = data.get('razao_social')
    raw_name = fantasy if isinstance(fantasy, str) and fantasy.strip() else legal
    if not isinstance(raw_name, str) or not raw_name.strip():
        return None
    result = {
        'name': counterparty_name(raw_name)[:200],
        'activity': str(data.get('cnae_fiscal_descricao') or '')[:300],
    }
    if len(_CACHE) >= 256:
        _CACHE.pop(next(iter(_CACHE)))
    _CACHE[cnpj] = (now, result)
    return result
