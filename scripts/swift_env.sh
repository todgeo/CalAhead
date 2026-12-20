#!/usr/bin/env bash
# Shared reproducible toolchain selection. Callers may choose another complete toolchain.
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEFAULT_DEVELOPER_DIR="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["developerDirectory"])' "$ROOT_DIR/Config/toolchain.json")"
export DEVELOPER_DIR="${DEVELOPER_DIR:-$DEFAULT_DEVELOPER_DIR}"
SWIFT_BIN="${CALAHEAD_SWIFT:-${MENUBAR_SWIFT:-$DEVELOPER_DIR/usr/bin/swift}}"
if [[ ! -x "$SWIFT_BIN" ]]; then SWIFT_BIN="$DEVELOPER_DIR/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift"; fi
TOOLCHAIN_KEY="$("$SWIFT_BIN" --version | shasum -a 256 | cut -c 1-12)"
BUILD_DIR="${CALAHEAD_BUILD_DIR:-$ROOT_DIR/.build/swift-$TOOLCHAIN_KEY}"
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$ROOT_DIR/.build/cache-$TOOLCHAIN_KEY/clang}"
SWIFT_OPTIONS=(--arch arm64 --disable-sandbox --scratch-path "$BUILD_DIR" --cache-path "$ROOT_DIR/.build/cache-$TOOLCHAIN_KEY/swiftpm")
