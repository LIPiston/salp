#!/usr/bin/env python3
"""Isolated FreeRDP sample-server fixture for the native RDP UI acceptance.

``--check`` starts one private loopback fixture and drives the real native
bridge once with the same 1280x720 request the Flutter UI uses.  It proves the
four gates the UI test depends on:

* the TLS certificate prompt is observable and carries the fixture fingerprint;
* the negotiated framebuffer size is observable;
* pointer input reaches the server and produces a locatable log line;
* keyboard scan codes reach the server and produce a locatable log line.

Without ``--check`` the wrapper starts the same fixture, records a real
``public.json`` in the fixture root, runs one Flutter Linux integration test
under an isolated HOME/XDG/D-Bus/Xvfb tree with a private gnome-keyring
unlocked from a random one-shot secret, and keeps ``server.log``,
``flutter-test.log`` and ``result.json`` under
``docs/verification/flutter-spike/rdp-ui/phase-<UTC>/``.  It hashes the
product and fixture sources before and after, and only reports PASS when the
test exits 0, the acceptance marker occurs exactly once, and no hash changed.

Only a loopback TCP proxy is exposed; the FreeRDP sample server itself listens
on a Unix socket and never on the LAN.  Every process and directory this
wrapper creates is owned by it and removed in ``finally`` blocks.
"""
from __future__ import annotations

import ctypes
import datetime
import hashlib
import json
import os
from pathlib import Path
import secrets
import select
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import threading
import time

sys.path.insert(0, str(Path(__file__).resolve().parent))

from fixture_rdp_socket import socket_path

APP = Path(__file__).resolve().parents[1]
REPO = APP.parents[1]
SCRATCH = Path('/tmp/opencode/salp-rdp-ui')
TMP_BASE = SCRATCH / 'tmp'
EVIDENCE_ROOT = REPO / 'docs/verification/flutter-spike/rdp-ui'
LIBRARY = APP / 'build/native-rdp/libsalp_rdp.so'

DEFAULT_TEST = 'integration_test/rdp_ui_flow_test.dart'
MARKER = 'SALP_RDP_UI_ACCEPTANCE_OK'
HOST = '127.0.0.1'
USER = 'fixture'
PASSWORD = 'fixture-password'
COMMON_NAME = 'salp-fixture.invalid'
REQUESTED = (1280, 720)
FULL_RUN_TIMEOUT = 900

SOURCE_FILES = (
    'apps/salp/lib/core/rdp.dart',
    'apps/salp/lib/ui/workbench.dart',
    'apps/salp/lib/ui/vnc_view.dart',
    'apps/salp/native/rdp_bridge.cc',
    'apps/salp/tool/verify_rdp.py',
    'apps/salp/tool/fixture_rdp_socket.py',
    'apps/salp/tool/verify_rdp_ui.py',
)

# The pointer/keyboard event lines are emitted at DEBUG.  TRACE is used only by
# --check, to calibrate the surrounding log stream without depending on it.
CHECK_LOG_LEVEL = 'TRACE'
FULL_LOG_LEVEL = 'DEBUG'


def _toolchain() -> str:
    """Resolve the parent's toolchain before the child HOME is isolated."""
    provided = os.environ.get('SALP_TOOLCHAIN')
    if provided:
        return provided
    return str(Path.home() / '.local/share/salp-flutter-spike')


def _reserve_port() -> int:
    with socket.socket() as sock:
        sock.bind((HOST, 0))
        return int(sock.getsockname()[1])


def _normalize_fingerprint(text: str) -> str:
    value = text.strip()
    if '=' in value:
        value = value.split('=', 1)[1]
    return value.replace(':', '').replace(' ', '').lower()


def _is_sha256(value: str) -> bool:
    return len(value) == 64 and all(character in '0123456789abcdef' for character in value)


def _sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open('rb') as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b''):
            digest.update(chunk)
    return digest.hexdigest()


def _source_hashes() -> dict[str, str]:
    return {relative: _sha256(REPO / relative) for relative in SOURCE_FILES}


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


def _tail(path: Path, limit: int = 8000) -> str:
    try:
        text = path.read_text(encoding='utf-8', errors='replace')
    except OSError:
        return ''
    return text[-limit:]


