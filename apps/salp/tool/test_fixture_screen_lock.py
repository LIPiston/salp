#!/usr/bin/env python3
"""Regression tests for the ScreenSaver fixture's isolation guard.

The check is pure: these tests never request a D-Bus name or emit signals.
Real temporary paths live only under /tmp/opencode and are removed by
TemporaryDirectory.
"""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

import fixture_screen_lock

TOOL_DIR = Path(__file__).resolve().parent
SCRATCH_ROOT = Path('/tmp/opencode')


class IsolationGuardTest(unittest.TestCase):
    def setUp(self):
        SCRATCH_ROOT.mkdir(parents=True, exist_ok=True)
        self._temporary = tempfile.TemporaryDirectory(
            prefix='fixture-guard-', dir=str(SCRATCH_ROOT))
        self.addCleanup(self._temporary.cleanup)
        self.base = Path(self._temporary.name) / 'tmp'
        self.base.mkdir()

    def env(self, data_dir, evidence='evidence'):
        environ = {'SALP_UI_EVIDENCE': evidence}
        if data_dir is not None:
            environ['SALP_DATA_DIR'] = str(data_dir)
        return environ

    def make_fixture(self, name='salp-desktop-abc'):
        vault = self.base / name / 'vault'
        vault.mkdir(parents=True)
        return vault

    def assert_rejected(self, environ, temp_base=None):
        reason = fixture_screen_lock.isolation_error(
            environ, temp_base=self.base if temp_base is None else temp_base)
        self.assertIsNotNone(reason)
        self.assertIsInstance(reason, str)
        self.assertTrue(reason)

    def test_custom_temp_base_fixture_accepted(self):
        vault = self.make_fixture()
        self.assertIsNone(
            fixture_screen_lock.isolation_error(self.env(vault), temp_base=self.base))

    def test_default_tmp_fixture_accepted(self):
        self.assertIsNone(fixture_screen_lock.isolation_error(
            self.env('/tmp/salp-desktop-unit/vault'), temp_base='/tmp'))

    def test_custom_tmpdir_is_current_temp_base(self):
        vault = self.make_fixture('salp-desktop-process')
        environ = os.environ.copy()
        environ.update(
            TMPDIR=str(self.base),
            SALP_UI_EVIDENCE='evidence',
            SALP_DATA_DIR=str(vault),
        )
        probe = ('import fixture_screen_lock as f; '
                 'raise SystemExit(0 if f.isolation_error() is None else 1)')
        result = subprocess.run(
            [sys.executable, '-c', probe], cwd=TOOL_DIR, env=environ,
            capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_missing_evidence_rejected(self):
        vault = self.make_fixture()
        self.assert_rejected({'SALP_DATA_DIR': str(vault)})

    def test_missing_data_dir_rejected(self):
        self.assert_rejected({'SALP_UI_EVIDENCE': 'evidence'})

    def test_arbitrary_user_vault_rejected(self):
        vault = self.base / 'home' / 'vault'
        vault.mkdir(parents=True)
        self.assert_rejected(self.env(vault))

    def test_prefix_substring_rejected(self):
        vault = self.make_fixture('not-salp-desktop-abc')
        self.assert_rejected(self.env(vault))

    def test_wrong_parent_rejected(self):
        self.assert_rejected(
            self.env(self.base / 'nested' / 'salp-desktop-abc' / 'vault'))

    def test_extra_child_rejected(self):
        self.assert_rejected(self.env(self.make_fixture() / 'nested'))

    def test_wrong_basename_rejected(self):
        self.assert_rejected(self.env(self.make_fixture().with_name('data')))

    def test_empty_prefix_suffix_rejected(self):
        self.assert_rejected(self.env(self.make_fixture('salp-desktop-')))

    def test_dotdot_escape_rejected(self):
        outside = (self.base / 'salp-desktop-abc' / 'vault'
                   / '..' / '..' / '..' / 'outside')
        self.assert_rejected(self.env(outside))

    def test_symlink_escape_rejected(self):
        (self.base / 'salp-desktop-abc').mkdir()
        target = Path(self._temporary.name) / 'outside-vault'
        target.mkdir()
        (self.base / 'salp-desktop-abc' / 'vault').symlink_to(
            target, target_is_directory=True)
        self.assert_rejected(self.env(self.base / 'salp-desktop-abc' / 'vault'))

    def test_module_imports_without_environment_or_gi_side_effects(self):
        environ = {key: value for key, value in os.environ.items()
                   if key not in ('SALP_UI_EVIDENCE', 'SALP_DATA_DIR')}
        result = subprocess.run(
            [sys.executable, '-c', 'import fixture_screen_lock'],
            cwd=TOOL_DIR, env=environ, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(result.stdout, '')


if __name__ == '__main__':
    unittest.main()
