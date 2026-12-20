#!/usr/bin/env python3
"""Authorize/check one key use before attempting a whole nested signing job."""
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path


def preflight(identity):
    if identity == '-':
        return
    with tempfile.TemporaryDirectory(prefix='calahead-signing-check-') as directory:
        target = Path(directory) / 'check'
        shutil.copy('/bin/echo', target)
        try:
            subprocess.run(['codesign', '--force', '--sign', identity, '--timestamp=none', str(target)],
                           check=True, capture_output=True, timeout=30)
        except subprocess.TimeoutExpired:
            raise SystemExit('Signing preflight stopped after 30 seconds. Approve only codesign access to the selected key in Keychain, then rerun. No app bundle was replaced.')
        except subprocess.CalledProcessError:
            raise SystemExit('Signing preflight failed. Check the selected certificate/private key and Keychain access. No app bundle was replaced.')


if __name__ == '__main__':
    preflight(sys.argv[1])