def _prerequisites() -> tuple[bool, dict[str, str | None]]:
    tools: dict[str, str | None] = {}
    ok = True
    for name in (
        'sfreerdp-server3',
        'openssl',
        'stdbuf',
        'dbus-run-session',
        'xvfb-run',
        'xdotool',
    ):
        path = shutil.which(name)
        tools[name] = path
        ok = ok and bool(path)
    if not LIBRARY.is_file():
        ok = False
    return ok, tools


def _pump(client: socket.socket, unix: Path, stop: threading.Event) -> None:
    """Forward one TCP client to the sample server's Unix socket, both ways."""
    peer = socket.socket(socket.AF_UNIX)
    try:
        peer.connect(str(unix))
        while not stop.is_set():
            readers, _, _ = select.select([client, peer], [], [], 0.5)
            for source in readers:
                data = source.recv(65536)
                if not data:
                    return
                (peer if source is client else client).sendall(data)
    except OSError:
        pass
    finally:
        client.close()
        peer.close()


def _accept_loop(
    listener: socket.socket, unix: Path, stop: threading.Event
) -> None:
    while not stop.is_set():
        try:
            client, _ = listener.accept()
        except socket.timeout:
            continue
        except OSError:
            return
        threading.Thread(
            target=_pump, args=(client, unix, stop), daemon=True
        ).start()


def _start_fixture(folder: Path, log_level: str) -> dict:
    """Create the certificate, Unix-socket server and loopback proxy."""
    subprocess.run(
        [
            'openssl', 'req', '-x509', '-newkey', 'rsa:2048', '-nodes',
            '-keyout', str(folder / 'key.pem'),
            '-out', str(folder / 'cert.pem'),
            '-days', '1', '-subj', f'/CN={COMMON_NAME}',
        ],
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    raw_fingerprint = subprocess.check_output(
        [
            'openssl', 'x509', '-in', str(folder / 'cert.pem'),
            '-noout', '-fingerprint', '-sha256',
        ],
        text=True,
    )
    fingerprint = _normalize_fingerprint(raw_fingerprint)
    if not _is_sha256(fingerprint):
        raise RuntimeError(f'unexpected certificate fingerprint: {raw_fingerprint!r}')

    listener = socket.socket()
    listener.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    listener.bind((HOST, 0))
    listener.listen()
    listener.settimeout(0.5)
    port = int(listener.getsockname()[1])

    server_home = folder / 'server-home'
    server_home.mkdir()
    env = os.environ.copy()
    env['WLOG_LEVEL'] = log_level
    env['HOME'] = str(server_home)
    env['TMPDIR'] = str(folder)
    log_path = folder / 'server.log'
    log = log_path.open('w+', encoding='utf-8')
    server = subprocess.Popen(
        [
            'stdbuf', '-oL', '-eL', 'sfreerdp-server3', '--local-only',
            f'--port={port}',
            f'--cert={folder}/cert.pem',
            f'--key={folder}/key.pem',
        ],
        stdout=log,
        stderr=log,
        env=env,
    )
    unix = socket_path(port, env)
    deadline = time.monotonic() + 10
    while not unix.exists() and time.monotonic() < deadline:
        if server.poll() is not None:
            break
        time.sleep(0.05)
    if not unix.exists():
        _stop(server)
        listener.close()
        log.close()
        raise RuntimeError('RDP fixture Unix socket did not start: ' + _tail(log_path))

    stop = threading.Event()
    thread = threading.Thread(
        target=_accept_loop, args=(listener, unix, stop), daemon=True
    )
    thread.start()
    return {
        'folder': folder,
        'port': port,
        'fingerprint': fingerprint,
        'listener': listener,
        'server': server,
        'log': log,
        'log_path': log_path,
        'unix': unix,
        'stop': stop,
        'accept_thread': thread,
    }


def _stop_fixture(fixture: dict | None) -> None:
    if fixture is None:
        return
    fixture['stop'].set()
    try:
        fixture['listener'].close()
    except OSError:
        pass
    _stop(fixture['server'])
    fixture['log'].close()


def _read_since(path: Path, offset: int) -> str:
    with path.open('rb') as handle:
        handle.seek(offset)
        return handle.read().decode('utf-8', errors='replace')


def _wait_line(
    path: Path, offset: int, predicate, timeout: float = 8.0
) -> tuple[str | None, str]:
    deadline = time.monotonic() + timeout
    text = ''
    while time.monotonic() < deadline:
        text = _read_since(path, offset)
        for line in text.splitlines():
            if predicate(line):
                return line, text
        time.sleep(0.05)
    return None, text


def _load_bridge() -> ctypes.CDLL:
    bridge = ctypes.CDLL(str(LIBRARY))
    bridge.salp_rdp_start.restype = ctypes.c_void_p
    bridge.salp_rdp_start.argtypes = [
        ctypes.c_char_p, ctypes.c_int, ctypes.c_char_p, ctypes.c_char_p,
        ctypes.c_char_p, ctypes.c_char_p, ctypes.c_char_p,
        ctypes.c_int, ctypes.c_int,
    ]
    for name in ('salp_rdp_state', 'salp_rdp_error', 'salp_rdp_stop', 'salp_rdp_free'):
        getattr(bridge, name).argtypes = [ctypes.c_void_p]
    bridge.salp_rdp_certificate.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int]
    bridge.salp_rdp_trust.argtypes = [ctypes.c_void_p, ctypes.c_int]
    bridge.salp_rdp_frame.argtypes = [
        ctypes.c_void_p, ctypes.c_void_p, ctypes.c_int,
        ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_int),
    ]
    bridge.salp_rdp_lock.argtypes = [ctypes.c_void_p, ctypes.c_int]
    bridge.salp_rdp_input.argtypes = [
        ctypes.c_void_p, ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_int,
    ]
    return bridge


