#!/usr/bin/env python3
"""Generate the app metadata before Xcode processes/signs the bundle."""
import plistlib
import subprocess
import sys
from pathlib import Path
from configure_bundle import configure

root = Path(__file__).resolve().parents[1]
channel, output = sys.argv[1:]
info = configure(plistlib.loads((root / 'Resources/Info.plist').read_bytes()), channel)
revision = subprocess.run(['git', '-C', str(root), 'rev-parse', '--short=12', 'HEAD'], capture_output=True, text=True)
info['SourceRevision'] = revision.stdout.strip() or 'source-archive'
info['SourceModified'] = bool(subprocess.run(['git', '-C', str(root), 'status', '--porcelain'], capture_output=True, text=True).stdout)
info['BuildToolchain'] = subprocess.check_output(['xcodebuild', '-version'], text=True).strip().replace('\n', ' · ')
path = Path(output)
path.parent.mkdir(parents=True, exist_ok=True)
path.write_bytes(plistlib.dumps(info))
