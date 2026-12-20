#!/usr/bin/env python3
"""Choose an explicit or locally pinned signing identity without silent downgrade."""
import json
import os
import re
import sys
from pathlib import Path


def choose(channel, environment, config_path):
    explicit = environment.get('CALAHEAD_CODESIGN_IDENTITY') or environment.get('MENUBAR_CODESIGN_IDENTITY')
    if explicit:
        return explicit
    if channel == 'development' and Path(config_path).exists():
        config = json.loads(Path(config_path).read_text())
        fingerprint = config.get('identitySHA1', '')
        if not re.fullmatch(r'[0-9A-Fa-f]{40}', fingerprint):
            raise ValueError('Invalid pinned local signing certificate')
        return fingerprint
    return '-'


if __name__ == '__main__':
    print(choose(sys.argv[1], os.environ, 'Config/local-signing.json'))
