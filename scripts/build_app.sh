#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/swift_env.sh
OPTIMIZATION="${1:-release}"
[[ "$OPTIMIZATION" == release || "$OPTIMIZATION" == debug ]] || { echo 'Use release or debug.' >&2; exit 1; }
CHANNEL="${CALAHEAD_CHANNEL:-${MENUBAR_CHANNEL:-development}}"
[[ "$CHANNEL" == development ]] || { echo 'Only local development builds are supported.' >&2; exit 1; }
XCODE_CONFIGURATION=Development
APP_NAME='CalAhead Dev'
SIGNING_IDENTITY="$(python3 scripts/signing_identity.py "$CHANNEL")"
OUTPUT="$PWD/.build/distribution/$CHANNEL"
mkdir -p "$OUTPUT"
STAGING="$(mktemp -d "$OUTPUT/staging.XXXXXX")"
trap 'rm -rf "$STAGING"' EXIT
python3 scripts/signing_preflight.py "$SIGNING_IDENTITY"
python3 scripts/generate_xcode_project.py
XCODE_ARGS=(-project CalAhead.xcodeproj -scheme CalAheadApp -configuration "$XCODE_CONFIGURATION"
    -destination 'generic/platform=macOS' -derivedDataPath "$PWD/.build/xcode-$TOOLCHAIN_KEY")
LEVEL=-O; [[ "$OPTIMIZATION" != debug ]] || LEVEL=-Onone
xcodebuild "${XCODE_ARGS[@]}" build CODE_SIGNING_ALLOWED=NO "SWIFT_OPTIMIZATION_LEVEL=$LEVEL"
ditto "$PWD/.build/xcode-$TOOLCHAIN_KEY/Build/Products/$XCODE_CONFIGURATION/$APP_NAME.app" "$STAGING/$APP_NAME.app"
python3 scripts/sign_bundle.py "$STAGING/$APP_NAME.app" "$SIGNING_IDENTITY" "$CHANNEL"
python3 scripts/verify_app_resources.py "$STAGING/$APP_NAME.app"
python3 scripts/verify_app.py "$STAGING/$APP_NAME.app" "$CHANNEL"
FINAL="$OUTPUT/$APP_NAME.app"
if [[ -e "$FINAL" ]]; then mv "$FINAL" "$OUTPUT/previous-$(date +%s).app"; fi
mv "$STAGING/$APP_NAME.app" "$FINAL"
echo "Built $FINAL. Use scripts/install_dev.sh to explicitly replace the installed development app."
