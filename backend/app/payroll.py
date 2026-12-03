"""Local payroll archive. Originals, revisions and line items commit together."""
from contextlib import contextmanager
import hashlib
import json
from pathlib import Path

from fastapi import APIRouter, File, Form, HTTPException, UploadFile
from fastapi.responses import Response
from pydantic import BaseModel, Field

from . import database
from .extraction import DocumentError, MAX_BYTES, extract_document
from .payroll_parser import parse_payroll

router = APIRouter(prefix='/payroll')
DDL = """
CREATE TABLE IF NOT EXISTS payroll_batches (
 id INTEGER PRIMARY KEY, hash TEXT UNIQUE NOT NULL, filename TEXT NOT NULL,
 original BLOB NOT NULL, imported_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP);
CREATE TABLE IF NOT EXISTS payroll_sheets (
 id INTEGER PRIMARY KEY REFERENCES payroll_batches(id), employer TEXT NOT NULL,
 registration TEXT NOT NULL, month TEXT NOT NULL, kind TEXT NOT NULL,
 pay_date TEXT NOT NULL, gross INTEGER NOT NULL, discounts INTEGER NOT NULL,
 net INTEGER NOT NULL, replaced_by INTEGER REFERENCES payroll_sheets(id),
 account_id TEXT NOT NULL, credit_id TEXT, version INTEGER NOT NULL DEFAULT 0);
CREATE UNIQUE INDEX IF NOT EXISTS payroll_credit ON payroll_sheets(credit_id)
 WHERE credit_id IS NOT NULL AND replaced_by IS NULL;
CREATE TABLE IF NOT EXISTS payroll_items (
 sheet_id INTEGER NOT NULL REFERENCES payroll_sheets(id), position INTEGER NOT NULL,
 code TEXT NOT NULL, label TEXT NOT NULL, nature TEXT NOT NULL, quantity TEXT NOT NULL,
 unit TEXT NOT NULL, period TEXT NOT NULL, side TEXT NOT NULL, amount INTEGER NOT NULL,
 alias TEXT NOT NULL, category_id TEXT NOT NULL, loan_id TEXT NOT NULL,
 PRIMARY KEY(sheet_id,position));
CREATE TABLE IF NOT EXISTS payroll_catalog (
 employer TEXT NOT NULL, code TEXT NOT NULL, side TEXT NOT NULL, alias TEXT NOT NULL,
 category_id TEXT NOT NULL, PRIMARY KEY(employer,code,side));
"""


@contextmanager
def connection(write=False):
    db = database.connect()
    try:
        db.execute('PRAGMA foreign_keys=ON')
        db.executescript(DDL)
        with db:
            db.execute('BEGIN IMMEDIATE' if write else 'BEGIN')
            yield db
    finally:
        db.close()


def record(db, table, identifier):
    row = db.execute('SELECT data FROM records WHERE table_name=? AND record_id=?',
                     (table, identifier)).fetchone()
    data = json.loads(row[0]) if row else {}
    return {} if data.get('deleted_at') else data


def same_period(db, sheet):
    return [dict(r) for r in db.execute('''SELECT id, pay_date, gross, discounts, net FROM payroll_sheets
        WHERE employer=:employer AND registration=:registration AND month=:month AND kind=:kind
        AND replaced_by IS NULL ORDER BY id''', sheet)]


class Classification(BaseModel):
    alias: str = Field(default='', max_length=200)
    category_id: str = ''
    loan_id: str = ''


class Approval(BaseModel):
    account_id: str = ''
    seen: list[int] = Field(default_factory=list)
    replace: int | None = None
    items: list[Classification]


def read_file(file):
    data = file.file.read(MAX_BYTES + 1)
    if not data.startswith(b'%PDF-') or len(data) > MAX_BYTES:
        raise HTTPException(422, 'Selecione um demonstrativo PDF de até 20 MB.')
    try:
        return data, parse_payroll(extract_document(data).text)
    except (IndexError, ValueError, DocumentError) as error:
        raise HTTPException(422, str(error) if isinstance(error, DocumentError)
                            else 'Layout Prodesp não reconhecido.') from error


