#!/usr/bin/env python3
"""Run salp against WsgiDAV on loopback in an ephemeral authenticated share.
Install tool/webdav-requirements.txt in SALP_TOOLCHAIN/webdav-verify first.
"""
import json
import os
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
import time

app = Path(__file__).resolve().parents[1]
base = Path(os.environ.get('SALP_TOOLCHAIN', str(Path.home() / '.local/share/salp-flutter-spike')))
python = base / 'webdav-verify/bin/python'
with tempfile.TemporaryDirectory(prefix='salp-webdav-') as temporary:
    root = Path(temporary)
    (root/'share').mkdir()
    with socket.socket() as sock:
        sock.bind(('127.0.0.1', 0))
        port = sock.getsockname()[1]
    config = {
        'host': '127.0.0.1', 'port': port, 'server': 'cheroot',
        'provider_mapping': {'/': str(root/'share')},
        'http_authenticator': {'accept_basic': True, 'accept_digest': False, 'default_to_digest': False},
        'simple_dc': {'user_mapping': {'/': {'fixture': {'password': 'fixture-only-password'}}}},
        'verbose': 3,
    }
    (root/'config.json').write_text(json.dumps(config))
    # Run the real provider, with faults at its actual truncate/write boundary.
    # A client-side mock cannot reproduce WsgiDAV's open(..., 'wb') semantics.
    launcher = root/'server.py'
    launcher.write_text('''
import json
from pathlib import Path
import sys
import time
from wsgidav.fs_dav_provider import FileResource
from wsgidav.server.server_cli import run

root = Path(sys.argv[1])
original = FileResource.begin_write
class FaultStream:
    def __init__(self, stream, mode):
        self.stream, self.mode = stream, mode
    def writelines(self, chunks):
        for chunk in chunks:
            split = len(chunk)//2
            self.stream.write(chunk[:split])
            self.stream.flush()
            if self.mode in ('expire', 'pause'):
                (root/'fault-started').write_text('ready')
                while not (root/'fault-release').exists():
                    time.sleep(.01)
                self.stream.write(chunk[split:])
                self.stream.writelines(chunks)
                return
            self.stream.close()
            raise ConnectionResetError('injected interrupted upload after truncate')
    def close(self):
        self.stream.close()
def begin_write(self, **kwargs):
    stream = original(self, **kwargs)
    control = root/'fault.json'
    if control.exists():
        fault = json.loads(control.read_text())
        if fault['path'] == self.path if fault.get('exact') else fault['path'] in self.path:
            control.unlink()
            (root/'fault-path').write_text(self.path)
            if fault['mode'] == 'expire':
                self.provider.lock_manager.remove_all_locks_from_url(self.path.rsplit('/', 1)[0], recursive=True)
            return FaultStream(stream, fault['mode'])
    return stream
FileResource.begin_write = begin_write
sys.argv = ['wsgidav', '--config', str(root/'config.json')]
run()
''')
    with (root/'server.log').open('w+') as log:
        server = subprocess.Popen([str(python), str(launcher), str(root)], stdout=log, stderr=log)
        try:
            for _ in range(100):
                if server.poll() is not None:
                    log.seek(0)
                    raise RuntimeError(log.read())
                try:
                    with socket.create_connection(('127.0.0.1', port), timeout=.1):
                        break
                except OSError:
                    time.sleep(.05)
            env = os.environ.copy()
            env.update(SALP_WEBDAV_FIXTURE=temporary, SALP_WEBDAV_PORT=str(port))
            result = subprocess.run(['python3', str(app/'tool/run.py'), 'flutter', 'test', '--no-pub', 'test/webdav_integration_test.dart', *sys.argv[1:]], env=env)
        finally:
            server.terminate()
            try:
                server.wait(timeout=5)
            except subprocess.TimeoutExpired:
                server.kill()
                server.wait()
            log.flush()
            log.seek(0)
            log_path = Path(os.environ.get('SALP_WEBDAV_SERVER_LOG', str(app.parents[1]/'docs/verification/flutter-spike/webdav-server.log')))
            log_path.write_text(log.read())
    sys.exit(result.returncode)
