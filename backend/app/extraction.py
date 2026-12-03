"""Offline extraction. Documents only exist in a private temporary directory."""
from dataclasses import dataclass
from pathlib import Path
import os
import re
import shutil
import subprocess
import tempfile

import pikepdf

MAX_BYTES = 20 * 1024 * 1024
MAX_PAGES = 30
MAX_TEXT = 250_000


class DocumentError(Exception):
    pass


class PasswordRequired(DocumentError):
    """The PDF is encrypted and needs a user password to be read."""


@dataclass
class ExtractedText:
    text: str
    pages: int
    ocr_pages: int


def _run(command: list[str], timeout: int = 45) -> str:
    if not shutil.which(command[0]):
        raise DocumentError(f'Ferramenta local ausente: {command[0]}. Consulte a instalação do backend.')
    try:
        result = subprocess.run(command, capture_output=True, timeout=timeout, check=True)
        return result.stdout.decode('utf-8', errors='replace')
    except subprocess.TimeoutExpired as error:
        raise DocumentError('A leitura demorou demais. Divida o documento em arquivos menores.') from error
    except subprocess.CalledProcessError as error:
        raise DocumentError('Não foi possível processar o documento. Verifique se está legível e sem senha.') from error


def _ocr(path: Path) -> str:
    command = ['tesseract', str(path), 'stdout', '-l', 'por+eng', '--psm', '3']
    tessdata = os.environ.get('TESSDATA_PREFIX')
    if not tessdata:
        local = Path(__file__).resolve().parents[1] / '.tessdata'
        if local.exists():
            command += ['--tessdata-dir', str(local)]
    return _run(command)


def _readable_pdf(pdf: Path, password: str) -> Path:
    """Return a readable PDF path, decrypting with pikepdf when necessary.

    Raises PasswordRequired when a user password is missing or wrong. Non-pikepdf
    failures fall back to the original path so the poppler tools can report their
    own specific error.
    """
    try:
        with pikepdf.open(pdf) as opened:
            if not opened.is_encrypted:
                return pdf
            decrypted = pdf.with_name('document-decrypted.pdf')
            opened.save(decrypted)
            return decrypted
    except pikepdf.PasswordError:
        pass
    except Exception:
        return pdf
    if not password:
        raise PasswordRequired(
            'Este documento está protegido por senha. Informe a senha da fatura para abri-lo.')
    try:
        with pikepdf.open(pdf, password=password) as opened:
            decrypted = pdf.with_name('document-decrypted.pdf')
            opened.save(decrypted)
            return decrypted
    except pikepdf.PasswordError:
        raise PasswordRequired(
            'Senha incorreta. Verifique a senha da fatura e tente novamente.') from None
    except Exception:
        return pdf


def extract_document(data: bytes, password: str = '') -> ExtractedText:
    if not data or len(data) > MAX_BYTES:
        raise DocumentError('Selecione um documento de até 20 MB.')
    is_pdf = data.startswith(b'%PDF-')
    is_image = data.startswith(b'\x89PNG\r\n\x1a\n') or data.startswith(b'\xff\xd8\xff')
    if not is_pdf and not is_image:
        raise DocumentError('Formato inválido. Use PDF, PNG ou JPG.')
    with tempfile.TemporaryDirectory(prefix='fin-control-') as directory:
        root = Path(directory)
        if is_image:
            image = root / ('document.png' if data.startswith(b'\x89PNG') else 'document.jpg')
            image.write_bytes(data)
            text = _ocr(image)
            if not text.strip():
                raise DocumentError('Nenhum texto foi reconhecido. Tente uma foto mais nítida, sem cortes ou reflexos.')
            if len(text) > MAX_TEXT:
                raise DocumentError('O documento contém texto demais. Divida em arquivos menores.')
            return ExtractedText(text, 1, 1)
        pdf = root / 'document.pdf'
        pdf.write_bytes(data)
        pdf = _readable_pdf(pdf, password)
        info = _run(['pdfinfo', str(pdf)])
        match = re.search(r'^Pages:\s+(\d+)', info, re.MULTILINE)
        if not match:
            raise DocumentError('Não foi possível identificar as páginas do PDF.')
        pages = int(match[1])
        if not 1 <= pages <= MAX_PAGES:
            raise DocumentError(f'Use um PDF com até {MAX_PAGES} páginas.')
        texts: list[str] = []
        ocr_pages = 0
        total = 0
        for page in range(1, pages + 1):
            text = _run(['pdftotext', '-layout', '-f', str(page), '-l', str(page), str(pdf), '-'])
            # Each page is checked independently, supporting mixed scanned/digital PDFs.
            if len(re.sub(r'\s', '', text)) < 20:
                prefix = root / f'page-{page}'
                _run(['pdftoppm', '-f', str(page), '-l', str(page), '-singlefile', '-scale-to', '2400', '-png', str(pdf), str(prefix)])
                text = _ocr(prefix.with_suffix('.png'))
                ocr_pages += 1
            total += len(text)
            if total > MAX_TEXT:
                raise DocumentError('O documento contém texto demais. Divida em arquivos menores.')
            texts.append(text)
        combined = '\n'.join(texts)
        if not combined.strip():
            raise DocumentError('Nenhum texto foi reconhecido no documento.')
        return ExtractedText(combined, pages, ocr_pages)
