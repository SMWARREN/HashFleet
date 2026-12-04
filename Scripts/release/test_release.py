#!/usr/bin/env python3
"""Offline release policy tests. No GitHub calls, signing, builds or publication."""
import base64
import copy
import os
import plistlib
import re
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
import release as r
from signing import decode_certificate

ROOT = Path(__file__).resolve().parents[2]


class DirectMacPreparationContracts(unittest.TestCase):
    def setUp(self):
        # Drive the real preparation script without a build, signing tools, or network access.
        scratch = os.environ.get('JCODE_SCRATCH_DIR') or os.environ.get('RUNNER_TEMP')
        temp = tempfile.TemporaryDirectory(dir=scratch)
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.stage = self.root / 'hashfleet-unsigned'
        tools = self.root / 'tools'
        tools.mkdir()
        (self.root / 'version.txt').write_text('1.0.2\n')
        (self.root / 'LICENSE').write_text('fixture license\n')
        driver = tools / 'release-fixture'
        driver.write_text(f'#!{sys.executable}\n' + '''import os, plistlib, shutil, sys
from pathlib import Path

tool = Path(sys.argv[0]).name
args = sys.argv[1:]
if tool == 'uname':
    print({'-m': 'arm64', '-s': 'Darwin'}[args[0]])
elif tool == 'git':
    print(os.environ['RELEASE_SHA'])
elif tool == 'xcodebuild':
    derived = Path(args[args.index('-derivedDataPath') + 1])
    contents = derived / 'Build/Products/Release/Hash Fleet.app/Contents'
    contents.mkdir(parents=True)
    prefix = 'PRODUCT_BUNDLE_IDENTIFIER='
    bundle_id = next((arg[len(prefix):] for arg in args if arg.startswith(prefix)), 'app.hashfleet')
    if os.environ['FORCE_STORE_ID'] == '1':
        bundle_id = 'app.hashfleet'
    (contents / 'Info.plist').write_bytes(plistlib.dumps({'CFBundleIdentifier': bundle_id}))
elif tool == 'ditto':
    shutil.copytree(*args)
elif tool == 'swift':
    scratch = Path(args[args.index('--scratch-path') + 1])
    products = scratch / 'products'
    if '--show-bin-path' in args:
        print(products)
    else:
        (products / 'GRDB_GRDB.bundle').mkdir(parents=True)
        (products / 'hashfleet').write_text('fixture CLI')
        notices = scratch / 'checkouts/GRDB.swift/LICENSE'
        notices.parent.mkdir(parents=True)
        notices.write_text('fixture notice')
''')
        driver.chmod(0o755)
        for name in ('uname', 'git', 'xcodebuild', 'ditto', 'swift'):
            (tools / name).symlink_to(driver.name)
        self.env = {
            'PATH': f'{tools}:{Path(sys.executable).parent}:/usr/bin:/bin', 'HOME': str(self.root),
            'RUNNER_TEMP': str(self.root), 'RELEASE_VERSION': '1.0.2', 'RELEASE_SHA': 'a' * 40,
        }

    def prepare(self, *, force_store_id=False):
        return subprocess.run(
            ['/bin/bash', str(ROOT / 'Scripts/release/prepare.sh')], cwd=self.root,
            env=dict(self.env, FORCE_STORE_ID='1' if force_store_id else '0'),
            text=True, capture_output=True, timeout=20,
        )

    def test_direct_download_keeps_published_mac_identity_and_separate_cli(self):
        result = self.prepare()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        app = self.stage / 'Hash Fleet.app'
        info = plistlib.loads((app / 'Contents/Info.plist').read_bytes())
        self.assertEqual(info['CFBundleIdentifier'], 'app.hashfleet.mac')
        self.assertFalse((app / 'Contents/MacOS/hashfleet').exists())
        cli = self.stage / 'hashfleet-cli-1.0.2-macos-arm64'
        self.assertTrue((cli / 'hashfleet').is_file())
        self.assertTrue((cli / 'GRDB_GRDB.bundle').is_dir())
        self.assertEqual((self.stage / 'source-sha.txt').read_text().strip(), self.env['RELEASE_SHA'])

    def test_store_identity_is_rejected_before_preparing_cli_or_marking_stage_ready(self):
        result = self.prepare(force_store_id=True)
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn('Direct-download Mac bundle must use app.hashfleet.mac', result.stderr)
        self.assertFalse((self.stage / 'cli-build').exists())
        self.assertFalse((self.stage / 'source-sha.txt').exists())


