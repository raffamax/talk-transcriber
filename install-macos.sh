#!/bin/bash
set -Eeuo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
DEPS_DIR="${TALK_TRANSCRIBER_DEPS_DIR:-$HOME}"
JUCE_DIR="${JUCE_DIR:-$DEPS_DIR/JUCE}"
WHISPER_DIR="${WHISPER_DIR:-$DEPS_DIR/whisper.cpp}"
IXWEBSOCKET_DIR="${IXWEBSOCKET_DIR:-$DEPS_DIR/ixwebsocket}"
MODEL_PATH="$PROJECT_DIR/models/ggml-small.bin"
NODE_VERSION="22.23.5"
NODE_PKG_SHA256="89fadefd7798158d8990ca9ed7dbb58f8ca7593adb92fe3da8a445db99415533"

STEP=""
log() { STEP="$1"; printf '\n==> %s\n' "$STEP"; }
fail() { printf '\nErro: %s\n' "$1" >&2; exit 1; }
trap 'printf "\nFalha na etapa: %s (linha %s).\n" "$STEP" "$LINENO" >&2' ERR

[[ "$(uname -s)" == "Darwin" ]] || fail "este instalador funciona somente no macOS"

log "1/8 — Verificando Xcode Command Line Tools e CMake"
if ! xcrun --find clang >/dev/null 2>&1; then
  xcode-select --install || true
  fail "conclua a instalação do Xcode Command Line Tools e abra o instalador novamente"
fi

export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
cmake_available() {
  cmake --version 2>/dev/null | awk 'NR == 1 {
    split($3, version, ".")
    if (version[1] > 3 || (version[1] == 3 && version[2] >= 22)) found = 1
  } END { exit !found }'
}
if ! cmake_available; then
  if ! command -v brew >/dev/null 2>&1; then
    brew_install="$(curl --fail --silent --show-error --location \
      https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    /bin/bash -c "$brew_install"
  fi
  if brew list --versions cmake >/dev/null 2>&1; then
    brew upgrade cmake
  else
    brew install cmake
  fi
  cmake_available || fail "CMake 3.22 ou superior não foi encontrado"
fi
CMAKE="$(command -v cmake)"

global_node_ready() {
  [[ "$(/usr/local/bin/node -p 'process.versions.node.split(".")[0]' 2>/dev/null)" == 22 ]] &&
    [[ -x /usr/local/bin/npm ]]
}

log "2/8 — Instalando Node.js 22 globalmente"
if ! global_node_ready; then
  NODE_PKG_DIR="$(mktemp -d -t talk-transcriber-node22)"
  NODE_PKG="$NODE_PKG_DIR/node-v$NODE_VERSION.pkg"
  trap 'rm -f "$NODE_PKG"; rmdir "$NODE_PKG_DIR"' EXIT
  curl -fL --retry 3 --progress-bar "https://nodejs.org/dist/v$NODE_VERSION/node-v$NODE_VERSION.pkg" -o "$NODE_PKG"
  printf '%s  %s\n' "$NODE_PKG_SHA256" "$NODE_PKG" | shasum -a 256 -c -
  /usr/bin/sudo /usr/sbin/installer -pkg "$NODE_PKG" -target /
  global_node_ready || fail "o Node.js 22 global não foi encontrado em /usr/local/bin"
fi
export PATH="/usr/local/bin:$PATH"

clone_if_missing() {
  local repository="$1"
  local destination="$2"
  shift 2
  if [[ -d "$destination/.git" ]]; then
    printf 'Já existe: %s\n' "$destination"
  elif [[ -e "$destination" ]]; then
    fail "o caminho existe, mas não é um checkout Git válido: $destination"
  else
    mkdir -p "$(dirname "$destination")"
    git clone --depth 1 "$@" "$repository" "$destination"
  fi
}

log "3/8 — Baixando dependências externas"
clone_if_missing https://github.com/juce-framework/JUCE.git "$JUCE_DIR" --branch 9.0.6
clone_if_missing https://github.com/ggerganov/whisper.cpp.git "$WHISPER_DIR" --branch v1.9.6
clone_if_missing https://github.com/machinezone/IXWebSocket.git "$IXWEBSOCKET_DIR"

log "4/8 — Baixando o modelo Whisper"
mkdir -p "$PROJECT_DIR/models"
if [[ -s "$MODEL_PATH" ]]; then
  printf 'Já existe: %s\n' "$MODEL_PATH"
else
  curl -fL --retry 3 --progress-bar \
    "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small.bin" \
    -o "$MODEL_PATH.download"
  mv "$MODEL_PATH.download" "$MODEL_PATH"
fi

log "5/8 — Configurando e compilando o servidor"
cd "$PROJECT_DIR"
"$CMAKE" -S . -B build-runtime \
  -DCMAKE_BUILD_TYPE=Release \
  -DWHISPER_DIR="$WHISPER_DIR" \
  -DIXWEBSOCKET_DIR="$IXWEBSOCKET_DIR" \
  -DTALK_TRANSCRIBER_BUILD_PLUGIN=OFF \
  -DTALK_TRANSCRIBER_BUILD_SERVER=ON \
  -DTALK_TRANSCRIBER_BUILD_TESTS=OFF
"$CMAKE" --build build-runtime --target talk-transcriber-server --parallel 2 --verbose

log "6/8 — Configurando e compilando o VST3 universal"
"$CMAKE" -S . -B build-universal \
  -DCMAKE_BUILD_TYPE=Release \
  -DJUCE_DIR="$JUCE_DIR" \
  -DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
  -DTALK_TRANSCRIBER_BUILD_PLUGIN=ON \
  -DTALK_TRANSCRIBER_BUILD_SERVER=OFF \
  -DTALK_TRANSCRIBER_BUILD_TESTS=OFF
"$CMAKE" --build build-universal --target TalkCapture_VST3 --parallel 2 --verbose

log "7/8 — Instalando dependências do dashboard"
npm ci

log "8/8 — Verificando o servidor e o dashboard"
[[ -x build-runtime/server/talk-transcriber-server ]] || fail "servidor não encontrado após o build"
[[ -x node_modules/.bin/next || -x web/node_modules/.bin/next ]] || fail "Next.js não encontrado após npm ci"

cat <<EOF

Instalação concluída.
O VST3 foi instalado pelo postinstall do npm.

Servidor:
  npm run server

Dashboard:
  npm run web

Dependências externas:
  JUCE=$JUCE_DIR
  whisper.cpp=$WHISPER_DIR
  IXWebSocket=$IXWEBSOCKET_DIR
EOF
