#!/usr/bin/env python3
"""Isolated native Linux Flutter VNC UI acceptance wrapper.

The fixture is one private TigerVNC server on an unused X display plus the
real GTK desktop fixture on that same remote display.  The Flutter app runs in
a different Xvfb display, with a private D-Bus session, keyring, HOME, XDG
tree and SALP_DATA_DIR.  The real user's SSH agent is removed from the app
environment.  The real user vault and SSH configuration are never opened by
this wrapper.

The wrapper also owns the evidence directory, raw fixture logs/events, the
Flutter screenshot and ``result.json``.  It checks the two new test/wrapper
files, the product files touched by the dialog lifecycle fix, and the GTK
fixture before and after the run.
"""
from __future__ import annotations

import datetime
import hashlib
import json
import os
from pathlib import Path
import secrets
import shutil
import signal
import socket
import struct
import subprocess
import sys
import tempfile
import time
import zlib

APP = Path(__file__).resolve().parents[1]
REPO = APP.parents[1]
SCRATCH = Path('/tmp/opencode/salp-vnc-ui')
TMP_BASE = SCRATCH / 'tmp'
EVIDENCE_ROOT = REPO / 'docs/verification/flutter-spike/vnc-ui'
TEST = 'integration_test/vnc_ui_flow_test.dart'
MARKER = 'SALP_VNC_UI_ACCEPTANCE_OK'
FIXTURE_PASSWORD = 'fixture8'
SOURCE_FILES = (
    'apps/salp/integration_test/vnc_ui_flow_test.dart',
    'apps/salp/tool/verify_vnc_ui.py',
    'apps/salp/lib/ui/vnc_view.dart',
    'apps/salp/lib/ui/workbench.dart',
    'apps/salp/lib/ui/dialogs.dart',
    'apps/salp/lib/core/vnc.dart',
    'apps/salp/tool/fixtures/vnc_desktop.py',
)


def _toolchain() -> str:
    """Resolve the parent toolchain before the child HOME is isolated."""
    provided = os.environ.get('SALP_TOOLCHAIN')
    if provided:
        return provided
    return str(Path.home() / '.local/share/salp-flutter-spike')


def _reserve_port() -> int:
    with socket.socket() as sock:
        sock.bind(('127.0.0.1', 0))
        return int(sock.getsockname()[1])


def _free_display() -> str:
    for number in range(180, 280):
        socket_path = Path(f'/tmp/.X11-unix/X{number}')
        lock_path = Path(f'/tmp/.X{number}-lock')
        if not socket_path.exists() and not lock_path.exists():
            return f':{number}'
    raise RuntimeError('no free private X display in 180-279')


def _wait_for(predicate, timeout: float, description: str) -> None:
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if predicate():
            return
        time.sleep(0.05)
    raise RuntimeError(f'timed out waiting for {description}')


def _stop(process: subprocess.Popen) -> None:
    """Terminate only a process this wrapper created, then reap it."""
    if process.poll() is not None:
        process.wait()
        return
    process.terminate()
    try:
        process.wait(timeout=5)
    except subprocess.TimeoutExpired:
        process.kill()
        process.wait()


def _stop_group(process: subprocess.Popen) -> None:
    """Stop the private dbus/xvfb/flutter process group on timeout."""
    try:
        os.killpg(os.getpgid(process.pid), signal.SIGTERM)
    except ProcessLookupError:
        pass
    try:
        process.wait(timeout=5)
        return
    except subprocess.TimeoutExpired:
        pass
    try:
        os.killpg(os.getpgid(process.pid), signal.SIGKILL)
    except ProcessLookupError:
        pass
    process.wait()


def _sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open('rb') as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b''):
            digest.update(chunk)
    return digest.hexdigest()


def _source_hashes() -> dict[str, str]:
    return {relative: _sha256(REPO / relative) for relative in SOURCE_FILES}