class SigningInputContracts(unittest.TestCase):
    def setUp(self):
        # Opaque synthetic bytes, not a certificate or private key.
        self.payload = bytes(range(64))
        self.encoded = base64.b64encode(self.payload).decode('ascii')

    def test_single_line_certificate_encoding_is_preserved(self):
        self.assertEqual(decode_certificate(self.encoded), self.payload)

    def test_ascii_wrapped_certificate_encoding_is_preserved(self):
        for separator in ('\n', '\r\n', ' ', '\t', '\f', '\v'):
            wrapped = separator + separator.join(self.encoded[i:i + 12] for i in range(0, len(self.encoded), 12)) + separator
            with self.subTest(separator=repr(separator)):
                self.assertEqual(decode_certificate(wrapped), self.payload)

    def test_non_alphabet_characters_are_not_discarded(self):
        for value in (self.encoded + '!', '"' + self.encoded + '"', '-----BEGIN CERTIFICATE-----\n' + self.encoded):
            with self.subTest(value_type='invalid formatting'), self.assertRaises(ValueError):
                decode_certificate(value)

    def test_unicode_whitespace_and_zero_width_characters_are_rejected(self):
        for character in ('\u00a0', '\u200b', '\u2028', '\ufeff'):
            with self.subTest(character=repr(character)), self.assertRaises(ValueError):
                decode_certificate(self.encoded + character)

    def test_invalid_padding_is_rejected(self):
        for value in ('A', 'YWE', 'YW=E', 'YWE=YWE='):
            with self.subTest(value=value), self.assertRaises(ValueError):
                decode_certificate(value)

    def test_empty_and_non_string_inputs_are_rejected(self):
        for value in ('', ' \t\r\n\f\v', None, b'YWE='):
            with self.subTest(value_type=type(value).__name__), self.assertRaises(ValueError):
                decode_certificate(value)

    def test_invalid_input_is_not_exposed_in_errors(self):
        secret_marker = 'synthetic-private-value!'
        with self.assertRaises(ValueError) as caught:
            decode_certificate(secret_marker)
        self.assertNotIn(secret_marker, str(caught.exception))


