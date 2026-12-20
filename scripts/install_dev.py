#!/usr/bin/env python3
"""Explicit, verified development installation with rollback and exact-path launch."""
import argparse
import json
import os
import plistlib
import shutil
import subprocess
import tempfile
import time
from pathlib import Path
from verify_app import verify
from verify_app_resources import verify as verify_resources

ROOT = Path(__file__).resolve().parents[1]
IDENTIFIER = 'io.github.todgeo.CalAhead.dev'


def info(app):
    return plistlib.loads((app / 'Contents/Info.plist').read_bytes())


def launch_and_verify(helper, destination, metadata, receipt, enable_login):
    receipt.unlink(missing_ok=True)
    arguments = ['--installation-report', str(receipt)]
    if enable_login: arguments.append('--enable-login')
    subprocess.run([str(helper), 'launch', str(destination), *arguments], check=True)
    for _ in range(100):
        if receipt.exists(): break
        time.sleep(0.1)
    if not receipt.exists():
        raise RuntimeError('Installed app did not report startup.')
    result = json.loads(receipt.read_text())
    if result.get('path') != str(destination) or result.get('build') != metadata['CFBundleVersion']:
        raise RuntimeError('Running app does not match the installed build.')
    status = subprocess.run([str(helper), 'status'], check=True, capture_output=True, text=True)
    running = [json.loads(line) for line in status.stdout.splitlines() if line.strip()]
    if len(running) != 1 or running[0].get('path') != str(destination):
        raise RuntimeError('Expected exactly one development app at the installed path.')
    print(json.dumps(result, indent=2))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--enable-login', action='store_true', help='Explicitly register the installed app to launch at login')
    parser.add_argument('--no-launch', action='store_true')
    parser.add_argument('--destination', type=Path, default=Path.home() / 'Applications/CalAhead Dev.app')
    args = parser.parse_args()
    if args.enable_login and args.no_launch:
        parser.error('--enable-login requires launching the installed app.')
    source = ROOT / '.build/distribution/development/CalAhead Dev.app'
    destination = args.destination.expanduser().absolute()
    if destination.name != 'CalAhead Dev.app' or destination.is_symlink():
        raise SystemExit('Use a real CalAhead Dev.app destination; symbolic links are not supported.')
    verify_resources(source); metadata = verify(source, 'development')
    if metadata.get('CFBundleIdentifier') != IDENTIFIER:
        raise SystemExit('Source is not the isolated development app.')
    subprocess.run(['codesign', '--verify', '--deep', '--strict', str(source)], check=True)
    pin = ROOT / 'Config/local-signing.json'
    if pin.exists():
        fingerprint = json.loads(pin.read_text())['identitySHA1'].lower()
        result = subprocess.run(['codesign', '-d', '-r-', str(source)], capture_output=True, text=True, check=True)
        if fingerprint not in (result.stdout + result.stderr).lower():
            raise SystemExit('Development artifact does not match the pinned local certificate.')
    if destination.exists() and info(destination).get('CFBundleIdentifier') != IDENTIFIER:
        raise SystemExit('Refusing to replace a different app.')
    destination.parent.mkdir(parents=True, exist_ok=True)
    helper = ROOT / '.build/tools/install-dev'
    if not helper.is_file():
        raise SystemExit('Run scripts/install_dev.sh to compile the installation helper first.')
    with tempfile.TemporaryDirectory(prefix='.calahead-install-', dir=destination.parent) as directory:
        staged = Path(directory) / destination.name
        subprocess.run(['ditto', str(source), str(staged)], check=True)
        verify_resources(staged); verify(staged, 'development')
        subprocess.run(['codesign', '--verify', '--deep', '--strict', str(staged)], check=True)
        subprocess.run([str(helper), 'stop'], check=True)
        backup = ROOT / '.recovery/installed-development' / str(time.time_ns()) / destination.name
        if destination.exists():
            backup.parent.mkdir(parents=True)
            subprocess.run(['ditto', str(destination), str(backup)], check=True)
            # Keep replacement/rollback renames on the destination's filesystem.
            previous = Path(directory) / 'previous.app'
            destination.rename(previous)
        else:
            previous = None
        try:
            staged.rename(destination)
            subprocess.run(['codesign', '--verify', '--deep', '--strict', str(destination)], check=True)
            if not args.no_launch:
                launch_and_verify(helper, destination, metadata, ROOT / '.build/installation-receipt.json', args.enable_login)
        except BaseException:
            # Do not remove a process that refused to quit. The preserved copy
            # remains available for manual recovery if stopping it also fails.
            subprocess.run([str(helper), 'stop'], check=True)
            if destination.exists():
                shutil.rmtree(destination)
            if previous is not None:
                previous.rename(destination)
                if not args.no_launch:
                    subprocess.run([str(helper), 'launch', str(destination)], check=True)
            raise
    print(f"Installed {metadata['CFBundleShortVersionString']} ({metadata['CFBundleVersion']}) at {destination}")
    print('Enable login approval in Settings if requested. A reboot test remains necessary.')


if __name__ == '__main__':
    lock = ROOT / '.build/install-dev.lock'
    try:
        descriptor = os.open(lock, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600)
    except FileExistsError:
        raise SystemExit('Another installation is active. Inspect it before removing .build/install-dev.lock.')
    try:
        os.close(descriptor)
        main()
    finally:
        lock.unlink(missing_ok=True)