def _probe_session(fixture: dict, label: str) -> dict:
    """Drive the real bridge once and calibrate the four fixture gates."""
    folder = fixture['folder']
    probe_root = folder / f'probe-{label}'
    for name in ('home', 'config', 'data', 'cache'):
        (probe_root / name).mkdir(parents=True)
    client_config = probe_root / 'freerdp'

    saved = {
        key: os.environ.get(key)
        for key in (
            'HOME', 'XDG_CONFIG_HOME', 'XDG_DATA_HOME', 'XDG_CACHE_HOME',
            'WLOG_LEVEL',
        )
    }
    os.environ['HOME'] = str(probe_root / 'home')
    os.environ['XDG_CONFIG_HOME'] = str(probe_root / 'config')
    os.environ['XDG_DATA_HOME'] = str(probe_root / 'data')
    os.environ['XDG_CACHE_HOME'] = str(probe_root / 'cache')
    # Keep the in-process client's INFO stream out of this wrapper's stdout so
    # --check stays machine-readable.  The fixture server already has its own
    # WLOG_LEVEL and is unaffected.
    os.environ['WLOG_LEVEL'] = 'OFF'

    bridge = None
    handle = None
    width = ctypes.c_int()
    height = ctypes.c_int()
    details = ''
    cert_prompt = False
    frame_seen = False
    connect_error = None
    gates: dict[str, dict] = {}

    def restore_environment() -> None:
        for key, value in saved.items():
            if value is None:
                os.environ.pop(key, None)
            else:
                os.environ[key] = value

    try:
        bridge = _load_bridge()
        handle = bridge.salp_rdp_start(
            HOST.encode(), fixture['port'], USER.encode(), PASSWORD.encode(),
            b'', COMMON_NAME.encode(), str(client_config).encode(),
            REQUESTED[0], REQUESTED[1],
        )
        if not handle:
            raise RuntimeError('salp_rdp_start returned NULL')

        deadline = time.monotonic() + 30
        while time.monotonic() < deadline:
            state = bridge.salp_rdp_state(handle)
            if state == 2:
                buffer = ctypes.create_string_buffer(16385)
                length = bridge.salp_rdp_certificate(handle, buffer, 16385)
                if length > 0:
                    details = buffer.raw[:length].decode('utf-8', errors='replace')
                    cert_prompt = True
                    bridge.salp_rdp_trust(handle, 1)
                else:
                    bridge.salp_rdp_trust(handle, 0)
            elif state == 1:
                size = bridge.salp_rdp_frame(
                    handle, None, 0, ctypes.byref(width), ctypes.byref(height)
                )
                if size < 0:
                    pixels = ctypes.create_string_buffer(-size)
                    if bridge.salp_rdp_frame(
                        handle, pixels, -size,
                        ctypes.byref(width), ctypes.byref(height),
                    ) > 0:
                        frame_seen = True
                        break
                elif size > 0:
                    frame_seen = True
                    break
            elif state in (-1, 3):
                connect_error = (
                    f'state={state} code={bridge.salp_rdp_error(handle):x}'
                )
                break
            time.sleep(0.02)
        if connect_error is None and not frame_seen:
            connect_error = 'timed out waiting for a framebuffer'

        normalized_details = details.replace(':', '').lower()
        fingerprint_in_details = fixture['fingerprint'] in normalized_details
        common_name_in_details = COMMON_NAME.lower() in details.lower()
        certificate_ok = (
            cert_prompt and frame_seen and fingerprint_in_details
            and common_name_in_details
        )
        if certificate_ok:
            certificate_reason = None
        elif not cert_prompt:
            certificate_reason = 'no certificate prompt was observed'
        elif not frame_seen:
            certificate_reason = f'certificate accepted but no frame arrived ({connect_error})'
        elif not fingerprint_in_details:
            certificate_reason = 'certificate details lacked the normalized fixture SHA-256'
        else:
            certificate_reason = f'certificate details lacked CN {COMMON_NAME}'
        gates['certificate'] = {
            'ok': certificate_ok,
            'prompt_observed': cert_prompt,
            'confirmed': cert_prompt and frame_seen,
            'expected_sha256': fixture['fingerprint'],
            'normalized_in_details': fingerprint_in_details,
            'common_name_in_details': common_name_in_details,
            'details_lines': details.splitlines(),
            'reason': certificate_reason,
        }

        negotiated = (width.value, height.value)
        resolution_ok = frame_seen and negotiated[0] > 0 and negotiated[1] > 0
        gates['resolution'] = {
            'ok': resolution_ok,
            'requested': list(REQUESTED),
            'negotiated': list(negotiated),
            'matches_request': list(negotiated) == list(REQUESTED),
            'frame_observed': frame_seen,
            'reason': None if resolution_ok else f'no usable framebuffer ({connect_error})',
        }

        pointer_input = False
        pointer_line = None
        if resolution_ok and handle is not None:
            offset = fixture['log_path'].stat().st_size
            moves = (
                (0, 0x0800, 200, 150),
                (0, 0x9000, 200, 150),
                (0, 0x1000, 200, 150),
                (0, 0x0800, 400, 300),
            )
            pointer_input = all(
                bridge.salp_rdp_input(handle, *args) == 1 for args in moves
            )
            pointer_line, _ = _wait_line(
                fixture['log_path'], offset,
                lambda line: 'tf_peer_mouse_event' in line.lower()
                and 'pos:400,300' in line.lower(),
            )
        pointer_ok = bool(pointer_input and pointer_line)
        gates['pointer'] = {
            'ok': pointer_ok,
            'input_accepted': pointer_input,
            'observable': pointer_line is not None,
            'line': pointer_line,
            'reason': None if pointer_ok else (
                'native input was rejected'
                if not pointer_input
                else 'no mouse event line appeared in server.log'
            ),
        }

        keyboard_input = False
        keyboard_line = None
        if resolution_ok and handle is not None:
            offset = fixture['log_path'].stat().st_size
            # Same physical path as the UI's Ctrl-C: ctrl down, C down/up,
            # ctrl up, so the server must log scan code 0x002e.
            keys = (
                (1, 0x0000, 0x1d, 0),
                (1, 0x0000, 0x2e, 0),
                (1, 0x8000, 0x2e, 0),
                (1, 0x8000, 0x1d, 0),
            )
            keyboard_input = all(
                bridge.salp_rdp_input(handle, *args) == 1 for args in keys
            )
            keyboard_line, _ = _wait_line(
                fixture['log_path'], offset,
                lambda line: 'tf_peer_keyboard_event' in line.lower()
                and 'code:0x002e' in line.lower(),
            )
        keyboard_ok = bool(keyboard_input and keyboard_line)
        gates['keyboard'] = {
            'ok': keyboard_ok,
            'input_accepted': keyboard_input,
            'observable': keyboard_line is not None,
            'scan_code': '0x002e',
            'line': keyboard_line,
            'reason': None if keyboard_ok else (
                'native input was rejected'
                if not keyboard_input
                else 'no keyboard scan-code line appeared in server.log'
            ),
        }
        return gates
    finally:
        if bridge is not None and handle:
            bridge.salp_rdp_stop(handle)
            deadline = time.monotonic() + 10
            while (
                bridge.salp_rdp_state(handle) not in (-1, 3)
                and time.monotonic() < deadline
            ):
                time.sleep(0.05)
            if bridge.salp_rdp_state(handle) in (-1, 3):
                bridge.salp_rdp_free(handle)
        restore_environment()


