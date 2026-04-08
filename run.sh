#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
BIN_PATH="$ROOT_DIR/.build/bin/Slappy"
LOG_DIR="$HOME/Library/Application Support/Slappy"
LOG_PATH="$LOG_DIR/slappy.log"

if [[ ! -x "$BIN_PATH" ]]; then
  "$ROOT_DIR/build.sh"
fi

mkdir -p "$LOG_DIR"

if [[ "${1:-}" == "--foreground" ]]; then
  exec "$BIN_PATH"
fi

nohup "$BIN_PATH" >> "$LOG_PATH" 2>&1 < /dev/null &
APP_PID=$!
disown "$APP_PID" 2>/dev/null || true

echo "Launched Slappy in background (pid $APP_PID)"
echo "Logs: $LOG_PATH"
echo "Use './run.sh --foreground' if you want logs in this terminal."
