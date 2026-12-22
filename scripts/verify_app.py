#!/usr/bin/env python3
"""Validate the delivered artifact, rather than just its source configuration."""
import plistlib
import re
import subprocess
import sys
from pathlib import Path
from configure_bundle import IDENTITIES


def validate_metadata(info, channel):
    if channel not in IDENTITIES or info.get('BuildChannel') != channel:
        raise ValueError('Artifact channel does not match the requested channel')

    identifier, name = IDENTITIES[channel]
    if info.get('CFBundleIdentifier') != identifier or info.get('CFBundleName') != name or info.get('CFBundleDisplayName') != name:
        raise ValueError('Unexpected app name or bundle identity')


def validate_hardening(flags, entitlements):
    """Public builds hold Calendar access, so they must refuse injected code and still be able to ask for it."""
    if 'runtime' not in flags:
        raise ValueError('The public app is missing the hardened runtime')
    if entitlements != {'com.apple.security.personal-information.calendars': True}:
        raise ValueError('The public app must carry only the calendar entitlement')


def signature(app):
    details = subprocess.run(['codesign', '-dvv', str(app)], check=True, capture_output=True, text=True).stderr
    match = re.search(r'flags=0x[0-9a-f]+\(([^)]*)\)', details)
    raw = subprocess.run(['codesign', '-d', '--entitlements', '-', '--xml', str(app)], check=True, capture_output=True).stdout
    return (match.group(1).split(',') if match else []), (plistlib.loads(raw) if raw else {})


def verify(app, channel):
    app = Path(app)
    info = plistlib.loads((app / 'Contents/Info.plist').read_bytes())
    validate_metadata(info, channel)
    subprocess.run(['codesign', '--verify', '--deep', '--strict', str(app)], check=True)
    if channel == 'public':
        validate_hardening(*signature(app))
    binary = app / 'Contents/MacOS' / info['CFBundleExecutable']
    dependencies = subprocess.check_output(['otool', '-L', str(binary)], text=True).splitlines()[1:]
    for line in dependencies:
        path = line.strip().split(' (', 1)[0]
        if not path.startswith(('/System/Library/', '/usr/lib/', '@rpath/', '@loader_path/', '@executable_path/')):
            raise ValueError('Unbundled runtime dependency: ' + path)
    commands = subprocess.check_output(['otool', '-l', str(binary)], text=True)
    for path in re.findall(r'cmd LC_RPATH.*?path (.*?) \(offset', commands, re.S):
        if path.startswith('/') and not path.startswith(('/System/Library/', '/usr/lib/')):
            raise ValueError('Developer/build directory in artifact runpath: ' + path)
    if (app / 'Contents/Frameworks/Sparkle.framework').exists():
        raise ValueError('Stale updater in the application bundle. Rebuild from a clean checkout.')
    return info


if __name__ == '__main__':
    info = verify(sys.argv[1], sys.argv[2])
    print(f"Verified {info['CFBundleShortVersionString']} ({info['CFBundleVersion']}) · {info['BuildChannel']}")