def _check_binaries(toolchain: str) -> int:
    tool_bin = Path(toolchain) / 'vnc-verify/usr/bin'
    entries = [
        ('Xvnc', tool_bin / 'Xvnc', True),
        ('vncpasswd', tool_bin / 'vncpasswd', True),
        ('xauth', Path(shutil.which('xauth') or ''), False),
        ('xdotool', Path(shutil.which('xdotool') or ''), False),
        ('ffmpeg', Path(shutil.which('ffmpeg') or ''), False),
        ('dbus-run-session', Path(shutil.which('dbus-run-session') or ''), False),
        ('xvfb-run', Path(shutil.which('xvfb-run') or ''), False),
        ('gnome-keyring-daemon', Path(shutil.which('gnome-keyring-daemon') or ''), False),
    ]
    missing_required = False
    missing_other = False
    print(f'verify_vnc_ui: toolchain={toolchain}')
    for name, path, required in entries:
        present = bool(str(path)) and path.is_file() and os.access(path, os.X_OK)
        print(f'{name}: {"OK" if present else "MISSING"}' + (f' ({path})' if present else ''))
        if not present:
            if required:
                missing_required = True
            else:
                missing_other = True
    for relative in SOURCE_FILES:
        path = REPO / relative
        if not path.is_file():
            print(f'MISSING source: {relative}')
            missing_other = True
    if not (REPO / 'docs/verification/flutter-spike').is_dir():
        print('MISSING evidence root: docs/verification/flutter-spike')
        missing_other = True
    if missing_required:
        print(f'verify_vnc_ui: missing required fixture binary under {tool_bin}')
        return 2
    if missing_other:
        print('verify_vnc_ui: missing required host/source component')
        return 1
    print('verify_vnc_ui: CHECK OK')
    return 0


