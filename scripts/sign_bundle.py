#!/usr/bin/env python3
import subprocess
import sys
from pathlib import Path
app = Path(sys.argv[1])
identity = sys.argv[2]
channel = sys.argv[3] if len(sys.argv) > 3 else 'development'
flags = ['--force', '--sign', identity]
if channel != 'development':
    flags += ['--options', 'runtime', '--timestamp']
else:
    # Local certificates have no Apple Team ID; hardened library validation
    # would reject the embedded frameworks. Local builds need no timestamp server.
    flags += ['--timestamp=none']
# Sign nested code from the inside out; preserve framework symlinks.
frameworks = app / 'Contents' / 'Frameworks'
for path in sorted(frameworks.rglob('*'), key=lambda p: len(p.parts), reverse=True):
    if path.is_symlink():
        continue
    if path.is_file():
        kind = subprocess.check_output(['file', '-b', str(path)], text=True)
        if 'Mach-O' in kind:
            subprocess.run(['codesign', *flags, str(path)], check=True)
    elif path.suffix in ('.xpc', '.app', '.framework'):
        subprocess.run(['codesign', *flags, str(path)], check=True)
subprocess.run(['codesign', *flags, str(app)], check=True)
