#!/usr/bin/env python3
"""Refuse a release ZIP that wasn't built from one clean, known commit."""
import plistlib
import sys
import zipfile


def validate(info, commit):
    revision = info.get('SourceRevision', '')
    if len(revision) < 12 or not commit.startswith(revision):
        raise ValueError(f'The app names revision {revision or "none"}, not {commit[:12]}')
    if info.get('SourceModified') is not False:
        raise ValueError('The app was built with uncommitted changes')


if __name__ == '__main__':
    with zipfile.ZipFile(sys.argv[1]) as archive:
        validate(plistlib.loads(archive.read('CalAhead.app/Contents/Info.plist')), sys.argv[2])
    print(f'Built from {sys.argv[2]} without local changes.')
