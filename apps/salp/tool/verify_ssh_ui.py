#!/usr/bin/env python3
"""Launch the isolated native SSH/SFTP UI flow.

The fixture owns one loopback sshd, one ephemeral Ed25519 host key, one
ephemeral Ed25519 client key in a temporary ssh-agent, and one private SFTP
start directory.  ``internal-sftp -d`` makes that directory the SFTP default
without changing the account's passwd home or using a chroot.  SSH exec still
runs under the account shell; the test therefore writes only to absolute paths
inside this fixture directory.

All Flutter state lives below a temporary SALP_DATA_DIR / XDG tree, and this
wrapper does not intentionally open the user's application vault or SSH
configuration.  The SSH exec shell is the current account's real login shell,
not a chroot; startup files may therefore be read from the account home, while
all operational writes made by the test stay in the owned temporary fixture
directories.
"""
from __future__ import annotations

import getpass
import json
import os
from pathlib import Path
import secrets
import socket
import subprocess
import sys
import tempfile
import time

APP = Path(__file__).resolve().parents[1]
SCRATCH = Path('/tmp/opencode/salp-ssh-sftp-ui')
TMP_BASE = SCRATCH / 'tmp'
REMOTE_BASE = SCRATCH / 'remote'
EVIDENCE = APP.parents[1] / 'docs/verification/flutter-spike'

SSHD = '/usr/bin/sshd'
TEST = 'integration_test/ssh_sftp_flow_test.dart'
FIXTURE_NAME = 'salp-sftp-fixture.txt'
FIXTURE_CONTENT = 'salp-sftp-fixture-only'
FIRST_MARKER = 'ssh-executed.txt'
FIRST_MARKER_CONTENT = 'SALP_SSH_UI_EXECUTED'
SECOND_MARKER = 'ssh-after-sftp.txt'
SECOND_MARKER_CONTENT = 'SALP_SSH_AFTER_SFTP'


def _reserve_port() -> int:
    with socket.socket() as sock:
        sock.bind(('127.0.0.1', 0))
        return int(sock.getsockname()[1])


def _wait_for(predicate, timeout: float, description: str) -> None:
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if predicate():
            return
        time.sleep(0.05)
    raise RuntimeError(f'timed out waiting for {description}')


def _stop(process: subprocess.Popen) -> None:
    """Terminate only the process this wrapper created, then reap it."""
    if process.poll() is not None:
        process.wait()
        return
    process.terminate()
    try:
        process.wait(timeout=5)
    except subprocess.TimeoutExpired:
        process.kill()
        process.wait()


def _toolchain() -> str:
    """Resolve the parent's toolchain before the child HOME is isolated."""
    provided = os.environ.get('SALP_TOOLCHAIN')
    if provided:
        return provided
    return str(Path.home() / '.local/share/salp-flutter-spike')


def _write_inner(folder: Path, app: Path, agent: Path, secret: Path) -> Path:
    inner = folder / 'run_in_session.py'
    inner.write_text(
        f'''import os, subprocess, sys
from pathlib import Path
app = Path(sys.argv[1])
agent = sys.argv[2]
secret = Path(sys.argv[3])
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
# The fixture ssh-agent is the only authentication source for the app.
env['SSH_AUTH_SOCK'] = agent
command = [
    sys.executable, str(app / 'tool/run.py'), 'flutter', 'test', '--no-pub',
    '-d', 'linux', {TEST!r},
]
raise SystemExit(subprocess.call(command, cwd=str(app), env=env))
''',
        encoding='utf-8',
    )
    return inner