def _gate_reasons(gates: dict) -> list[str]:
    return [
        f'{name}: {gate["reason"]}'
        for name, gate in gates.items()
        if not gate.get('ok')
    ]


def _gates_ok(gates: dict) -> bool:
    return bool(gates) and all(gate.get('ok') for gate in gates.values())


def _write_public(folder: Path, fixture: dict, gates: dict, evidence: str) -> dict:
    width, height = gates['resolution']['negotiated']
    document = {
        'host': HOST,
        'port': fixture['port'],
        'cert_sha256': fixture['fingerprint'],
        'user': USER,
        'password': PASSWORD,
        'width': width,
        'height': height,
        'evidence': evidence,
        'server_log': str(fixture['log_path']),
    }
    (folder / 'public.json').write_text(
        json.dumps(document, indent=2) + '\n', encoding='utf-8'
    )
    return json.loads((folder / 'public.json').read_text(encoding='utf-8'))


def _check() -> int:
    payload: dict = {
        'mode': 'check',
        'toolchain': _toolchain(),
        'library': str(LIBRARY),
    }
    ok, tools = _prerequisites()
    payload['tools'] = tools
    payload['prerequisites_ok'] = ok
    if not ok:
        missing = [name for name, path in tools.items() if not path]
        if not LIBRARY.is_file():
            missing.append(str(LIBRARY))
        payload.update(
            status='failed',
            error='missing prerequisite: ' + ', '.join(missing),
        )
        print(json.dumps(payload, indent=2, ensure_ascii=False))
        return 1

    TMP_BASE.mkdir(parents=True, exist_ok=True)
    fixture = None
    with tempfile.TemporaryDirectory(
        prefix='salp-rdp-check-', dir=str(TMP_BASE)
    ) as temporary:
        folder = Path(temporary)
        try:
            fixture = _start_fixture(folder, CHECK_LOG_LEVEL)
            gates = _probe_session(fixture, 'check')
            payload['fixture'] = {
                'server': 'sfreerdp-server3 --local-only sample server',
                'host': HOST,
                'port': fixture['port'],
                'log_level': CHECK_LOG_LEVEL,
                'server_log': str(fixture['log_path']),
            }
            payload['gates'] = gates
            if _gates_ok(gates):
                payload['status'] = 'ok'
                payload['public_json'] = _write_public(
                    folder, fixture, gates, str(EVIDENCE_ROOT)
                )
                print(json.dumps(payload, indent=2, ensure_ascii=False))
                return 0
            payload['status'] = 'failed'
            payload['error'] = '; '.join(_gate_reasons(gates))
            payload['server_log_excerpt'] = _tail(fixture['log_path'])
            print(json.dumps(payload, indent=2, ensure_ascii=False))
            return 1
        except Exception as exc:
            payload['status'] = 'failed'
            payload['error'] = f'{type(exc).__name__}: {exc}'
            if fixture is not None:
                payload['server_log_excerpt'] = _tail(fixture['log_path'])
            print(json.dumps(payload, indent=2, ensure_ascii=False))
            return 1
        finally:
            _stop_fixture(fixture)


