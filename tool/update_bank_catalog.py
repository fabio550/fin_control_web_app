"""Refresh the bundled BrasilAPI bank catalog and popular PNG logos."""
import concurrent.futures
from datetime import datetime, timezone
import json
import re
from pathlib import Path
import urllib.request

root = Path(__file__).resolve().parents[1]
request = urllib.request.Request('https://brasilapi.com.br/api/banks/v1', headers={'User-Agent': 'FinControl/1.0'})
with urllib.request.urlopen(request, timeout=30) as response:
    source = json.load(response)
popular = {
    260: 'Nubank', 341: 'Itaú', 1: 'Banco do Brasil', 104: 'Caixa',
    237: 'Bradesco', 33: 'Santander', 77: 'Inter', 336: 'C6 Bank',
    323: 'Mercado Pago', 290: 'PagBank', 380: 'PicPay', 208: 'BTG Pactual',
    756: 'Sicoob', 748: 'Sicredi', 422: 'Safra', 41: 'Banrisul',
    623: 'Banco PAN', 655: 'Banco BV', 318: 'Bmg',
}
folder = root / 'assets/banks'
folder.mkdir(parents=True, exist_ok=True)

def download(row):
    if not re.fullmatch(r'[0-9]{8}', str(row.get('ispb', ''))):
        return row.get('ispb', ''), None
    url = (row.get('logo_url') or '').replace('/logos/svg/', '/logos/png/').replace('.svg', '.png')
    if not url:
        return row['ispb'], None
    try:
        request = urllib.request.Request(url, headers={'User-Agent': 'FinControl/1.0'})
        with urllib.request.urlopen(request, timeout=20) as response:
            data = response.read(500000)
        if not data.startswith(b'\x89PNG\r\n\x1a\n'):
            raise ValueError('Formato inesperado')
        target = folder / (row['ispb'] + '.png')
        target.write_bytes(data)
        return row['ispb'], str(target.relative_to(root))
    except Exception as error:
        print('Logo indisponível:', row['ispb'], type(error).__name__)
        return row['ispb'], None

with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
    assets = dict(pool.map(download, [row for row in source if row.get('code') in popular]))
rows = []
for row in source:
    logo = row.get('logo_url') or ''
    rows.append({
        'ispb': row['ispb'], 'code': row.get('code'), 'name': row['name'],
        'fullName': row.get('fullName') or row['name'],
        'displayName': popular.get(row.get('code')) or row.get('fullName') or row['name'],
        'popular': row.get('code') in popular,
        'popularOrder': list(popular).index(row['code']) if row.get('code') in popular else 999,
        'logoUrl': logo,
        'logoPngUrl': logo.replace('/logos/svg/', '/logos/png/').replace('.svg', '.png'),
        'logoAsset': assets.get(row['ispb']),
    })
(root / 'assets/data').mkdir(parents=True, exist_ok=True)
(root / 'assets/data/banks.json').write_text(json.dumps({
    'source': 'https://brasilapi.com.br/api/banks/v1',
    'retrievedAt': datetime.now(timezone.utc).isoformat(), 'banks': rows,
}, ensure_ascii=False, indent=2) + '\n')
print('Catálogo:', len(rows), '| Bancos destacados:', len(popular), '| Logos locais:', sum(bool(value) for value in assets.values()))