def _png_has_colors(
    path: Path,
    colors: list[tuple[int, int, int]],
    *,
    min_count: int = 100,
    tolerance: int = 12,
) -> tuple[bool, list[int], int, int]:
    data = path.read_bytes()
    if not data.startswith(b'\x89PNG\r\n\x1a\n'):
        raise ValueError('not a PNG')
    position = 8
    width = height = bit_depth = color_type = None
    compressed = bytearray()
    while position + 8 <= len(data):
        length = struct.unpack('>I', data[position : position + 4])[0]
        kind = data[position + 4 : position + 8]
        payload = data[position + 8 : position + 8 + length]
        position += 12 + length
        if kind == b'IHDR':
            (
                width,
                height,
                bit_depth,
                color_type,
                compression,
                filter_method,
                interlace,
            ) = struct.unpack('>IIBBBBB', payload)
            if compression or filter_method or interlace:
                raise ValueError('unsupported PNG layout')
        elif kind == b'IDAT':
            compressed.extend(payload)
        elif kind == b'IEND':
            break
    if width is None or height is None or bit_depth != 8:
        raise ValueError('unsupported PNG header')
    if color_type not in (2, 6):
        raise ValueError('unsupported PNG color type')
    bytes_per_pixel = 3 if color_type == 2 else 4
    stride = width * bytes_per_pixel
    raw = zlib.decompress(bytes(compressed))
    previous = bytearray(stride)
    rows: list[bytearray] = []
    offset = 0
    for _ in range(height):
        if offset >= len(raw):
            raise ValueError('truncated PNG')
        filter_type = raw[offset]
        offset += 1
        row = bytearray(raw[offset : offset + stride])
        offset += stride
        if len(row) != stride:
            raise ValueError('truncated PNG row')
        for index in range(stride):
            left = row[index - bytes_per_pixel] if index >= bytes_per_pixel else 0
            above = previous[index]
            upper_left = (
                previous[index - bytes_per_pixel] if index >= bytes_per_pixel else 0
            )
            if filter_type == 1:
                row[index] = (row[index] + left) & 255
            elif filter_type == 2:
                row[index] = (row[index] + above) & 255
            elif filter_type == 3:
                row[index] = (row[index] + ((left + above) // 2)) & 255
            elif filter_type == 4:
                estimate = left + above - upper_left
                distance_left = abs(estimate - left)
                distance_above = abs(estimate - above)
                distance_upper_left = abs(estimate - upper_left)
                predictor = (
                    left
                    if distance_left <= distance_above
                    and distance_left <= distance_upper_left
                    else above
                    if distance_above <= distance_upper_left
                    else upper_left
                )
                row[index] = (row[index] + predictor) & 255
            elif filter_type != 0:
                raise ValueError('unsupported PNG filter')
        rows.append(row)
        previous = row

    counts = [0] * len(colors)
    for row in rows:
        for index in range(0, len(row), bytes_per_pixel):
            red, green, blue = row[index], row[index + 1], row[index + 2]
            for color_index, (wanted_red, wanted_green, wanted_blue) in enumerate(colors):
                if (
                    abs(red - wanted_red) <= tolerance
                    and abs(green - wanted_green) <= tolerance
                    and abs(blue - wanted_blue) <= tolerance
                ):
                    counts[color_index] += 1
    return all(count >= min_count for count in counts), counts, width, height


def _write_inner(folder: Path, app: Path, secret: Path) -> Path:
    inner = folder / 'run_in_session.py'
    inner.write_text(
        f'''import os, subprocess, sys
from pathlib import Path
app = Path(sys.argv[1])
secret = Path(sys.argv[2])
password = secret.read_text().strip()
env = os.environ.copy()
started = subprocess.run(
    ['gnome-keyring-daemon', '--unlock', '--components=secrets'],
    input=password + '\\n', text=True, capture_output=True, env=env)
if started.returncode != 0:
    sys.stderr.write(started.stderr)
    raise SystemExit(started.returncode)
for line in started.stdout.splitlines():
    if '=' in line:
        key, value = line.split('=', 1)
        if key == 'GNOME_KEYRING_CONTROL':
            env[key] = value
# Never expose the developer's real agent to the app.
env.pop('SSH_AUTH_SOCK', None)
command = [
    sys.executable, str(app / 'tool/run.py'), 'flutter', 'test', '--no-pub',
    '-d', 'linux', {TEST!r},
]
raise SystemExit(subprocess.call(command, cwd=str(app), env=env))
''',
        encoding='utf-8',
    )
    return inner


def _start_remote(folder: Path, toolchain: str):
    display = _free_display()
    auth = folder / 'xauthority'
    auth.touch(mode=0o600)
    subprocess.run(
        [
            'xauth', '-f', str(auth), 'add', display, 'MIT-MAGIC-COOKIE-1',
            secrets.token_hex(16),
        ],
        check=True,
    )
    tool_bin = Path(toolchain) / 'vnc-verify/usr/bin'
    password_file = folder / 'vnc-password'
    password_file.write_bytes(
        subprocess.check_output(
            [str(tool_bin / 'vncpasswd'), '-f'],
            input=(FIXTURE_PASSWORD + '\n').encode('latin1'),
        )
    )
    password_file.chmod(0o600)
    vnc_port = _reserve_port()
    fixture_home = folder / 'fixture-home'
    fixture_tmp = folder / 'fixture-tmp'
    for path in (
        fixture_home,
        fixture_tmp,
        folder / 'fixture-data',
        folder / 'fixture-config',
        folder / 'fixture-cache',
    ):
        path.mkdir(parents=True, exist_ok=True)
    env = os.environ.copy()
    env.update(
        DISPLAY=display,
        XAUTHORITY=str(auth),
        GDK_BACKEND='x11',
        HOME=str(fixture_home),
        TMPDIR=str(fixture_tmp),
        XDG_DATA_HOME=str(folder / 'fixture-data'),
        XDG_CONFIG_HOME=str(folder / 'fixture-config'),
        XDG_CACHE_HOME=str(folder / 'fixture-cache'),
    )
    log = (folder / 'vnc-server.log').open('w+', encoding='utf-8')
    server = subprocess.Popen(
        [
            str(tool_bin / 'Xvnc'), display,
            '-geometry', '640x480',
            '-depth', '24',
            '-auth', str(auth),
            '-nolisten', 'tcp',
            '-interface', '127.0.0.1',
            '-rfbport', str(vnc_port),
            '-SecurityTypes', 'VncAuth',
            '-PasswordFile', str(password_file),
            '-AlwaysShared',
        ],
        stdout=log,
        stderr=log,
        env=env,
    )
    return display, vnc_port, env, log, server


def _start_gtk(folder: Path, fixture_env: dict[str, str]):
    log = (folder / 'gtk.log').open('w+', encoding='utf-8')
    process = subprocess.Popen(
        [sys.executable, str(APP / 'tool/fixtures/vnc_desktop.py'), str(folder)],
        env=fixture_env,
        stdout=log,
        stderr=log,
    )
    return process, log


def _run_flutter(folder: Path, phase: Path, toolchain: str) -> int:
    home = folder / 'home'
    data = folder / 'vault'
    runtime = folder / 'runtime'
    tmp = folder / 'tmp'
    for path in (
        home,
        data,
        runtime,
        tmp,
        folder / 'xdg-data',
        folder / 'xdg-config',
        folder / 'xdg-cache',
    ):
        path.mkdir(parents=True, exist_ok=True)
    runtime.chmod(0o700)
    secret = folder / 'keyring-secret'
    secret.write_text(secrets.token_urlsafe(32), encoding='utf-8')
    secret.chmod(0o600)
    inner = _write_inner(folder, APP, secret)
    env = os.environ.copy()
    env.update(
        GDK_BACKEND='x11',
        HOME=str(home),
        SHELL='/bin/sh',
        TMPDIR=str(tmp),
        XDG_DATA_HOME=str(folder / 'xdg-data'),
        XDG_CONFIG_HOME=str(folder / 'xdg-config'),
        XDG_CACHE_HOME=str(folder / 'xdg-cache'),
        XDG_RUNTIME_DIR=str(runtime),
        SALP_DATA_DIR=str(data),
        SALP_VNC_FIXTURE=str(folder),
        SALP_TOOLCHAIN=toolchain,
        SALP_UI_EVIDENCE=str(phase),
    )
    for key in (
        'DISPLAY',
        'XAUTHORITY',
        'WAYLAND_DISPLAY',
        'DBUS_SESSION_BUS_ADDRESS',
        'SSH_AUTH_SOCK',
        'GNOME_KEYRING_CONTROL',
        'GNOME_KEYRING_PID',
    ):
        env.pop(key, None)
    command = [
        'dbus-run-session', '--', 'xvfb-run', '-a', '-s',
        '-screen 0 1280x900x24', sys.executable, str(inner), str(APP),
        str(secret),
    ]
    log_path = folder / 'flutter-test.log'
    with log_path.open('w+', encoding='utf-8') as log:
        process = subprocess.Popen(
            command,
            cwd=str(APP),
            env=env,
            stdout=log,
            stderr=subprocess.STDOUT,
            start_new_session=True,
        )
        try:
            return process.wait(timeout=600)
        except subprocess.TimeoutExpired:
            _stop_group(process)
            return 124


def _copy_evidence(folder: Path, phase: Path) -> None:
    for name in ('vnc-server.log', 'gtk.log', 'flutter-test.log', 'events.jsonl'):
        source = folder / name
        if source.is_file():
            shutil.copy2(source, phase / name)


def main() -> int:
    check_only = '--check' in sys.argv[1:]
    toolchain = _toolchain()
    if check_only:
        return _check_binaries(toolchain)
    if not (REPO / 'docs/verification/flutter-spike').is_dir():
        raise SystemExit('evidence root docs/verification/flutter-spike is missing')
    EVIDENCE_ROOT.mkdir(parents=True, exist_ok=True)
    captured = datetime.datetime.now(datetime.timezone.utc)
    phase = EVIDENCE_ROOT / f'phase-{captured.strftime("%Y%m%dT%H%M%S.%fZ")}'
    phase.mkdir()
    before = _source_hashes()
    TMP_BASE.mkdir(parents=True, exist_ok=True)
    status = 'FAIL'
    error = None
    flutter_exit = None
    marker_count = 0
    test_skipped = False
    png_ok = False
    png_counts: list[int] = []
    png_size = None
    display = None
    vnc_port = None
    after = before
    processes: list[subprocess.Popen] = []
    logs = []
    with tempfile.TemporaryDirectory(prefix='salp-vnc-ui-', dir=str(TMP_BASE)) as temporary:
        folder = Path(temporary)
        try:
            display, vnc_port, fixture_env, vnc_log, server = _start_remote(
                folder, toolchain
            )
            processes.append(server)
            logs.append(vnc_log)
            _wait_for(
                lambda: Path(f'/tmp/.X11-unix/X{display[1:]}').exists()
                or server.poll() is not None,
                10,
                'private Xvnc display',
            )
            if server.poll() is not None:
                vnc_log.seek(0)
                raise RuntimeError('Xvnc failed: ' + vnc_log.read())
            gtk, gtk_log = _start_gtk(folder, fixture_env)
            processes.append(gtk)
            logs.append(gtk_log)
            _wait_for(
                lambda: (folder / 'ready').exists() or gtk.poll() is not None,
                10,
                'GTK desktop fixture',
            )
            if gtk.poll() is not None:
                gtk_log.seek(0)
                raise RuntimeError('GTK fixture failed: ' + gtk_log.read())
            focus_deadline = time.monotonic() + 10
            while time.monotonic() < focus_deadline:
                try:
                    focused = subprocess.run(
                        [
                            'xdotool', 'search', '--name', 'salp-vnc-fixture',
                            'windowfocus', '--sync',
                        ],
                        env=fixture_env,
                        capture_output=True,
                        text=True,
                        timeout=5,
                    )
                except subprocess.TimeoutExpired:
                    time.sleep(0.05)
                    continue
                if focused.returncode == 0:
                    break
                time.sleep(0.05)
            else:
                raise RuntimeError('GTK fixture window did not focus')
            (folder / 'public.json').write_text(
                json.dumps(
                    {
                        'vnc_port': vnc_port,
                        'display': display,
                        'events': str(folder / 'events.jsonl'),
                        'password': FIXTURE_PASSWORD,
                        'width': 640,
                        'height': 480,
                    }
                ),
                encoding='utf-8',
            )
            flutter_exit = _run_flutter(folder, phase, toolchain)
            log_text = (
                (folder / 'flutter-test.log').read_text(encoding='utf-8')
                if (folder / 'flutter-test.log').is_file()
                else ''
            )
            marker_count = log_text.count(MARKER)
            test_skipped = 'All tests skipped' in log_text
            screenshot = phase / 'vnc-active.png'
            if screenshot.is_file() and screenshot.stat().st_size > 0:
                png_ok, png_counts, png_width, png_height = _png_has_colors(
                    screenshot,
                    [(255, 0, 0), (0, 0, 255)],
                    min_count=100,
                )
                png_size = [png_width, png_height]
        except Exception as exc:
            error = f'{type(exc).__name__}: {exc}'
        finally:
            for process in reversed(processes):
                _stop(process)
            for log in logs:
                log.flush()
                log.close()
            _copy_evidence(folder, phase)
            after = _source_hashes()

    hashes_unchanged = before == after
    if (
        error is None
        and flutter_exit == 0
        and marker_count == 1
        and not test_skipped
        and hashes_unchanged
        and png_ok
    ):
        status = 'PASS'
    elif error is None:
        if flutter_exit != 0:
            error = f'Flutter test exited {flutter_exit}'
        elif test_skipped:
            error = 'Flutter test was skipped'
        elif marker_count != 1:
            error = f'acceptance marker count was {marker_count}, expected 1'
        elif not hashes_unchanged:
            error = 'a source file changed during the run'
        elif not png_ok:
            error = 'VNC active screenshot missing or lacked known red/blue pixels'
    result = {
        'captured_at': captured.isoformat(),
        'status': status,
        'scope': 'native Linux Flutter direct VNC UI; seven source hashes; dialog lifecycle fix included',
        'displays': {
            'remote_vnc_gtk': display,
            'flutter': 'xvfb-run -a (separate X server)',
        },
        'vnc_port': vnc_port,
        'flutter_exit': flutter_exit,
        'marker': MARKER,
        'marker_occurrences': marker_count,
        'test_skipped': test_skipped,
        'screenshot': {
            'file': 'vnc-active.png',
            'size': png_size,
            'red_pixels': png_counts[0] if len(png_counts) > 0 else 0,
            'blue_pixels': png_counts[1] if len(png_counts) > 1 else 0,
            'known_colors_ok': png_ok,
        },
        'source_hashes_before': before,
        'source_hashes_after': after,
        'source_hashes_unchanged': hashes_unchanged,
        'logs': [
            name
            for name in ('vnc-server.log', 'gtk.log', 'flutter-test.log', 'events.jsonl')
            if (phase / name).is_file()
        ],
        'wrapper_checks': {
            'flutter_exit_zero': flutter_exit == 0,
            'acceptance_marker_once': marker_count == 1,
            'test_not_skipped': not test_skipped,
            'screenshot_known_colors': png_ok,
            'source_hashes_unchanged': hashes_unchanged,
        },
        'error': error,
    }
    (phase / 'result.json').write_text(
        json.dumps(result, indent=2, ensure_ascii=False) + '\n', encoding='utf-8'
    )
    if status == 'PASS':
        print(f'verify_vnc_ui: PASS vnc-ui/native evidence={phase}')
        return 0
    print(f'verify_vnc_ui: FAIL {error}; evidence={phase}')
    return 1


if __name__ == '__main__':
    raise SystemExit(main())
