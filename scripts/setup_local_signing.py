#!/usr/bin/env python3
"""Create a stable local development identity in the login Keychain, once."""
import hashlib
import json
import os
import secrets
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CONFIG = ROOT / 'Config/local-signing.json'
NAME = 'CalAhead Local Development'


def run(*args):
    result = subprocess.run(args, capture_output=True)
    if result.returncode:
        raise RuntimeError(f'{args[0]} failed: {result.stderr.decode().strip()}')
    return result.stdout


def main():
    if CONFIG.exists():
        print('Local signing is already configured; retaining the existing certificate.')
        return
    keychain = run('security', 'default-keychain', '-d', 'user').decode().strip().strip('"')
    existing = subprocess.run(['security', 'find-certificate', '-c', NAME, '-p', keychain], capture_output=True)
    if existing.returncode == 0:
        certificate = existing.stdout
    else:
        # Temporary private material is readable only by this user and removed
        # after import. The persistent private key lives only in the Keychain.
        old_mask = os.umask(0o077)
        try:
            with tempfile.TemporaryDirectory(prefix='calahead-signing-') as directory:
                temporary = Path(directory)
                key, cert, package = [temporary / name for name in ('key.pem', 'cert.pem', 'identity.p12')]
                password = secrets.token_hex(32)
                run('openssl', 'req', '-new', '-x509', '-newkey', 'rsa:3072', '-noenc',
                    '-keyout', str(key), '-out', str(cert), '-days', '3650',
                    '-subj', f'/CN={NAME}/', '-addext', 'basicConstraints=critical,CA:FALSE',
                    '-addext', 'keyUsage=critical,digitalSignature', '-addext', 'extendedKeyUsage=codeSigning')
                run('openssl', 'pkcs12', '-export', '-inkey', str(key), '-in', str(cert),
                    '-out', str(package), '-name', NAME, '-passout', f'pass:{password}',
                    '-keypbe', 'PBE-SHA1-3DES', '-certpbe', 'PBE-SHA1-3DES', '-macalg', 'sha1')
                run('security', 'import', str(package), '-k', keychain, '-P', password, '-T', '/usr/bin/codesign')
                certificate = cert.read_bytes()
        finally:
            os.umask(old_mask)
    der = subprocess.run(['openssl', 'x509', '-outform', 'DER'], input=certificate, check=True, capture_output=True).stdout
    fingerprint = hashlib.sha1(der).hexdigest().upper()
    CONFIG.write_text(json.dumps({'identitySHA1': fingerprint, 'name': NAME}, indent=2) + '\n')
    print(f'Pinned local development certificate: {NAME} ({fingerprint})')


if __name__ == '__main__':
    main()