def _test_argument(arguments: list[str]) -> str:
    extra = [argument for argument in arguments if argument != '--check']
    if len(extra) > 1:
        raise SystemExit('usage: verify_rdp_ui.py [--check] [<test.dart>]')
    candidate = Path(extra[0] if extra else DEFAULT_TEST)
    absolute = (candidate if candidate.is_absolute() else APP / candidate).resolve()
    try:
        relative = absolute.relative_to(APP)
    except ValueError as error:
        raise SystemExit(f'test path is outside {APP}: {candidate}') from error
    if not absolute.is_file():
        raise SystemExit(f'test file is missing: {relative.as_posix()}')
    return relative.as_posix()


def _write_inner(folder: Path) -> Path:
    """Write the session script that owns the private keyring and the test."""
    inner = folder / 'run_in_session.py'
    inner.write_text(
        '''import os, subprocess, sys
from pathlib import Path
app = Path(sys.argv[1])
secret = Path(sys.argv[2])
test = sys.argv[3]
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
if 'GNOME_KEYRING_CONTROL' not in env:
    sys.stderr.write('GNOME_KEYRING_CONTROL missing; relying on D-Bus activation\\n')
# Never expose the developer's real agent or keyring to the app.
env.pop('SSH_AUTH_SOCK', None)
command = [
    sys.executable, str(app / 'tool/run.py'), 'flutter', 'test', '--no-pub',
    '-d', 'linux', test,
]
raise SystemExit(subprocess.call(command, cwd=str(app), env=env))
''',
        encoding='utf-8',
    )
    return inner


