"""Local reference memory from confirmed imports, separate from financial storage."""
import hashlib
import json
from pathlib import Path
import sqlite3

from pydantic import BaseModel, ConfigDict, Field

from .counterparty_migration import migrate
from .analysis_rules import counterparty_name, name_key

DB = Path(__file__).resolve().parents[1] / '.data' / 'import_knowledge.sqlite3'


class ConfirmedLine(BaseModel):
    model_config = ConfigDict(extra='forbid')
    source_description: str = Field(max_length=4000)
    description: str = Field(max_length=4000)
    counterparty_name: str = Field(default='', max_length=200)
    counterparty_alias: str = Field(default='', max_length=300)
    payment_method: str = Field(default='', max_length=100)
    product_name: str = Field(default='', max_length=300)
    type: str = Field(pattern='^(income|expense)$')
    category_path: list[str] = Field(default_factory=list, max_length=20)


class Confirmation(BaseModel):
    lines: list[ConfirmedLine] = Field(max_length=1000)


def connect():
    DB.parent.mkdir(parents=True, exist_ok=True)
    db = sqlite3.connect(DB, timeout=10)
    db.row_factory = sqlite3.Row
    migrate(db, DB, knowledge=True)
    db.executescript('''
      CREATE TABLE IF NOT EXISTS counterparties (
        key TEXT PRIMARY KEY, name TEXT NOT NULL, category_path TEXT NOT NULL,
        type TEXT NOT NULL);
      CREATE TABLE IF NOT EXISTS aliases (
        key TEXT PRIMARY KEY, name TEXT NOT NULL, counterparty_key TEXT NOT NULL);
      CREATE TABLE IF NOT EXISTS examples (
        key TEXT PRIMARY KEY, data TEXT NOT NULL,
        updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP);
    ''')
    return db


def catalog():
    db = connect()
    try:
        counterparties = [dict(row) for row in db.execute('SELECT * FROM counterparties ORDER BY name LIMIT 1000')]
        aliases = list(db.execute('SELECT name, counterparty_key FROM aliases'))
        learned = [dict(name=row['name'], type=row['type'],
                     category_path=json.loads(row['category_path']),
                     aliases=[alias['name'] for alias in aliases if alias['counterparty_key'] == row['key']])
                for row in counterparties]
    finally:
        db.close()

    # Financial records are authoritative; learned imports only supply fallbacks.
    from .database import load_state
    tables = load_state()['tables']
    categories = {row['id']: row for row in tables.get('categories', [])}
    current = []
    for row in tables.get('counterparties', []):
        aliases = [item['alias'] for item in tables.get('counterparty_aliases', [])
                   if item.get('counterparty_id') == row['id'] and item.get('alias')]
        names = {name_key(value) for value in [row['name'], *aliases]}
        previous = [item for item in learned if name_key(item['name']) in names
                    or any(name_key(alias) in names for alias in item['aliases'])]
        learned = [item for item in learned if item not in previous]
        aliases = list(dict.fromkeys([*aliases, *[value for item in previous
                    for value in [item['name'], *item['aliases']]
                    if name_key(value) != name_key(row['name'])]]))
        path = []
        category = categories.get(row.get('default_category_id'))
        kind = category.get('type', 'expense') if category else 'expense'
        visited = set()
        while category and category['id'] not in visited:
            visited.add(category['id'])
            path.insert(0, category['name'])
            category = categories.get(category.get('parent_id'))
        current.append(dict(name=row['name'], aliases=aliases,
                            category_path=path, type=kind))
    return [*current, *learned][:1000]


def examples():
    db = connect()
    try:
        return [json.loads(row['data']) for row in db.execute(
            'SELECT data FROM examples ORDER BY updated_at DESC, rowid DESC LIMIT 40')]
    finally:
        db.close()


def learn(confirmation: Confirmation):
    db = connect()
    try:
        with db:
            for line in confirmation.lines:
                data = line.model_dump()
                name = counterparty_name(line.counterparty_name)
                if name:
                    key = name_key(name)
                    db.execute('''INSERT INTO counterparties VALUES (?, ?, ?, ?)
                      ON CONFLICT(key) DO UPDATE SET name=excluded.name,
                      category_path=excluded.category_path, type=excluded.type''',
                      (key, name, json.dumps(line.category_path), line.type))
                    if line.counterparty_alias:
                        db.execute('''INSERT INTO aliases VALUES (?, ?, ?)
                          ON CONFLICT(key) DO UPDATE SET counterparty_key=excluded.counterparty_key, name=excluded.name''',
                          (name_key(line.counterparty_alias), line.counterparty_alias, key))
                data['counterparty_name'] = name
                key = hashlib.sha256(f'{line.type}|{line.source_description}'.encode()).hexdigest()
                db.execute('''INSERT INTO examples(key, data) VALUES (?, ?)
                  ON CONFLICT(key) DO UPDATE SET data=excluded.data, updated_at=CURRENT_TIMESTAMP''',
                  (key, json.dumps(data, ensure_ascii=False)))
        return {'saved': len(confirmation.lines)}
    finally:
        db.close()
