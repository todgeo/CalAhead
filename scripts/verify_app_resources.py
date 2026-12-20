#!/usr/bin/env python3
"""Check SwiftPM runtime resource lookup without falling back to the checkout."""
from pathlib import Path
import sys


def verify(app):
    resources = Path(app) / 'Contents' / 'Resources'
    bundles = list(resources.glob('*.bundle'))
    assert any(p.name == 'KeyboardShortcuts_KeyboardShortcuts.bundle' for p in bundles), 'Missing shortcut resources'
    for bundle in bundles:
        metadata = bundle / 'Contents/Info.plist' if (bundle / 'Contents').is_dir() else bundle / 'Info.plist'
        root = bundle / 'Contents/Resources' if (bundle / 'Contents').is_dir() else bundle
        assert metadata.is_file(), f'Missing resource bundle metadata: {bundle}'
        assert (root / 'en.lproj' / 'Localizable.strings').is_file(), f'Missing shortcut localization: {bundle}'


if __name__ == '__main__':
    verify(Path(sys.argv[1]))
