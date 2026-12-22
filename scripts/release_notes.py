#!/usr/bin/env python3
"""Print GitHub release notes for one version from CHANGELOG.md."""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REPOSITORY = 'https://github.com/todgeo/CalAhead'


def changes(changelog, version):
    """Return the entry under the version's heading, without the heading."""
    match = re.search(rf'^# {re.escape(version)} — .*?\n(.*?)(?=^# |\Z)', changelog, re.M | re.S)
    if not match or not match.group(1).strip():
        raise ValueError(f'CHANGELOG.md has no entry for {version}')
    return match.group(1).strip()


def notes(changelog, version, digest):
    if not re.fullmatch(r'[0-9a-f]{64}', digest):
        raise ValueError('Expected a SHA-256 digest')
    archive = f'CalAhead-{version}-arm64.zip'
    return f'''**[Download CalAhead for Apple Silicon]({REPOSITORY}/releases/download/v{version}/{archive})** · macOS 14 or newer

Unzip the download, drag **CalAhead.app** into Applications and open it. To update, quit CalAhead and replace the old copy. Your settings carry over. macOS may ask you to allow Calendar access again.

### Homebrew

```sh
brew upgrade --cask todgeo/tap/calahead
```

### What’s new

{changes(changelog, version)}

### First launch

The app is ad hoc signed and has not been notarized by Apple. If macOS blocks launch, review the [first-launch instructions]({REPOSITORY}#first-launch). Meeting links, Join shortcuts and reminders are experimental. Keep your usual alerts enabled.

### Verify the download

GitHub Actions built this ZIP from the tagged source. With the GitHub CLI, run

```sh
gh attestation verify {archive} --repo todgeo/CalAhead
```

SHA-256

`{digest}`
'''


if __name__ == '__main__':
    print(notes((ROOT / 'CHANGELOG.md').read_text(), sys.argv[1], sys.argv[2]), end='')
