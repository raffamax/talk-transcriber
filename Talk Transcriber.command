#!/bin/bash
set -u

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$PROJECT_DIR"

if [ -f "$PROJECT_DIR/.installed" ]; then
  export PATH="/usr/local/bin:$PATH"
fi

if ! command -v node >/dev/null 2>&1; then
  echo "Node.js não foi encontrado. Execute ./install-macos.sh primeiro."
  read -r -p "Pressione Enter para fechar..." _
  exit 1
fi

./scripts/start-all.sh
STATUS=$?

if [ "$STATUS" -ne 0 ]; then
  echo
  echo "O Talk Transcriber não pôde ser iniciado (código $STATUS)."
  read -r -p "Pressione Enter para fechar..." _
fi

exit "$STATUS"
