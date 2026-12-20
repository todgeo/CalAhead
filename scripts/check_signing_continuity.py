#!/usr/bin/env python3
"""Verify that different local builds satisfy the same certificate identity."""
import shutil
import subprocess
import tempfile
from pathlib import Path
from signing_identity import choose


def main():
    identity = choose('development', {}, Path(__file__).resolve().parents[1] / 'Config/local-signing.json')
    if identity == '-':
        raise RuntimeError('Set up a local signing certificate first')
    identifier = 'io.github.todgeo.CalAhead.dev'
    with tempfile.TemporaryDirectory(prefix='calahead-identity-check-') as directory:
        requirements, hashes = [], []
        for binary in ('echo', 'cat'):
            path = Path(directory) / binary
            # System executables carry protected flags that cannot be copied.
            shutil.copy('/bin/' + binary, path)
            subprocess.run(['codesign', '--force', '--sign', identity, '--identifier', identifier,
                            '--timestamp=none', str(path)], check=True, capture_output=True)
            result = subprocess.run(['codesign', '-d', '-r-', '--verbose=4', str(path)],
                                    check=True, capture_output=True, text=True)
            details = result.stdout + result.stderr
            requirements.append(next(line for line in details.splitlines() if line.startswith('designated => ')))
            hashes.append(next(line for line in details.splitlines() if line.startswith('CDHash=')))
            if len(requirements) == 2:
                requirement = requirements[0].removeprefix('designated => ')
                subprocess.run(['codesign', '--verify', '--strict', '-R', '=' + requirement, str(path)], check=True)
        assert hashes[0] != hashes[1], 'Fixtures must have different code hashes'
        assert requirements[0] == requirements[1], 'Signing identity changed between builds'
        assert 'cdhash' not in requirements[0], 'Identity is still tied to one executable hash'
        print('Different executables have the same certificate-based identity and satisfy the same requirement.')
        print(requirements[0])


if __name__ == '__main__':
    main()
