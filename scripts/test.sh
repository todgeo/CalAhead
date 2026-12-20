#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/swift_env.sh
"$SWIFT_BIN" test "${SWIFT_OPTIONS[@]}" "$@"
