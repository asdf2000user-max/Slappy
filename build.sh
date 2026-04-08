#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
BUILD_DIR="$ROOT_DIR/.build"
MODULE_CACHE="$BUILD_DIR/ModuleCache"
BIN_DIR="$BUILD_DIR/bin"
SDK_PATH="/Library/Developer/CommandLineTools/SDKs/MacOSX15.4.sdk"

if [[ ! -d "$SDK_PATH" ]]; then
  SDK_PATH="$(xcrun --show-sdk-path)"
fi

mkdir -p "$MODULE_CACHE" "$BIN_DIR"

export SDKROOT="$SDK_PATH"
export CLANG_MODULE_CACHE_PATH="$MODULE_CACHE"

swiftc \
  -sdk "$SDK_PATH" \
  -module-cache-path "$MODULE_CACHE" \
  -framework AppKit \
  -framework AVFoundation \
  -framework IOKit \
  "$ROOT_DIR"/Sources/Slappy/*.swift \
  -o "$BIN_DIR/Slappy"

echo "Built $BIN_DIR/Slappy"