@router.post('/preview')
def preview(file: UploadFile = File(...)):
    data, sheet = read_file(file)
    with connection() as db:
        if db.execute('SELECT 1 FROM payroll_batches WHERE hash=?',
                      (hashlib.sha256(data).hexdigest(),)).fetchone():
            raise HTTPException(409, 'Este PDF já está no histórico de folhas.')
        for item in sheet['items']:
            rule = db.execute('SELECT alias, category_id FROM payroll_catalog WHERE employer=? AND code=? AND side=?',
                              (sheet['employer'], item['code'], item['side'])).fetchone()
            if rule:
                item.update(dict(rule))
        return {**sheet, 'existing': same_period(db, sheet)}


def validate_account(db, identifier):
    if identifier:
        account = record(db, 'accounts', identifier)
        if not account or account.get('type') == 'credit_card':
            raise HTTPException(422, 'Selecione uma conta de recebimento válida.')


def update_catalog(db, values):
    db.execute('''INSERT INTO payroll_catalog VALUES(:employer,:code,:side,:alias,:category_id)
        ON CONFLICT(employer,code,side) DO UPDATE SET alias=excluded.alias,category_id=excluded.category_id''', values)


def validate_classification(db, item, user):
    if user.category_id and record(db, 'categories', user.category_id).get('type') != item['side']:
        raise HTTPException(422, 'A categoria escolhida não corresponde à rubrica.')
    if user.loan_id and (item['side'] != 'expense' or not record(db, 'loan_contracts', user.loan_id)):
        raise HTTPException(422, 'Contrato de empréstimo inválido.')


@router.post('/confirm')
def confirm(file: UploadFile = File(...), review: str = Form(...)):
    try:
        approval = Approval.model_validate_json(review)
    except ValueError as error:
        raise HTTPException(422, 'Revisão inválida.') from error
    data, sheet = read_file(file)
    digest = hashlib.sha256(data).hexdigest()
    with connection(True) as db:
        duplicate = db.execute('SELECT id FROM payroll_batches WHERE hash=?', (digest,)).fetchone()
        if duplicate:
            return {'id': duplicate[0], 'duplicate': True}
        existing = [row['id'] for row in same_period(db, sheet)]
        if existing != approval.seen or (approval.replace is not None and approval.replace not in existing):
            raise HTTPException(409, 'O histórico mudou. Abra o PDF novamente para comparar as folhas.')
        validate_account(db, approval.account_id)
        if len(approval.items) != len(sheet['items']):
            raise HTTPException(422, 'Confira todas as rubricas.')
        identifier = db.execute('INSERT INTO payroll_batches(hash,filename,original) VALUES(?,?,?)',
                                (digest, Path(file.filename or 'folha.pdf').name, data)).lastrowid
        db.execute('''INSERT INTO payroll_sheets(id,employer,registration,month,kind,pay_date,gross,discounts,net,account_id)
            VALUES(:id,:employer,:registration,:month,:kind,:pay_date,:gross,:discounts,:net,:account)''',
                   {**sheet, 'id': identifier, 'account': approval.account_id})
        if approval.replace is not None:
            db.execute('UPDATE payroll_sheets SET replaced_by=?, version=version+1 WHERE id=?',
                       (identifier, approval.replace))
        for pos, (item, user) in enumerate(zip(sheet['items'], approval.items)):
            validate_classification(db, item, user)
            values = {**item, **user.model_dump(), 'sheet': identifier, 'pos': pos, 'employer': sheet['employer']}
            db.execute('''INSERT INTO payroll_items VALUES(:sheet,:pos,:code,:label,:nature,:quantity,
                :unit,:period,:side,:amount,:alias,:category_id,:loan_id)''', values)
            update_catalog(db, values)
        return {'id': identifier, 'duplicate': False}