def _run_flutter(
    folder: Path, phase: Path, toolchain: str, test: str
) -> tuple[int, float, str]:
    home = folder / 'home'
    vault = folder / 'vault'
    runtime = folder / 'runtime'
    tmp = folder / 'tmp'
    for path in (
        home, vault, runtime, tmp,
        folder / 'xdg-data', folder / 'xdg-config', folder / 'xdg-cache',
    ):
        path.mkdir(parents=True, exist_ok=True)
    runtime.chmod(0o700)
    secret = folder / 'keyring-secret'
    secret.write_text(secrets.token_urlsafe(32), encoding='utf-8')
    secret.chmod(0o600)
    inner = _write_inner(folder)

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
        SALP_DATA_DIR=str(vault),
        SALP_RDP_FIXTURE=str(folder),
        SALP_RDP_PORT=str(_public_port(folder)),
        SALP_RDP_CERT_SHA256=_public_cert(folder),
        SALP_UI_EVIDENCE=str(phase),
        SALP_TOOLCHAIN=toolchain,
        LD_LIBRARY_PATH=str(APP / 'build/native-rdp'),
    )
    for key in (
        'DISPLAY',
        'XAUTHORITY',
        'WAYLAND_DISPLAY',
        'DBUS_SESSION_BUS_ADDRESS',
        'SSH_AUTH_SOCK',
        'GNOME_KEYRING_CONTROL',
        'GNOME_KEYRING_PID',
        'WLOG_LEVEL',
    ):
        env.pop(key, None)

    command = [
        'dbus-run-session', '--', 'xvfb-run', '-a', '-s',
        '-screen 0 1280x900x24', sys.executable, str(inner), str(APP),
        str(secret), test,
    ]
    log_path = folder / 'flutter-test.log'
    started = time.monotonic()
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
            code = process.wait(timeout=FULL_RUN_TIMEOUT)
        except subprocess.TimeoutExpired:
            _stop_group(process)
            code = 124
    elapsed = time.monotonic() - started
    return code, elapsed, log_path.read_text(encoding='utf-8', errors='replace')


def _public_document(folder: Path) -> dict:
    return json.loads((folder / 'public.json').read_text(encoding='utf-8'))


def _public_port(folder: Path) -> int:
    return int(_public_document(folder)['port'])


def _public_cert(folder: Path) -> str:
    return str(_public_document(folder)['cert_sha256'])


def _copy_evidence(folder: Path, phase: Path) -> None:
    for name in ('server.log', 'flutter-test.log', 'public.json'):
        source = folder / name
        if source.is_file():
            shutil.copy2(source, phase / name)


