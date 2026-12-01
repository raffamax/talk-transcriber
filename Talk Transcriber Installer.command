#!/bin/bash
set -euo pipefail

SOURCE_DIR="$(cd "$(dirname "$0")" && pwd)"
PAYLOAD="$SOURCE_DIR/Instalacao"
DATA_DIR="$HOME/Library/Application Support/Talk Transcriber"
APP_DESTINATION="/Applications/Talk Transcriber.app"
LOCK_DIR=""

finish() {
  local status=$?
  if [[ -n "$LOCK_DIR" ]]; then
    rmdir "$LOCK_DIR"
  fi
  if [[ "$status" -ne 0 ]]; then
    printf '\nA instalação foi interrompida (código %s). Veja a mensagem acima.\n' "$status" >&2
  fi
  if [[ -t 0 ]]; then
    read -r -p "Pressione Enter para fechar..." _ || true
  fi
}
trap finish EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

printf '\nTalk Transcriber — Instalador\n'
[[ "$(uname -s)" == Darwin ]] || { echo "Este instalador requer macOS." >&2; exit 1; }

if [[ -f "$SOURCE_DIR/install-macos.sh" ]]; then
  /bin/bash "$SOURCE_DIR/install-macos.sh"
  printf '\nAbra Talk Transcriber.command nesta pasta para iniciar.\n'
  exit 0
fi

APP_SOURCE="$PAYLOAD/Talk Transcriber.app"
PROJECT_DIR="$DATA_DIR/projeto"
[[ -f "$PAYLOAD/projeto/install-macos.sh" && -d "$APP_SOURCE" ]] || {
  echo "Abra o instalador diretamente do DMG montado." >&2
  exit 1
}
/usr/bin/codesign --verify --strict "$APP_SOURCE"

mkdir -p "$PROJECT_DIR"
if ! mkdir "$DATA_DIR/.install.lock"; then
  echo "Já existe uma instalação em andamento para este usuário." >&2
  exit 1
fi
LOCK_DIR="$DATA_DIR/.install.lock"
/usr/bin/ditto "$PAYLOAD/projeto" "$PROJECT_DIR"
/bin/bash "$PROJECT_DIR/install-macos.sh"
touch "$PROJECT_DIR/.installed"

printf '\n==> Instalando Talk Transcriber.app em /Applications\n'
admin=()
if [[ ! -w /Applications ]]; then
  admin=(/usr/bin/sudo)
fi
APP_STAGE="$("${admin[@]}" /usr/bin/mktemp -d /Applications/.talk-transcriber.XXXXXX)"
"${admin[@]}" /usr/bin/ditto "$APP_SOURCE" "$APP_STAGE/Talk Transcriber.app"
BACKUP=""
if [[ -e "$APP_DESTINATION" || -L "$APP_DESTINATION" ]]; then
  BACKUP_DIR="$(mktemp -d "$DATA_DIR/backup.XXXXXX")"
  BACKUP="$BACKUP_DIR/Talk Transcriber.app"
  "${admin[@]}" /bin/mv "$APP_DESTINATION" "$BACKUP"
fi
if ! "${admin[@]}" /bin/mv "$APP_STAGE/Talk Transcriber.app" "$APP_DESTINATION"; then
  if [[ -n "$BACKUP" ]]; then
    "${admin[@]}" /bin/mv "$BACKUP" "$APP_DESTINATION"
  fi
  exit 1
fi
"${admin[@]}" /bin/rmdir "$APP_STAGE"
printf '\nInstalação concluída. Abra Talk Transcriber na pasta Aplicativos.\n'
[[ -d "$APP_DESTINATION" ]] || {
  echo "Erro: Talk Transcriber.app não foi encontrado em /Applications após a instalação." >&2
  exit 1
}
if [[ -t 0 ]]; then
  open -R "$APP_DESTINATION" >/dev/null 2>&1 || true
fi
if [[ -n "$BACKUP" ]]; then
  printf 'Versão anterior preservada em %s\n' "$BACKUP"
fi
