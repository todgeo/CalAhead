#!/usr/bin/env python3
import json
import plistlib
import unittest
import tempfile
import shutil
import subprocess
from unittest.mock import patch
from pathlib import Path
from configure_bundle import configure
from verify_app_resources import verify
from signing_identity import choose
from verify_app import validate_hardening, validate_metadata
from release_notes import changes, notes
from verify_release_source import validate as validate_source
import install_dev


class DevelopmentInstallerTests(unittest.TestCase):
    def fixture(self, root):
        metadata = dict(CFBundleIdentifier=install_dev.IDENTIFIER, CFBundleShortVersionString='0.9.3', CFBundleVersion='10')
        source = root / '.build/distribution/development/CalAhead Dev.app'
        destination = root / 'Applications/CalAhead Dev.app'
        for app, value in ((source, 'new'), (destination, 'previous')):
            (app / 'Contents').mkdir(parents=True)
            (app / 'Contents/Info.plist').write_bytes(plistlib.dumps(metadata))
            (app / 'Contents/marker').write_text(value)
        helper = root / '.build/tools/install-dev'
        helper.parent.mkdir(parents=True); helper.touch()
        return metadata, source, destination

    def test_startup_failure_restores_prior_app_and_retains_backup(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            metadata, source, destination = self.fixture(root)
            commands = []
            def run(args, **kwargs):
                commands.append(args)
                if args[0] == 'ditto': shutil.copytree(args[1], args[2])
                return subprocess.CompletedProcess(args, 0, '', '')
            with patch.object(install_dev, 'ROOT', root), patch.object(install_dev, 'verify', return_value=metadata), patch.object(install_dev, 'verify_resources'), patch.object(install_dev.subprocess, 'run', side_effect=run), patch.object(install_dev, 'launch_and_verify', side_effect=RuntimeError('fixture startup failed')), patch('sys.argv', ['install_dev.py', '--destination', str(destination)]):
                with self.assertRaisesRegex(RuntimeError, 'startup failed'): install_dev.main()
            self.assertEqual((destination / 'Contents/marker').read_text(), 'previous')
            self.assertEqual((source / 'Contents/marker').read_text(), 'new')
            backups = list((root / '.recovery/installed-development').glob('*/CalAhead Dev.app/Contents/marker'))
            self.assertEqual(len(backups), 1)
            self.assertEqual(backups[0].read_text(), 'previous')
            self.assertTrue(any(command[1:3] == ['launch', str(destination)] for command in commands))

    def test_different_bundle_identity_is_never_stopped_or_replaced(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            metadata, _, destination = self.fixture(root)
            (destination / 'Contents/Info.plist').write_bytes(plistlib.dumps(dict(CFBundleIdentifier='fixture.personal')))
            with patch.object(install_dev, 'ROOT', root), patch.object(install_dev, 'verify', return_value=metadata), patch.object(install_dev, 'verify_resources'), patch.object(install_dev.subprocess, 'run') as run, patch('sys.argv', ['install_dev.py', '--destination', str(destination)]):
                with self.assertRaisesRegex(SystemExit, 'different app'): install_dev.main()
                self.assertFalse(any('stop' in call.args[0] for call in run.call_args_list))
            self.assertEqual((destination / 'Contents/marker').read_text(), 'previous')


class SigningIdentityTests(unittest.TestCase):
    def test_local_identity_is_pinned_and_never_used_for_customer_builds(self):
        with tempfile.TemporaryDirectory() as directory:
            config = Path(directory) / 'local-signing.json'
            fingerprint = 'A' * 40
            config.write_text(json.dumps({'identitySHA1': fingerprint}))
            self.assertEqual(choose('development', {}, config), fingerprint)
            self.assertEqual(choose('stable', {}, config), '-')
            self.assertEqual(choose('development', {'CALAHEAD_CODESIGN_IDENTITY': 'Explicit'}, config), 'Explicit')
            config.write_text('{}')
            with self.assertRaises(ValueError):
                choose('development', {}, config)


class PackagedResourceTests(unittest.TestCase):
    def test_runtime_lookup_survives_project_move(self):
        with tempfile.TemporaryDirectory() as directory:
            app = Path(directory) / 'original' / 'CalAhead Dev.app'
            name = 'KeyboardShortcuts_KeyboardShortcuts.bundle'
            resources = app / 'Contents' / 'Resources' / name
            (resources / 'en.lproj').mkdir(parents=True)
            with self.assertRaisesRegex(AssertionError, 'metadata'):
                verify(app)
            (resources / 'Info.plist').write_bytes(plistlib.dumps({'CFBundleIdentifier': 'fixture.shortcuts'}))
            (resources / 'en.lproj' / 'Localizable.strings').write_text('"record_shortcut" = "Record Shortcut";')
            verify(app)
            relocated = Path(directory) / 'relocated' / app.name
            relocated.parent.mkdir()
            shutil.move(app, relocated)
            verify(relocated)

class ReleaseConfigurationTests(unittest.TestCase):
    def test_rebrand_keeps_existing_storage_identity(self):
        with (Path(__file__).resolve().parents[1] / 'Resources/Info.plist').open('rb') as source:
            info = plistlib.load(source)
        self.assertEqual(info['CFBundleExecutable'], 'CalAhead')
        self.assertEqual(info['CFBundleName'], 'CalAhead')
        self.assertEqual(info['CFBundleDisplayName'], 'CalAhead')
        self.assertEqual(info['CFBundleIdentifier'], 'io.github.todgeo.CalAhead')
        development = configure(info.copy(), 'development')
        self.assertEqual(development['CFBundleName'], 'CalAhead Dev')
        self.assertEqual(development['CFBundleDisplayName'], 'CalAhead Dev')
        self.assertEqual(development['CFBundleIdentifier'], 'io.github.todgeo.CalAhead.dev')

        validate_metadata(development, 'development')
        for field in ('CommercialBuild', 'CheckoutURL', 'LemonStoreID', 'LemonProductID', 'SUFeedURL', 'SUPublicEDKey'):
            self.assertNotIn(field, development)

    def test_public_download_has_a_separate_identity(self):
        public = configure({}, 'public')
        self.assertEqual(public['CFBundleIdentifier'], 'io.github.todgeo.CalAhead')
        self.assertEqual(public['CFBundleName'], 'CalAhead')
        self.assertEqual(public['CFBundleDisplayName'], 'CalAhead')
        validate_metadata(public, 'public')
        with self.assertRaises(ValueError):
            validate_metadata(public, 'development')
        public['CFBundleIdentifier'] = install_dev.IDENTIFIER
        with self.assertRaises(ValueError):
            validate_metadata(public, 'public')

    def test_unknown_channel_is_rejected(self):
        with self.assertRaises(ValueError):
            configure({}, 'stable')
        with self.assertRaises(ValueError):
            validate_metadata({'BuildChannel': 'stable'}, 'stable')


class PublicReleaseTests(unittest.TestCase):
    calendar = {'com.apple.security.personal-information.calendars': True}

    def test_public_app_needs_hardened_runtime_and_only_calendar_access(self):
        validate_hardening(['adhoc', 'runtime'], self.calendar)
        with self.assertRaises(ValueError):
            validate_hardening(['adhoc'], self.calendar)
        with self.assertRaises(ValueError):
            validate_hardening(['adhoc', 'runtime'], {})
        with self.assertRaises(ValueError):
            validate_hardening(['adhoc', 'runtime'], {**self.calendar, 'com.apple.security.cs.disable-library-validation': True})

    def test_release_must_name_its_clean_commit(self):
        commit = 'a1b2c3d4e5f6' + '0' * 28
        validate_source({'SourceRevision': 'a1b2c3d4e5f6', 'SourceModified': False}, commit)
        for info in ({}, {'SourceRevision': '', 'SourceModified': False},
                     {'SourceRevision': 'ffffffffffff', 'SourceModified': False},
                     {'SourceRevision': 'a1b2c3d4e5f6', 'SourceModified': True},
                     {'SourceRevision': 'a1b2c3d4e5f6'}):
            with self.assertRaises(ValueError):
                validate_source(info, commit)

    def test_notes_use_only_the_requested_version(self):
        changelog = '# 1.2.10 — today\n\n- New\n\n# 1.2.1 — before\n\n- Old\n'
        self.assertEqual(changes(changelog, '1.2.10'), '- New')
        self.assertEqual(changes(changelog, '1.2.1'), '- Old')
        self.assertIn('v1.2.1/CalAhead-1.2.1-arm64.zip', notes(changelog, '1.2.1', '0' * 64))
        with self.assertRaises(ValueError):
            changes(changelog, '1.2')
        with self.assertRaises(ValueError):
            notes(changelog, '1.2.1', '')

    def test_current_version_has_a_changelog_entry(self):
        root = Path(__file__).resolve().parents[1]
        version = plistlib.loads((root / 'Resources/Info.plist').read_bytes())['CFBundleShortVersionString']
        self.assertTrue(changes((root / 'CHANGELOG.md').read_text(), version))


if __name__ == '__main__':
    unittest.main()
