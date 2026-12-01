#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
OUTPUT_DIR="${1:-$PROJECT_DIR/dist}"
DMG_NAME="Talk Transcriber Installer"

[[ "$(uname -s)" == "Darwin" ]] || {
  printf 'Erro: o DMG só pode ser criado no macOS.\n' >&2
  exit 1
}

mkdir -p "$OUTPUT_DIR"
WORK_DIR="$(mktemp -d "$OUTPUT_DIR/.talk-transcriber.XXXXXX")"
trap 'rm -rf "$WORK_DIR"' EXIT
VOLUME="$WORK_DIR/volume"
PAYLOAD="$VOLUME/Instalacao"
APP="$PAYLOAD/Talk Transcriber.app"
mkdir -p "$PAYLOAD/projeto/web" "$APP/Contents/MacOS"

cd "$PROJECT_DIR"
cp 'Talk Transcriber Installer.command' "$VOLUME/"
cp CMakeLists.txt README.md package.json package-lock.json install-macos.sh \
  'Talk Transcriber.command' start "$PAYLOAD/projeto/"
cp -R plugin protocol scripts server tests "$PAYLOAD/projeto/"
cp web/{next-env.d.ts,next.config.ts,package.json,package-lock.json,tsconfig.json} "$PAYLOAD/projeto/web/"
cp -R web/src "$PAYLOAD/projeto/web/"
chmod +x "$VOLUME/Talk Transcriber Installer.command"

# O instalador é o único comando que deve ser aberto diretamente no DMG.
# O launcher fica dentro do payload e só é usado depois da instalação.
printf '%s\n' 'Abra “Talk Transcriber Installer.command” para instalar.' > "$VOLUME/LEIA-ME.txt"

cp packaging/macos/Info.plist "$APP/Contents/"
xcrun clang -arch arm64 -arch x86_64 -mmacosx-version-min=11.0 -fobjc-arc \
  -framework AppKit packaging/macos/Launcher.m -o "$APP/Contents/MacOS/TalkTranscriber"
plutil -lint "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"

hdiutil create -volname "$DMG_NAME" -srcfolder "$VOLUME" \
  -format UDZO "$WORK_DIR/$DMG_NAME.dmg"
hdiutil verify "$WORK_DIR/$DMG_NAME.dmg"
mv -f "$WORK_DIR/$DMG_NAME.dmg" "$OUTPUT_DIR/$DMG_NAME.dmg"
printf '\nDMG criado em: %s\n' "$OUTPUT_DIR/$DMG_NAME.dmg"
