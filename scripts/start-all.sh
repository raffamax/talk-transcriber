#!/bin/sh
set -eu

PROJECT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SERVER="$PROJECT_DIR/scripts/start-server.sh"
WEB="$PROJECT_DIR/scripts/start-dashboard.sh"

if [ ! -x "$PROJECT_DIR/build-runtime/server/talk-transcriber-server" ]; then
  echo "Erro: servidor não compilado: build-runtime/server/talk-transcriber-server" >&2
  echo "Execute ./install-macos.sh neste computador antes de usar o launcher." >&2
  exit 1
fi

if [ ! -x "$PROJECT_DIR/node_modules/.bin/next" ] && [ ! -x "$PROJECT_DIR/web/node_modules/.bin/next" ]; then
  echo "Erro: dependências do dashboard não instaladas." >&2
  echo "Execute npm install neste computador antes de usar o launcher." >&2
  exit 1
fi

cleanup() {
  trap - INT TERM EXIT
  [ -n "${WEB_PID:-}" ] && kill "$WEB_PID" 2>/dev/null || true
  [ -n "${SERVER_PID:-}" ] && kill "$SERVER_PID" 2>/dev/null || true
  wait 2>/dev/null || true
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

echo "Iniciando servidor..."
"$SERVER" &
SERVER_PID=$!

echo "Iniciando dashboard..."
"$WEB" &
WEB_PID=$!

echo "Talk Transcriber ativo. O dashboard será aberto em http://localhost:3000."
echo "Pressione Ctrl+C para encerrar servidor e dashboard."
while kill -0 "$SERVER_PID" 2>/dev/null && kill -0 "$WEB_PID" 2>/dev/null; do
  sleep 1
done
if kill -0 "$SERVER_PID" 2>/dev/null; then
  wait "$WEB_PID"
else
  wait "$SERVER_PID"
fi