def main() -> int:
    check_only = '--check' in sys.argv[1:]
    toolchain = _toolchain()
    TMP_BASE.mkdir(parents=True, exist_ok=True)
    REMOTE_BASE.mkdir(parents=True, exist_ok=True)
    if not EVIDENCE.is_dir():
        raise SystemExit(f'approved evidence directory is missing: {EVIDENCE}')

    with tempfile.TemporaryDirectory(
        prefix='salp-desktop-', dir=str(TMP_BASE)
    ) as temporary, tempfile.TemporaryDirectory(
        prefix='remote-', dir=str(REMOTE_BASE)
    ) as remote_temporary:
        folder = Path(temporary)
        remote = Path(remote_temporary)
        port = _reserve_port()
        username = getpass.getuser()

        for name in ('host_key', 'client_key'):
            subprocess.run(
                [
                    'ssh-keygen', '-q', '-t', 'ed25519', '-N', '',
                    '-f', str(folder / name),
                ],
                check=True,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
        (folder / 'authorized_keys').write_bytes(
            (folder / 'client_key.pub').read_bytes()
        )
        fingerprint = subprocess.check_output(
            ['ssh-keygen', '-lf', str(folder / 'host_key.pub')], text=True
        ).split()[1]

        fixture_path = remote / FIXTURE_NAME
        fixture_path.write_text(FIXTURE_CONTENT, encoding='utf-8')
        (folder / 'public.json').write_text(
            json.dumps(
                {
                    'port': port,
                    'username': username,
                    'fingerprint': fingerprint,
                    'remote_root': str(remote),
                    'fixture_name': FIXTURE_NAME,
                    'fixture_content': FIXTURE_CONTENT,
                    'ssh_marker': FIRST_MARKER,
                    'ssh_marker_content': FIRST_MARKER_CONTENT,
                    'ssh_marker2': SECOND_MARKER,
                    'ssh_marker2_content': SECOND_MARKER_CONTENT,
                }
            ),
            encoding='utf-8',
        )

        config = folder / 'sshd_config'
        config.write_text(
            f'''ListenAddress 127.0.0.1
Port {port}
HostKey {folder}/host_key
PidFile {folder}/sshd.pid
AuthorizedKeysFile {folder}/authorized_keys
StrictModes no
PasswordAuthentication no
KbdInteractiveAuthentication no
UsePAM no
AllowTcpForwarding yes
PermitRootLogin no
Subsystem sftp internal-sftp -d {remote}
LogLevel ERROR
''',
            encoding='utf-8',
        )

        probe = subprocess.run(
            [SSHD, '-t', '-f', str(config)],
            capture_output=True,
            text=True,
        )
        if probe.returncode != 0:
            sys.stderr.write(probe.stderr)
            return probe.returncode
        if check_only:
            print('verify_ssh_ui: sshd -t accepted')
            return 0

        agent_path = folder / 'agent.sock'
        daemon = None
        agent = None
        log = (folder / 'sshd.log').open('w+', encoding='utf-8')
        try:
            daemon = subprocess.Popen(
                [SSHD, '-D', '-e', '-f', str(config)],
                stdout=log,
                stderr=log,
            )
            agent = subprocess.Popen(
                ['ssh-agent', '-D', '-a', str(agent_path)],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
            _wait_for(agent_path.exists, 5, 'ssh-agent socket')
            agent_env = os.environ.copy()
            agent_env['SSH_AUTH_SOCK'] = str(agent_path)
            subprocess.run(
                ['ssh-add', str(folder / 'client_key')],
                env=agent_env,
                check=True,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
            _wait_for(
                lambda: daemon.poll() is not None
                or _port_open(port),
                5,
                'loopback sshd',
            )
            if daemon.poll() is not None:
                log.seek(0)
                sys.stderr.write(log.read())
                return 1

            data = folder / 'vault'
            home = folder / 'home'
            runtime = folder / 'runtime'
            for path in (
                data,
                home,
                runtime,
                folder / 'data',
                folder / 'config',
                folder / 'cache',
            ):
                path.mkdir(parents=True, exist_ok=True)
            runtime.chmod(0o700)

            secret = folder / 'keyring-secret'
            secret.write_text(secrets.token_urlsafe(32), encoding='utf-8')
            secret.chmod(0o600)
            inner = _write_inner(folder, APP, agent_path, secret)

            env = os.environ.copy()
            env.update(
                GDK_BACKEND='x11',
                HOME=str(home),
                SHELL='/bin/sh',
                TMPDIR=str(TMP_BASE),
                XDG_CACHE_HOME=str(folder / 'cache'),
                XDG_CONFIG_HOME=str(folder / 'config'),
                XDG_DATA_HOME=str(folder / 'data'),
                XDG_RUNTIME_DIR=str(runtime),
                SALP_DATA_DIR=str(data),
                SALP_SSH_FIXTURE=str(folder),
                SALP_TOOLCHAIN=toolchain,
                SALP_UI_EVIDENCE=str(EVIDENCE),
                SSH_AUTH_SOCK=str(agent_path),
            )
            # Do not inherit a developer's real agent or XDG state into the app.
            env.pop('DBUS_SESSION_BUS_ADDRESS', None)

            result = subprocess.run(
                [
                    'dbus-run-session', '--', 'xvfb-run', '-a',
                    sys.executable, str(inner), str(APP), str(agent_path),
                    str(secret),
                ],
                cwd=str(APP),
                env=env,
            )
        finally:
            if agent is not None:
                _stop(agent)
            if daemon is not None:
                _stop(daemon)
            log.close()
        return result.returncode


def _port_open(port: int) -> bool:
    try:
        with socket.create_connection(('127.0.0.1', port), timeout=0.1):
            return True
    except OSError:
        return False


if __name__ == '__main__':
    raise SystemExit(main())
