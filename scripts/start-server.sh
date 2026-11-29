#!/bin/sh
set -eu

PROJECT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
if [ "$#" -gt 0 ]; then
  MODEL_PATH=$1
elif [ -f "$PROJECT_DIR/models/ggml-medium.bin" ]; then
  MODEL_PATH="$PROJECT_DIR/models/ggml-medium.bin"
else
  MODEL_PATH="$PROJECT_DIR/models/ggml-small.bin"
fi
exec "$PROJECT_DIR/build-runtime/server/talk-transcriber-server" \
  --model "$MODEL_PATH" --cpu --verbose