class ReleaseContracts(unittest.TestCase):
    def setUp(self):
        self.fence = patch.object(r.subprocess, 'check_output', side_effect=AssertionError('Network/native commands forbidden in contract tests'))
        self.fence.start()
        self.addCleanup(self.fence.stop)
        self.run = {'event': 'push', 'head_branch': 'main', 'status': 'completed', 'conclusion': 'success', 'repository': {'full_name': r.REPO}, 'head_repository': {'full_name': r.REPO}, 'path': '.github/workflows/ci.yml', 'head_sha': 'a' * 40}
        self.jobs = [{'name': 'CI required', 'conclusion': 'success'}]
        self.cask = (ROOT / 'Casks/hashfleet.rb').read_text()
        self.formula = (ROOT / 'Formula/hashfleet-cli.rb').read_text()
        # Normalize only fixture versions so later real releases do not turn these
        # policy tests into accidental downgrade attempts.
        self.cask = re.sub(r'^ {2}version "[^"]+"$', '  version "0.1.0"', self.cask, flags=re.MULTILINE)
        self.formula = re.sub(r'/v[0-9.]+/hashfleet-cli-[0-9.]+-macos-arm64', '/v0.1.0/hashfleet-cli-0.1.0-macos-arm64', self.formula)
        self.hashes = dict(zip(r.asset_names('0.2.0'), ['1' * 64, '2' * 64]))

    def test_trusted_run(self):
        self.assertEqual(r.checked_run(self.run, self.jobs), 'a' * 40)

    def test_reject_untrusted_run_fields(self):
        changes = {'event': 'pull_request', 'head_branch': 'feature', 'status': 'in_progress', 'conclusion': 'failure', 'path': '.github/workflows/other.yml', 'head_sha': 'bad', 'repository': {'full_name': 'other/repo'}, 'head_repository': {'full_name': 'attacker/HashFleet'}}
        for key, value in changes.items():
            with self.subTest(key=key), self.assertRaises(ValueError):
                r.checked_run(dict(self.run, **{key: value}), self.jobs)

    def test_required_check_cannot_be_skipped(self):
        for result in ('skipped', 'failure', 'cancelled', None):
            with self.subTest(result=result), self.assertRaises(ValueError):
                r.checked_run(self.run, [{'name': 'CI required', 'conclusion': result}])

    def test_missing_or_duplicate_required_check(self):
        for jobs in ([], self.jobs + self.jobs):
            with self.assertRaises(ValueError):
                r.checked_run(self.run, jobs)

    def test_semver_rejects_injection_and_nonstable_versions(self):
        for version in ('v0.2.0', '0.2', '0.2.0-beta', '01.2.0', '0.2.0\n', '../../a', '1.2.3;echo BAD', '1.2.3٣', '1.٢.3', '１.2.3'):
            with self.subTest(version=version), self.assertRaises(ValueError):
                r.semver(version)

    def test_versions_order_numerically(self):
        self.assertGreater(r.semver('0.10.0'), r.semver('0.9.9'))

    def test_package_update_preserves_other_content(self):
        cask, formula = r.update_packages(self.cask, self.formula, '0.2.0', self.hashes)
        self.assertIn('  version "0.2.0"', cask)
        self.assertIn('  sha256 "' + '1' * 64 + '"', cask)
        self.assertIn('/v0.2.0/hashfleet-cli-0.2.0-macos-arm64.tar.gz', formula)
        self.assertIn('  sha256 "' + '2' * 64 + '"', formula)
        self.assertEqual(cask.count('\n'), self.cask.count('\n'))
        self.assertEqual(formula.count('\n'), self.formula.count('\n'))
        self.assertIn('app "Hash Fleet.app"', cask)
        self.assertIn('libexec.install "hashfleet", "GRDB_GRDB.bundle"', formula)

    def test_package_update_is_idempotent(self):
        updated = r.update_packages(self.cask, self.formula, '0.2.0', self.hashes)
        self.assertEqual(updated, r.update_packages(*updated, '0.2.0', self.hashes))

    def test_no_downgrade(self):
        updated = r.update_packages(self.cask, self.formula, '0.2.0', self.hashes)
        previous_hashes = dict(zip(r.asset_names('0.1.0'), ['1' * 64, '2' * 64]))
        with self.assertRaises(ValueError):
            r.update_packages(*updated, '0.1.0', previous_hashes)

    def test_changed_template_and_duplicate_fields_rejected(self):
        for cask, formula in ((self.cask.replace('SMWARREN/HashFleet', 'other/repo'), self.formula), (self.cask + '\n  version "0.1.0"\n', self.formula), (self.cask, self.formula.replace('SMWARREN/HashFleet', 'other/repo'))):
            with self.assertRaises(ValueError):
                r.update_packages(cask, formula, '0.2.0', self.hashes)

    def test_formula_cannot_downgrade_independently(self):
        for formula in (self.formula.replace('0.1.0', '0.3.0'), self.formula.replace('/v0.1.0/', '/v0.3.0/')):
            with self.assertRaises(ValueError):
                r.update_packages(self.cask, formula, '0.2.0', self.hashes)

    def test_invalid_or_extra_hashes_rejected(self):
        for hashes in ({}, dict(self.hashes, extra='a' * 64), dict.fromkeys(self.hashes, 'not-a-hash')):
            with self.assertRaises(ValueError):
                r.update_packages(self.cask, self.formula, '0.2.0', hashes)

    def test_remote_release_digest_required(self):
        names = r.asset_names('0.2.0')
        release = {'draft': False, 'prerelease': False, 'assets': [{'name': n, 'digest': 'sha256:' + self.hashes[n]} for n in names] + [{'name': 'SHA256SUMS.txt', 'digest': 'sha256:' + '3' * 64}]}
        with patch.object(r, 'api', return_value=release):
            self.assertEqual(r.remote_hashes('0.2.0'), self.hashes)
        broken = copy.deepcopy(release)
        broken['assets'][0]['digest'] = None
        with patch.object(r, 'api', return_value=broken), self.assertRaises(ValueError):
            r.remote_hashes('0.2.0')

    def test_latest_aliases_must_match_versioned_assets(self):
        names = r.asset_names('0.2.0')
        assets = [{'name': n, 'digest': 'sha256:' + self.hashes[n]} for n in names]
        aliases = [{'name': a, 'digest': 'sha256:' + self.hashes[n]} for n, a in zip(names, r.LATEST_NAMES)]
        release = {'draft': False, 'prerelease': False, 'assets': assets + aliases + [{'name': 'SHA256SUMS.txt', 'digest': 'sha256:' + '3' * 64}]}
        with patch.object(r, 'api', return_value=release):
            self.assertEqual(r.remote_hashes('0.2.0'), self.hashes)
        mismatched = copy.deepcopy(release)
        mismatched['assets'][2]['digest'] = 'sha256:' + '9' * 64
        with patch.object(r, 'api', return_value=mismatched), self.assertRaises(ValueError):
            r.remote_hashes('0.2.0')
        partial = copy.deepcopy(release)
        del partial['assets'][3]
        with patch.object(r, 'api', return_value=partial), self.assertRaises(ValueError):
            r.remote_hashes('0.2.0')

    def test_release_files_include_unversioned_aliases(self):
        files = r.release_files('0.2.0')
        self.assertEqual(len(files), 5)
        self.assertIn('HashFleet-macos-arm64.zip', files)
        self.assertIn('hashfleet-cli-macos-arm64.tar.gz', files)

    def test_draft_not_used_for_homebrew(self):
        with patch.object(r, 'api', return_value={'draft': True, 'prerelease': False}), self.assertRaises(ValueError):
            r.remote_hashes('0.2.0')


if __name__ == '__main__':
    unittest.main(verbosity=2)
