"""Preserve existing references when upgrading merchants to counterparties."""
import json
import sqlite3

TABLE_NAMES = {'merchants': 'counterparties', 'merchant_aliases': 'counterparty_aliases'}
FIELD_NAMES = {f'merchant_{suffix}': f'counterparty_{suffix}'
               for suffix in ('id', 'name', 'alias', 'key')}


def renamed_record(data):
    renamed = {FIELD_NAMES.get(key, key): value for key, value in data.items()}
    if renamed.get('match_type') == 'merchant':
        renamed['match_type'] = 'counterparty'
    return renamed


def migrate(db, path, *, knowledge=False):
    if db.execute('PRAGMA user_version').fetchone()[0] >= 1:
        return
    # Back up the database before the first migration, including committed WAL data.
    backup_path = path.with_name(path.name + '.before-counterparties.bak')
    if not backup_path.exists():
        with sqlite3.connect(backup_path) as backup:
            db.backup(backup)
    try:
        db.execute('BEGIN IMMEDIATE')
        if knowledge:
            tables = {row[0] for row in db.execute(
                "SELECT name FROM sqlite_master WHERE type='table'")}
            if 'merchants' in tables:
                db.execute('ALTER TABLE merchants RENAME TO counterparties')
            if 'aliases' in tables:
                columns = {row[1] for row in db.execute('PRAGMA table_info(aliases)')}
                if 'merchant_key' in columns:
                    db.execute('ALTER TABLE aliases RENAME COLUMN merchant_key TO counterparty_key')
            if 'examples' in tables:
                for key, raw in list(db.execute('SELECT key, data FROM examples')):
                    db.execute('UPDATE examples SET data=? WHERE key=?',
                               (json.dumps(renamed_record(json.loads(raw)), ensure_ascii=False), key))
        else:
            changed = False
            for table, identifier, raw in list(db.execute(
                    'SELECT table_name, record_id, data FROM records')):
                data = json.loads(raw)
                renamed = renamed_record(data)
                new_table = TABLE_NAMES.get(table, table)
                if new_table != table or renamed != data:
                    db.execute('UPDATE records SET table_name=?, data=? '
                               'WHERE table_name=? AND record_id=?',
                               (new_table, json.dumps(renamed, ensure_ascii=False, sort_keys=True),
                                table, identifier))
                    changed = True
            if changed:
                db.execute('UPDATE state SET revision=revision+1 WHERE singleton=1')
        db.execute('PRAGMA user_version=1')
        db.commit()
    except Exception:
        db.rollback()
        raise
