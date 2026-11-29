#!/bin/bash
set -u

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$PROJECT_DIR"

echo "========================================"
echo " Talk Transcriber - Instalador"
echo "========================================"
echo
echo "Este processo instala dependências, baixa o modelo Whisper,"
echo "compila o servidor e o plugin VST3 e instala o plugin no macOS."
echo

if [ "$(uname -s)" != "Darwin" ]; then
  echo "Erro: este instalador funciona somente no macOS."
  read -r -p "Pressione Enter para fechar..." _
  exit 1
fi

if ! command -v bash >/dev/null 2>&1; then
  echo "Erro: bash não foi encontrado."
  read -r -p "Pressione Enter para fechar..." _
  exit 1
fi

chmod +x "$PROJECT_DIR/install-macos.sh"

if "$PROJECT_DIR/install-macos.sh"; then
  echo
  echo "========================================"
  echo " Instalação concluída com sucesso!"
  echo "========================================"
  echo
  echo "Agora você pode abrir Talk Transcriber.command"
  echo "para iniciar o servidor e o dashboard."
  read -r -p "Pressione Enter para fechar..." _
  exit 0
else
  STATUS=$?
  echo
  echo "A instalação falhou (código $STATUS)."
  echo "Corrija o problema indicado acima e execute este instalador novamente."
  read -r -p "Pressione Enter para fechar..." _
  exit "$STATUS"
fi