def _run(test: str) -> int:
    toolchain = _toolchain()
    ok, tools = _prerequisites()
    if not ok:
        missing = [name for name, path in tools.items() if not path]
        if not LIBRARY.is_file():
            missing.append(str(LIBRARY))
        print('verify_rdp_ui: missing prerequisite: ' + ', '.join(missing))
        return 1
    evidence_base = REPO / 'docs/verification/flutter-spike'
    if not evidence_base.is_dir():
        raise SystemExit(f'approved evidence directory is missing: {evidence_base}')
    EVIDENCE_ROOT.mkdir(parents=True, exist_ok=True)

    captured = datetime.datetime.now(datetime.timezone.utc)
    phase = EVIDENCE_ROOT / f'phase-{captured.strftime("%Y%m%dT%H%M%S.%fZ")}'
    phase.mkdir()
    before = _source_hashes()
    TMP_BASE.mkdir(parents=True, exist_ok=True)

    status = 'FAIL'
    error = None
    flutter_exit = None
    flutter_seconds = None
    marker_count = 0
    gates: dict = {}
    fixture = None
    after = before
    log_text = ''

    with tempfile.TemporaryDirectory(
        prefix='salp-rdp-ui-', dir=str(TMP_BASE)
    ) as temporary:
        folder = Path(temporary)
        try:
            fixture = _start_fixture(folder, FULL_LOG_LEVEL)
            gates = _probe_session(fixture, 'preflight')
            if not _gates_ok(gates):
                error = 'fixture preflight failed: ' + '; '.join(_gate_reasons(gates))
            else:
                _write_public(folder, fixture, gates, str(phase))
                flutter_exit, flutter_seconds, log_text = _run_flutter(
                    folder, phase, toolchain, test
                )
                marker_count = log_text.count(MARKER)
        except Exception as exc:
            error = f'{type(exc).__name__}: {exc}'
        finally:
            _stop_fixture(fixture)
            _copy_evidence(folder, phase)
            after = _source_hashes()

    hashes_unchanged = before == after
    if (
        error is None
        and flutter_exit == 0
        and marker_count == 1
        and hashes_unchanged
        and _gates_ok(gates)
    ):
        status = 'PASS'
    elif error is None:
        if flutter_exit != 0:
            error = f'Flutter test exited {flutter_exit}'
        elif marker_count != 1:
            error = f'acceptance marker count was {marker_count}, expected 1'
        elif not hashes_unchanged:
            error = 'a source file changed during the run'
        elif not _gates_ok(gates):
            error = 'fixture gates were not green'

    public_readback = None
    if (phase / 'public.json').is_file():
        public_readback = json.loads(
            (phase / 'public.json').read_text(encoding='utf-8')
        )

    result = {
        'captured_at': captured.isoformat(),
        'status': status,
        'scope': 'native Linux Flutter RDP UI; isolated FreeRDP sample server; four calibrated fixture gates',
        'test': test,
        'toolchain': toolchain,
        'fixture': {
            'server': 'sfreerdp-server3 --local-only sample server',
            'host': HOST,
            'port': public_readback['port'] if public_readback else None,
            'log_level': FULL_LOG_LEVEL,
        },
        'public_json': public_readback,
        'gates': gates,
        'flutter': {'exit': flutter_exit, 'seconds': flutter_seconds},
        'marker': MARKER,
        'marker_occurrences': marker_count,
        'source_hashes_before': before,
        'source_hashes_after': after,
        'source_hashes_unchanged': hashes_unchanged,
        'logs': [
            name
            for name in ('server.log', 'flutter-test.log', 'public.json')
            if (phase / name).is_file()
        ],
        'error': error,
    }
    (phase / 'result.json').write_text(
        json.dumps(result, indent=2, ensure_ascii=False) + '\n', encoding='utf-8'
    )
    if status == 'PASS':
        print(f'verify_rdp_ui: PASS evidence={phase}')
        return 0
    print(f'verify_rdp_ui: FAIL {error}; evidence={phase}')
    return 1


def main() -> int:
    check_only = '--check' in sys.argv[1:]
    if check_only:
        return _check()
    test = _test_argument(sys.argv[1:])
    return _run(test)


if __name__ == '__main__':
    raise SystemExit(main())
