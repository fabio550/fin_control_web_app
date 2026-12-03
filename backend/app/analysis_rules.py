"""Deterministic normalization and validation applied to AI suggestions."""
import re
import unicodedata


def name_key(value: str) -> str:
    value = unicodedata.normalize('NFKD', value).casefold()
    return ''.join(c for c in value if c.isalnum())


def counterparty_name(value: str) -> str:
    value = ' '.join(value.split()).strip()
    if value.isupper():
        value = value.title()
    return value


def clean_description(original: str, suggested: str, counterparty: str = '') -> str:
    quoted = re.findall(
        r'''"([^"\n]+)"|“([^”\n]+)”|‘([^’\n]+)’|(?<!\w)'([^'\n]+)'(?!\w)''',
        original,
    )
    if quoted:
        return ' · '.join(next(part for part in group if part).strip()
                          for group in quoted)[:4000]
    value = suggested.strip() or original.strip()
    prefix = r'^(?:compra\s+(?:no|com|em)\s+(?:cart[aã]o(?:\s+de)?\s+)?(?:d[eé]bito|cr[eé]dito)|pix\s+(?:enviado|recebido)|pagamento(?:\s+(?:de|via)\s+pix)?)[\s:–—-]*'
    value = re.sub(prefix, '', value, flags=re.I).strip()
    return (value or counterparty or original.strip())[:4000]
