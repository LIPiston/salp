#!/usr/bin/env python3
"""Regression tests for the FreeRDP sample server socket locator.

The locator is pure: importing it and deriving a path never starts the
server or connects to a socket. Real temporary paths live only under
/tmp/opencode and are removed by TemporaryDirectory.
"""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

import fixture_rdp_socket

TOOL_DIR = Path(__file__).resolve().parent
SCRATCH_ROOT = Path('/tmp/opencode')


class SocketPathTest(unittest.TestCase):
    def setUp(self):
        SCRATCH_ROOT.mkdir(parents=True, exist_ok=True)
        self._temporary = tempfile.TemporaryDirectory(
            prefix='fixture-rdp-socket-', dir=str(SCRATCH_ROOT))
        self.addCleanup(self._temporary.cleanup)
        self.base = Path(self._temporary.name) / 'tmp'
        self.base.mkdir()

    def test_explicit_nested_tmpdir(self):
        base = self.base / 'outer' / 'inner'
        base.mkdir(parents=True)
        path = fixture_rdp_socket.socket_path(47815, {'TMPDIR': str(base)})
        self.assertEqual(path, base.resolve() / 'tfreerdp-server.47815')

    def test_default_tmp_when_tmpdir_unset(self):
        path = fixture_rdp_socket.socket_path(47815, {})
        self.assertEqual(path, Path('/tmp').resolve() / 'tfreerdp-server.47815')

    def test_tmpdir_with_spaces(self):
        base = self.base / 'directory with spaces'
        base.mkdir(parents=True)
        path = fixture_rdp_socket.socket_path(1, {'TMPDIR': str(base)})
        self.assertEqual(path, base.resolve() / 'tfreerdp-server.1')

    def test_port_bounds(self):
        for port in (1, 65535):
            path = fixture_rdp_socket.socket_path(port, {'TMPDIR': str(self.base)})
            self.assertEqual(path.name, f'tfreerdp-server.{port}')

    def test_invalid_ports_rejected(self):
        for port in (0, -1, 65536, '47815', True, None):
            with self.subTest(port=port):
                with self.assertRaises(ValueError):
                    fixture_rdp_socket.socket_path(port, {'TMPDIR': str(self.base)})

    def test_relative_tmpdir_rejected(self):
        with self.assertRaises(ValueError):
            fixture_rdp_socket.socket_path(47815, {'TMPDIR': 'relative/tmp'})

    def test_empty_tmpdir_rejected(self):
        with self.assertRaises(ValueError):
            fixture_rdp_socket.socket_path(47815, {'TMPDIR': ''})

    def test_missing_tmpdir_rejected(self):
        with self.assertRaises(ValueError):
            fixture_rdp_socket.socket_path(47815, {'TMPDIR': str(self.base / 'missing')})

    def test_file_tmpdir_rejected(self):
        self.base.parent.mkdir(parents=True, exist_ok=True)
        file_path = self.base.parent / 'not-a-directory'
        file_path.write_text('x', encoding='utf-8')
        self.addCleanup(file_path.unlink)
        with self.assertRaises(ValueError):
            fixture_rdp_socket.socket_path(47815, {'TMPDIR': str(file_path)})

    def test_effective_environment_tmpdir_is_used(self):
        base = self.base / 'nested' / 'process tmp'
        base.mkdir(parents=True)
        expected = base.resolve() / 'tfreerdp-server.47815'
        environ = os.environ.copy()
        environ['TMPDIR'] = str(base)
        probe = ('import fixture_rdp_socket as f; '
                 f'raise SystemExit(0 if str(f.socket_path(47815)) == {str(expected)!r} else 1)')
        result = subprocess.run(
            [sys.executable, '-c', probe], cwd=TOOL_DIR, env=environ,
            capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_import_has_no_process_or_output_side_effects(self):
        environ = os.environ.copy()
        environ['TMPDIR'] = str(self.base)
        result = subprocess.run(
            [sys.executable, '-c', 'import fixture_rdp_socket'],
            cwd=TOOL_DIR, env=environ, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(result.stdout, '')
        self.assertEqual(result.stderr, '')


if __name__ == '__main__':
    unittest.main()
