#!/usr/bin/env bash
# Produce a standalone Apple Silicon ZIP without touching an installed app.
set -euo pipefail
cd "$(dirname "$0")/.."
CALAHEAD_CODESIGN_IDENTITY=- scripts/build_app.sh
output="$PWD/.build/distribution/public"
mkdir -p "$output"
stage="$(mktemp -d "$output/package.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/CalAhead.app"
ditto --noextattr --norsrc ".build/distribution/development/CalAhead Dev.app" "$app"
python3 - "$app/Contents/Info.plist" <<'PY'
import plistlib
import sys
from pathlib import Path
from scripts.configure_bundle import configure

path = Path(sys.argv[1])
info = configure(plistlib.loads(path.read_bytes()), 'public')
path.write_bytes(plistlib.dumps(info))
PY
cp LICENSE "$app/Contents/Resources/LICENSE.txt"
# The hardened runtime keeps other programs from loading code into CalAhead and using its
# Calendar access. It blocks calendars unless the entitlement is present.
codesign --force --sign - --timestamp=none --options runtime --entitlements Config/public.entitlements "$app"
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Contents/Info.plist")
archive="CalAhead-$version-arm64.zip"
ditto -c -k --norsrc --keepParent "$app" "$stage/$archive"
ditto -x -k "$stage/$archive" "$stage/unpacked"
unpacked="$stage/unpacked/CalAhead.app"
python3 scripts/verify_app_resources.py "$unpacked"
python3 scripts/verify_app.py "$unpacked" public
[[ "$(lipo -archs "$unpacked/Contents/MacOS/CalAhead")" == arm64 ]]
mv "$stage/$archive" "$output/$archive"
shasum -a 256 "$output/$archive"
