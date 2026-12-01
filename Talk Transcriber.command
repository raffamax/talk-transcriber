#!/bin/bash
set -u

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$PROJECT_DIR"

# Arquivos .command são abertos pelo Finder com um PATH mínimo. O Node
# instalado pelo pacote oficial fica em /usr/local, enquanto instalações
# via Homebrew em Apple Silicon ficam em /opt/homebrew.
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

if [ ! -f "$PROJECT_DIR/.installed" ]; then
  echo "A instalação do Talk Transcriber não foi concluída nesta conta."
  echo "Execute Talk Transcriber Installer.command no DMG montado."
  read -r -p "Pressione Enter para fechar..." _
  exit 1
fi

if ! command -v node >/dev/null 2>&1 || ! command -v npm >/dev/null 2>&1; then
  echo "O Talk Transcriber ainda não foi instalado nesta máquina."
  echo "Execute Talk Transcriber Installer.command para concluir a instalação."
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
