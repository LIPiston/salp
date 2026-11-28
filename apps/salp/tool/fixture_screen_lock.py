#!/usr/bin/env python3
"""Emit a trusted ScreenSaver notification only on the isolated test D-Bus."""
import os
from pathlib import Path
import sys
import tempfile

_PREFIX = 'salp-desktop-'


def isolation_error(environ=None, temp_base=None):
    """Return why this is not the isolated fixture session, or None if it is."""
    environ = os.environ if environ is None else environ
    if not environ.get('SALP_UI_EVIDENCE'):
        return 'SALP_UI_EVIDENCE is not set'
    data_dir = environ.get('SALP_DATA_DIR')
    if not data_dir:
        return 'SALP_DATA_DIR is not set'
    if not Path(data_dir).is_absolute():
        return 'SALP_DATA_DIR is not absolute'
    base = Path(tempfile.gettempdir() if temp_base is None else temp_base)
    try:
        relative = Path(data_dir).resolve().relative_to(base.resolve())
    except (OSError, RuntimeError, ValueError):
        return 'SALP_DATA_DIR is outside the temporary directory'
    parts = relative.parts
    if (len(parts) != 2 or not parts[0].startswith(_PREFIX)
            or not parts[0][len(_PREFIX):] or parts[1] != 'vault'):
        return 'SALP_DATA_DIR is not <tempdir>/salp-desktop-<name>/vault'
    return None


def main():
    error = isolation_error()
    if error:
        raise SystemExit('Only use within tool/verify_desktop.py isolated session: ' + error)
    import gi

    gi.require_version('Gio', '2.0')
    from gi.repository import Gio, GLib

    bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
    reply = bus.call_sync('org.freedesktop.DBus', '/org/freedesktop/DBus', 'org.freedesktop.DBus',
                          'RequestName', GLib.Variant('(su)', ('org.freedesktop.ScreenSaver', 4)),
                          None, Gio.DBusCallFlags.NONE, 5000, None)
    if reply.unpack()[0] != 1:
        raise SystemExit('Test screensaver name already owned')
    print('ready', flush=True)
    for line in sys.stdin:
        command = line.strip()
        if command not in ('lock', 'unlock'):
            break
        bus.emit_signal(None, '/org/freedesktop/ScreenSaver', 'org.freedesktop.ScreenSaver',
                        'ActiveChanged', GLib.Variant('(b)', (command == 'lock',)))
        bus.flush_sync(None)


if __name__ == '__main__':
    main()
