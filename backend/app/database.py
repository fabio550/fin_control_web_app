"""Transactional local SQLite storage for the application's financial records."""
import json
from pathlib import Path
import re
import sqlite3

from pydantic import BaseModel, ConfigDict, Field, model_validator

from .counterparty_migration import migrate

DB = Path(__file__).resolve().parents[1] / '.data' / 'finance.sqlite3'
SCHEMA = Path(__file__).resolve().parents[2] / 'database' / 'financas_schema_v2.dbml'
_SCHEMA_TEXT = SCHEMA.read_text()
TABLES = set(re.findall(r'^Table\s+(\w+)\s*{', _SCHEMA_TEXT, re.M))

# Colunas por tabela (nome -> (tipo, obrigatório)) para validação de conteúdo.
COLUMNS: dict[str, dict[str, tuple[str, bool]]] = {}
for _table, _body in re.findall(r'^Table\s+(\w+)\s*\{([\s\S]*?)\n\}', _SCHEMA_TEXT, re.M):
    _fields = {}
    for _match in re.finditer(
        r'^\s+(\w+)\s+(integer|bigint|varchar(?:\(\d+\))?|timestamp|date|boolean|text|decimal\(\d+,\d+\))[ \t]*(\[[^\]]*\])?',
        _body,
        re.M,
    ):
        _name, _type, _settings = _match.groups()
        _fields[_name] = (_type, '[not null' in (_settings or ''))
    COLUMNS[_table] = _fields


class Change(BaseModel):
    model_config = ConfigDict(extra='forbid')
    table: str
    id: str
    record: dict[str, str]


class StateUpdate(BaseModel):
    model_config = ConfigDict(extra='forbid')
    revision: int = Field(ge=0)
    next_ids: dict[str, int]
    tables: dict[str, list[dict[str, str]]] | None = None
    changes: list[Change] | None = None

    def _valid_row(self, table: str, row: dict[str, str], identifier: str) -> int:
        fields = COLUMNS.get(table, {})
        if not identifier.isdigit() or int(identifier) < 1:
            raise ValueError('Identificador inválido.')
        upper = self.next_ids.get(table)
        if upper is not None and int(identifier) >= upper:
            raise ValueError('Identificador inválido.')
        for key, value in row.items():
            if value == '' or key not in fields:
                continue
            kind = fields[key][0].split('(')[0]
            if kind in ('integer', 'bigint') and not re.fullmatch(r'-?\d+', value):
                raise ValueError(f'{table}.{key} deve ser inteiro.')
            if kind == 'date' and not re.fullmatch(r'\d{4}-\d{2}-\d{2}', value):
                raise ValueError(f'{table}.{key} deve ser uma data ISO (AAAA-MM-DD).')
            if kind == 'boolean' and value not in ('true', 'false'):
                raise ValueError(f'{table}.{key} deve ser true ou false.')
        return 1

    @model_validator(mode='after')
    def valid_records(self):
        if (self.tables is None) == (self.changes is None):
            raise ValueError('Informe `tables` (seed) ou `changes` (incremental).')
        for table, nxt in self.next_ids.items():
            if table not in TABLES:
                raise ValueError('Tabela desconhecida.')
            if nxt < 1:
                raise ValueError('Identificador inválido.')
        total = 0
        if self.tables is not None:
            if set(self.tables) - TABLES:
                raise ValueError('Tabela desconhecida.')
            for table, rows in self.tables.items():
                seen = set()
                for row in rows:
                    identifier = row.get('id', '')
                    if identifier in seen:
                        raise ValueError('Identificador duplicado.')
                    seen.add(identifier)
                    total += self._valid_row(table, row, identifier)
        else:
            seen = {}
            for change in self.changes:
                if change.table not in TABLES:
                    raise ValueError('Tabela desconhecida.')
                if (change.table, change.id) in seen:
                    raise ValueError('Identificador duplicado.')
                seen[(change.table, change.id)] = change
                total += self._valid_row(change.table, change.record, change.id)
        if total > 100000:
            raise ValueError('Limite de registros excedido.')
        return self


def connect():
    DB.parent.mkdir(parents=True, exist_ok=True)
    db = sqlite3.connect(DB, timeout=15)
    db.row_factory = sqlite3.Row
    db.execute('PRAGMA journal_mode=WAL')
    db.execute('PRAGMA synchronous=FULL')
    db.executescript('''
      CREATE TABLE IF NOT EXISTS records (
        table_name TEXT NOT NULL, record_id TEXT NOT NULL, data TEXT NOT NULL,
        PRIMARY KEY(table_name, record_id));
      CREATE TABLE IF NOT EXISTS state (
        singleton INTEGER PRIMARY KEY CHECK(singleton = 1),
        revision INTEGER NOT NULL);
      CREATE TABLE IF NOT EXISTS next_ids (
        table_name TEXT PRIMARY KEY, next_id INTEGER NOT NULL);
    ''')
    _migrate_state_schema(db)
    migrate(db, DB)
    return db


