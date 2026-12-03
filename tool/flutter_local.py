"""Run Flutter with the local OCR API for this project."""
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import time
import urllib.request

ROOT = Path(__file__).resolve().parent.parent


def healthy():
    try:
        with urllib.request.urlopen('http://127.0.0.1:8000/health', timeout=1) as response:
            if json.load(response).get('mode') != 'local_ocr':
                return False
        with urllib.request.urlopen('http://127.0.0.1:8000/finance/state', timeout=5) as response:
            state = json.load(response)
            return isinstance(state.get('tables'), dict) and 'revision' in state
    except (OSError, ValueError):
        return False


def main():
    sdk = next((str(Path(directory) / 'flutter')
                for directory in os.get_exec_path()
                if (Path(directory) / 'flutter').is_file()
                and os.access(Path(directory) / 'flutter', os.X_OK)
                and (Path(directory) / 'flutter').resolve() != ROOT / 'flutter'), None)
    if sdk is None:
        sys.exit('Flutter SDK não encontrado no PATH.')
    if len(sys.argv) < 2 or sys.argv[1] != 'run':
        return subprocess.call([sdk, *sys.argv[1:]], cwd=ROOT)

    backend = None
    frontend = None

    def interrupted(signum, frame):
        raise KeyboardInterrupt

    signal.signal(signal.SIGTERM, interrupted)
    try:
        if not healthy():
            python = ROOT / 'backend/.venv/bin/python'
            if not python.exists():
                sys.exit('Prepare o backend primeiro: uv sync --project backend')
            print('Iniciando OCR local em http://127.0.0.1:8000...', flush=True)
            backend = subprocess.Popen(
                [str(python), '-m', 'uvicorn', 'app.main:app',
                 '--host', '127.0.0.1', '--port', '8000'],
                cwd=ROOT / 'backend', start_new_session=True)
            deadline = time.monotonic() + 20
            while not healthy():
                if backend.poll() is not None or time.monotonic() >= deadline:
                    sys.exit('Não foi possível iniciar o OCR local na porta 8000.')
                time.sleep(0.2)
        print('Backend e banco local conectados. Iniciando Flutter...', flush=True)
        frontend = subprocess.Popen([sdk, *sys.argv[1:]], cwd=ROOT)
        return frontend.wait()
    except KeyboardInterrupt:
        return 130
    finally:
        if frontend is not None and frontend.poll() is None:
            frontend.terminate()
            frontend.wait()
        if backend is not None and backend.poll() is None:
            backend.terminate()
            try:
                backend.wait(timeout=5)
            except subprocess.TimeoutExpired:
                backend.kill()
                backend.wait()


if __name__ == '__main__':
    sys.exit(main())
