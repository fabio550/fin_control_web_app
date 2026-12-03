#!/usr/bin/env bash
#
# Fin Control — sobe/REINICIA o backend e abre o Flutter Web no Chromium.
#
# Uso:
#   ./dev.sh              # mata o backend antigo, sobe um novo e abre o Flutter
#   PORT=8001 ./dev.sh    # usa outra porta (útil se a 8000 estiver travada)
#
# É idempotente: pode rodar de novo a qualquer momento (mata e reinicia).
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PORT="${PORT:-8000}"
BASE_URL="http://127.0.0.1:${PORT}"
LOG="$ROOT/backend/.data/uvicorn.log"
PID_FILE="$ROOT/backend/.data/uvicorn.pid"

echo "==> [1/3] Parando backend antigo na porta ${PORT}..."

# 1. PID registrado por este script.
if [ -f "$PID_FILE" ]; then
  kill "$(cat "$PID_FILE")" 2>/dev/null || true
  rm -f "$PID_FILE"
fi

# 2. Qualquer uvicorn deste projeto (cobre processos iniciados por outros meios).
pkill -f "uvicorn app.main:app" 2>/dev/null || true

# 3. Libera a porta explicitamente (cobre processos de outro namespace/PID).
if command -v fuser >/dev/null 2>&1; then
  fuser -k "${PORT}/tcp" 2>/dev/null || true
fi

sleep 1

echo "==> [2/3] Iniciando backend em ${BASE_URL} (log: ${LOG})..."
mkdir -p "$ROOT/backend/.data"
(
  cd "$ROOT/backend"
  nohup .venv/bin/python -m uvicorn app.main:app \
    --host 127.0.0.1 --port "$PORT" \
    > "$LOG" 2>&1 &
  echo $! > "$PID_FILE"
)

# Aguarda o backend responder em /health.
ready=0
for _ in $(seq 1 60); do
  if curl -fsS "${BASE_URL}/health" >/dev/null 2>&1; then
    ready=1
    break
  fi
  sleep 0.5
done

if [ "$ready" != "1" ]; then
  echo "ERRO: o backend não respondeu em ${BASE_URL}/health." >&2
  echo "Últimas linhas do log:" >&2
  tail -n 30 "$LOG" >&2 || true
  exit 1
fi

echo "==> [3/3] Backend OK (${BASE_URL}/health). Subindo Flutter Web no Chromium..."
cd "$ROOT"
exec ./flutter run -d chrome --dart-define=API_BASE_URL="${BASE_URL}"