def valid_credit(db, sheet):
    tx = record(db, 'transactions', sheet['credit_id'])
    return (tx.get('type') == 'income'
            and tx.get('status', 'confirmed') in ('confirmed', 'pending')
            and tx.get('account_id') == sheet['account_id']
            and tx.get('amount_cents') == str(sheet['net']))


@router.get('')
def history():
    with connection() as db:
        sheets = {r['id']: dict(r, items=[]) for r in db.execute('''SELECT s.*, b.filename,b.imported_at
            FROM payroll_sheets s JOIN payroll_batches b USING(id) ORDER BY month DESC,pay_date DESC,s.id DESC''')}
        for sheet in sheets.values():
            sheet['credit_valid'] = bool(sheet['credit_id']) and valid_credit(db, sheet)
        for item in db.execute('SELECT * FROM payroll_items ORDER BY sheet_id,position'):
            sheets[item['sheet_id']]['items'].append(dict(item))
        return {'sheets': list(sheets.values())}


@router.get('/credits')
def credits():
    with connection() as db:
        return {'links': {s['credit_id']: s['id'] for s in db.execute(
            'SELECT * FROM payroll_sheets WHERE credit_id IS NOT NULL AND replaced_by IS NULL') if valid_credit(db, s)}}


@router.get('/{sheet_id}/pdf')
def original(sheet_id: int):
    with connection() as db:
        row = db.execute('SELECT original FROM payroll_batches WHERE id=?', (sheet_id,)).fetchone()
        if not row:
            raise HTTPException(404, 'Folha não encontrada.')
        return Response(row[0], media_type='application/pdf', headers={
            'Content-Disposition': f'inline; filename="folha-{sheet_id}.pdf"', 'Cache-Control': 'no-store'})


class Reconciliation(BaseModel):
    account_id: str
    credit_id: str | None = None
    version: int


@router.put('/{sheet_id}/credit')
def reconcile(sheet_id: int, decision: Reconciliation):
    with connection(True) as db:
        sheet = db.execute('SELECT * FROM payroll_sheets WHERE id=?', (sheet_id,)).fetchone()
        if not sheet or sheet['replaced_by'] or sheet['version'] != decision.version:
            raise HTTPException(409, 'A folha mudou. Atualize o histórico.')
        validate_account(db, decision.account_id)
        if decision.credit_id:
            proposed = dict(sheet) | decision.model_dump()
            if not valid_credit(db, proposed):
                raise HTTPException(422, 'Confira a conta e o crédito confirmado de mesmo valor líquido.')
            other = db.execute('SELECT id FROM payroll_sheets WHERE credit_id=? AND replaced_by IS NULL AND id<>?',
                               (decision.credit_id, sheet_id)).fetchone()
            if other:
                raise HTTPException(409, 'Esse crédito já está vinculado a outra folha.')
        db.execute('UPDATE payroll_sheets SET account_id=?, credit_id=?, version=version+1 WHERE id=?',
                   (decision.account_id, decision.credit_id, sheet_id))
        return {'id': sheet_id}

class ItemUpdate(Classification):
    version: int


@router.put('/{sheet_id}/items/{position}')
def classify_item(sheet_id: int, position: int, decision: ItemUpdate):
    with connection(True) as db:
        row = db.execute('''SELECT i.*, s.version, s.employer, s.replaced_by FROM payroll_items i
            JOIN payroll_sheets s ON s.id=i.sheet_id WHERE i.sheet_id=? AND position=?''',
                         (sheet_id, position)).fetchone()
        if not row or row['replaced_by'] or row['version'] != decision.version:
            raise HTTPException(409, 'A folha mudou. Atualize o histórico.')
        validate_classification(db, row, decision)
        values = dict(row) | decision.model_dump()
        db.execute('''UPDATE payroll_items SET alias=:alias, category_id=:category_id, loan_id=:loan_id
                      WHERE sheet_id=:sheet_id AND position=:position''', values)
        update_catalog(db, values)
        db.execute('UPDATE payroll_sheets SET version=version+1 WHERE id=?', (sheet_id,))
        return {'id': sheet_id}
