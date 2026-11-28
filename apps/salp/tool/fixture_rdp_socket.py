#!/usr/bin/env python3
"""Locate the FreeRDP sample server's local socket without side effects.

The sample server builds its socket name from WinPR's KNOWN_PATH_TEMP,
which is TMPDIR when set and /tmp otherwise. This helper mirrors that
base so a custom TMPDIR never leaves the fixture probing /tmp. It does
not start a server or open a connection, and it rejects a configured
base it cannot resolve instead of falling back.
"""
import os
from pathlib import Path

_DEFAULT_TEMP_BASE = Path('/tmp')


def socket_path(port, environ=None):
    """Return the sample server's Unix socket path for a valid TCP port."""
    if isinstance(port, bool) or not isinstance(port, int) or not 1 <= port <= 65535:
        raise ValueError(f'port must be an integer in 1..65535, got {port!r}')
    environ = os.environ if environ is None else environ
    tmpdir = environ.get('TMPDIR')
    if tmpdir is None:
        base = _DEFAULT_TEMP_BASE
    elif not isinstance(tmpdir, str) or not tmpdir or not os.path.isabs(tmpdir):
        raise ValueError('TMPDIR must be a non-empty absolute directory path')
    else:
        base = Path(tmpdir)
    try:
        base = base.resolve(strict=True)
    except (OSError, RuntimeError) as error:
        raise ValueError(f'TMPDIR is not an existing directory: {tmpdir!r}') from error
    if not base.is_dir():
        raise ValueError(f'TMPDIR is not a directory: {tmpdir!r}')
    return base / f'tfreerdp-server.{port}'