def _migrate_state_schema(db):
    """Remove o antigo `next_id` global da tabela `state` (idempotente)."""
    columns = {row[1] for row in db.execute('PRAGMA table_info(state)')}
    if 'next_id' not in columns:
        return
    try:
        db.execute('BEGIN IMMEDIATE')
        db.execute('CREATE TABLE state_new ('
                   'singleton INTEGER PRIMARY KEY CHECK(singleton = 1), '
                   'revision INTEGER NOT NULL)')
        db.execute('INSERT OR IGNORE INTO state_new (singleton, revision) '
                   'SELECT singleton, revision FROM state')
        db.execute('DROP TABLE state')
        db.execute('ALTER TABLE state_new RENAME TO state')
        db.commit()
    except Exception:
        db.rollback()
        raise


def load_state():
    db = connect()
    try:
        db.execute('BEGIN')
        state = db.execute('SELECT revision FROM state WHERE singleton=1').fetchone()
        tables = {}
        for row in db.execute('SELECT table_name, data FROM records ORDER BY rowid'):
            tables.setdefault(row['table_name'], []).append(json.loads(row['data']))
        next_ids = {row['table_name']: row['next_id']
                    for row in db.execute('SELECT table_name, next_id FROM next_ids')}
        # Fallback/autocorreção: contador por tabela nunca fica atrás do maior id.
        for table, rows in tables.items():
            ids = [int(r['id']) for r in rows if str(r.get('id', '')).isdigit()]
            upper = (max(ids) + 1) if ids else 1
            next_ids[table] = max(next_ids.get(table, 1), upper)
        return {'initialized': state is not None,
                'revision': state['revision'] if state else 0,
                'next_ids': next_ids, 'tables': tables}
    finally:
        db.close()


def current_revision():
    """Lê apenas a revisão atual do estado (barato; não carrega as tabelas)."""
    db = connect()
    try:
        row = db.execute('SELECT revision FROM state WHERE singleton=1').fetchone()
        return row['revision'] if row else 0
    finally:
        db.close()


class RevisionConflict(Exception):
    pass


def save_state(update: StateUpdate):
    db = connect()
    try:
        with db:
            db.execute('BEGIN IMMEDIATE')
            current = db.execute('SELECT revision FROM state WHERE singleton=1').fetchone()
            revision = current['revision'] if current else 0
            if revision != update.revision:
                raise RevisionConflict()
            if update.tables is not None:
                # Seed/fallback full-state: remove apenas o que o cliente deixou
                # de fora. Todas as mudanças commitam atomicamente.
                wanted = {(table, row['id']) for table, rows in update.tables.items() for row in rows}
                existing = list(db.execute('SELECT table_name, record_id FROM records'))
                db.executemany('DELETE FROM records WHERE table_name=? AND record_id=?',
                               [(row['table_name'], row['record_id']) for row in existing
                                if (row['table_name'], row['record_id']) not in wanted])
                db.executemany('''INSERT INTO records(table_name, record_id, data) VALUES (?, ?, ?)
                  ON CONFLICT(table_name, record_id) DO UPDATE SET data=excluded.data
                  WHERE data != excluded.data''',
                  [(table, row['id'], json.dumps(row, ensure_ascii=False, sort_keys=True))
                   for table, rows in update.tables.items() for row in rows])
            else:
                # Incremental: aplica upserts atômicos. Exclusões chegam como
                # upsert com `deleted_at`, então não há operação de delete aqui.
                db.executemany('''INSERT INTO records(table_name, record_id, data) VALUES (?, ?, ?)
                  ON CONFLICT(table_name, record_id) DO UPDATE SET data=excluded.data
                  WHERE data != excluded.data''',
                  [(change.table, change.id,
                    json.dumps(change.record, ensure_ascii=False, sort_keys=True))
                   for change in update.changes])
            revision += 1
            db.executemany('''INSERT INTO next_ids(table_name, next_id) VALUES (?, ?)
              ON CONFLICT(table_name) DO UPDATE SET next_id=excluded.next_id
              WHERE next_id < excluded.next_id''',
              list(update.next_ids.items()))
            db.execute('''INSERT INTO state VALUES (1, ?)
              ON CONFLICT(singleton) DO UPDATE SET revision=excluded.revision''',
                       (revision,))
        return {'revision': revision}
    finally:
        db.close()
