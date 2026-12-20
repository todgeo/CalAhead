#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/swift_env.sh
mkdir -p .build/tools
xcrun swiftc -swift-version 6 scripts/install_dev.swift -o .build/tools/install-dev
python3 scripts/install_dev.py "$@"
