import asyncio
import hashlib
import os

from fastapi import FastAPI, File, Form, HTTPException, Request, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from .extraction import DocumentError, MAX_BYTES, PasswordRequired, extract_document
from .parsing import invoice_sheet, parse_candidates
from .tabular import parse_csv, parse_ofx
from .enrichment import EnrichmentRequest, enrich
from .knowledge import Confirmation, catalog, learn
from .database import StateUpdate, RevisionConflict, load_state, save_state
from .analytics_api import router as analytics_router
from .payroll import router as payroll_router

app = FastAPI(title='Fin Control — leitura local de documentos')
# Local development only. Production must use an authenticated API behind the
# same origin; this process deliberately listens on loopback in the run command.
app.add_middleware(CORSMiddleware, allow_origin_regex=os.environ.get(
    'FRONTEND_ORIGIN_REGEX', r'http://(localhost|127\.0\.0\.1)(:\d+)?'),
    allow_methods=['GET', 'POST', 'PUT'], allow_headers=['Content-Type'])
app.include_router(analytics_router)
app.include_router(payroll_router)
_slots = asyncio.Semaphore(2)
MAX_STATE_BYTES = 8 * 1024 * 1024


@app.get('/health')
def health():
    return {'status': 'ok', 'mode': 'local_ocr',
            'cloud_ai': bool(os.environ.get('DEEPSEEK_API_KEY', '').strip())}


@app.post('/documents/extract')
async def extract(file: UploadFile = File(...), kind: str = Form('statement'), password: str = Form('')):
    if kind not in {'statement', 'invoice', 'receipt'}:
        raise HTTPException(422, 'Tipo de documento inválido.')
    data = await file.read(MAX_BYTES + 1)
    await file.close()
    if not data or len(data) > MAX_BYTES:
        raise HTTPException(413, 'Selecione um documento de até 20 MB.')
    try:
        filename = (file.filename or '').lower()
        invoice = None
        if filename.endswith('.csv') or filename.endswith('.ofx'):
            if kind == 'receipt':
                raise DocumentError('Para notas fiscais, selecione uma foto ou PDF.')
            async with _slots:
                parser = parse_csv if filename.endswith('.csv') else parse_ofx
                text, lines, warnings = await asyncio.to_thread(parser, data, kind)
            pages = ocr_pages = 0
        else:
            async with _slots:
                extracted = await asyncio.to_thread(extract_document, data, password)
            if kind == 'invoice':
                invoice, lines, warnings = invoice_sheet(extracted.text)
            else:
                lines, warnings = parse_candidates(extracted.text, kind)
            text, pages, ocr_pages = extracted.text, extracted.pages, extracted.ocr_pages
        return {'file_hash': hashlib.sha256(data).hexdigest(),
                'pages': pages, 'ocr_pages': ocr_pages,
                'text': text, 'invoice': invoice, 'lines': lines,
                'warnings': warnings}
    except PasswordRequired as error:
        return JSONResponse(status_code=422,
                            content={'detail': str(error), 'code': 'password_required'})
    except DocumentError as error:
        raise HTTPException(422, str(error)) from error


@app.post('/transactions/enrich')
async def enrich_transactions(request: EnrichmentRequest):
    ids = [line.line for line in request.lines]
    if len(ids) != len(set(ids)):
        raise HTTPException(422, 'Os identificadores dos lançamentos devem ser únicos.')
    async with _slots:
        return await asyncio.to_thread(enrich, request)


@app.get('/knowledge/counterparties')
async def counterparty_catalog():
    return {'counterparties': await asyncio.to_thread(catalog)}


@app.post('/knowledge/confirm')
async def confirm_analysis(confirmation: Confirmation):
    return await asyncio.to_thread(learn, confirmation)


@app.get('/finance/state')
async def finance_state():
    return await asyncio.to_thread(load_state)


@app.put('/finance/state')
async def update_finance_state(update: StateUpdate, request: Request):
    length = request.headers.get('content-length')
    if length and length.isdigit() and int(length) > MAX_STATE_BYTES:
        raise HTTPException(413, 'Estado financeiro acima do limite de 8 MB.')
    try:
        return await asyncio.to_thread(save_state, update)
    except RevisionConflict:
        raise HTTPException(409, 'Os dados foram alterados em outra aba. Reabra o app antes de editar novamente.')
