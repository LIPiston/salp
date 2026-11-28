#!/usr/bin/env python3
"""Verify the real main-entry Android VNC UI against TigerVNC, GTK and OpenSSH.

Uses a pre-existing dedicated AVD, never clears application data, and leaves
clearly named fixture hosts. Only the generated private key in Download is
removed. Build by default; --skip-build reuses the current main-entry arm64 APK.
An emulator started here is stopped here. --stop-emulator also stops one the
caller explicitly started for this run. Evidence describes this APK, not HEAD.
"""
import argparse
import datetime
import getpass
import hashlib
import json
import os
from pathlib import Path
import re
import secrets
import shutil
import socket
import subprocess
import sys
import tempfile
import time
import xml.etree.ElementTree as ET

APP = Path(__file__).resolve().parents[1]
EVIDENCE = APP.parents[1] / 'docs/verification/flutter-spike'
BASE = Path(os.environ.get('SALP_TOOLCHAIN', str(Path.home() / '.local/share/salp-flutter-spike')))
SDK = Path(os.environ.get('ANDROID_HOME', str(Path.home() / 'Android/Sdk')))
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--serial', default='emulator-5580')
parser.add_argument('--skip-build', action='store_true')
parser.add_argument('--stop-emulator', action='store_true')
args = parser.parse_args()


def adb(*values, binary=False):
    return subprocess.check_output([str(SDK/'platform-tools/adb'), '-s', args.serial, *values], text=not binary, timeout=40)


def tree():
    path = '/data/local/tmp/salp-vnc-window.xml'
    for _ in range(5):
        output = adb('shell', 'uiautomator', 'dump', path)
        if 'dumped to' in output:
            return ET.fromstring(adb('shell', 'cat', path))
        time.sleep(.3)
    raise AssertionError('uiautomator could not capture a fresh window tree')


def label(node):
    return node.get('content-desc') or node.get('text') or ''


def wait_node(predicate, timeout=25):
    deadline = time.monotonic() + timeout
    current = None
    while time.monotonic() < deadline:
        current = tree()
        node = next((n for n in current.iter('node') if predicate(n)), None)
        if node is not None:
            return node
    raise AssertionError('Android UI state missing: '+ET.tostring(current, encoding='unicode')[:9000])


def tap_node(node):
    x0, y0, x1, y1 = map(int, re.findall(r'\d+', node.get('bounds')))
    adb('shell', 'input', 'tap', str((x0+x1)//2), str((y0+y1)//2))


def tap(text):
    tap_node(wait_node(lambda n: label(n) == text))


def hide_keyboard():
    state = adb('shell', 'dumpsys', 'input_method')
    if 'mInputShown=true' in state or 'isInputViewShown=true' in state:
        adb('shell', 'input', 'keyevent', '4')


def fill(hint, value):
    node = wait_node(lambda n: n.get('class') == 'android.widget.EditText' and n.get('hint') == hint)
    tap_node(node)
    adb('shell', 'input', 'keyevent', '123', *(['67']*(len(node.get('text', ''))+2)))
    if value:
        adb('shell', 'input', 'text', value)
    hide_keyboard()


def close_drawer():
    width, height = map(int, re.findall(r'\d+', adb('shell', 'wm', 'size'))[-2:])
    adb('shell', 'input', 'tap', str(width-10), str(height//2))


def open_editor(name):
    tap('主机列表')
    fill('搜索主机、地址或分组', name)
    host = next((n for n in tree().iter('node') if label(n).startswith(name+'\n')), None)
    if host is None:
        tap('新建主机')
    else:
        tap_node(next(n for n in host.iter('node') if label(n) == '主机操作'))
        tap('编辑')
    wait_node(lambda n: n.get('hint') == '名称')


def save():
    tap('保存主机')
    wait_node(lambda n: label(n).startswith('主机  '))
    close_drawer()


def configure(name, protocol, address, port, password='', username='fixture'):
    open_editor(name)
    fill('名称', name)
    selector = wait_node(lambda n: n.get('class') == 'android.widget.Button' and label(n).startswith('协议\n'))
    if label(selector) != '协议\n'+protocol:
        tap_node(selector)
        tap(protocol)
    fill('地址', address)
    fill('端口', str(port))
    fill('用户名', username)
    fill('密码', password)


def connect(name, direct=False):
    tap('主机列表')
    fill('搜索主机、地址或分组', name)
    tap_node(wait_node(lambda n: label(n).startswith(name+'\n')))
    if direct:
        wait_node(lambda n: label(n) == '连接未加密的 VNC？')
        tap('确认')
    close_drawer()


def screenshot(name):
    path = EVIDENCE/('android-vnc-'+name+'.png')
    path.write_bytes(adb('exec-out', 'screencap', '-p', binary=True))
    return path


def framebuffer_pixels(path):
    # Existing netpbm utility; no Python packages or image downloads required.
    ppm = subprocess.check_output(['pngtopnm', str(path)])
    header = re.match(rb'P6\s+(\d+)\s+(\d+)\s+255\s', ppm)
    assert header, 'Expected P6 screenshot conversion'
    width, height = map(int, header.groups())
    pixels = ppm[header.end():]
    boxes = {}
    for color, rgb in [('red', b'\xff\x00\x00'), ('blue', b'\x00\x00\xff')]:
        positions = [i//3 for i in range(0, len(pixels), 3) if pixels[i:i+3] == rgb]
        assert len(positions) > 10000, f'{color} remote framebuffer missing from screenshot'
        xs, ys = [p % width for p in positions], [p//width for p in positions]
        boxes[color] = [min(xs), min(ys), max(xs), max(ys), len(positions)]
    assert boxes['red'][2] < boxes['blue'][0], boxes
    return boxes


def events(folder):
    path = folder/'events.jsonl'
    return [json.loads(line) for line in path.read_text().splitlines()] if path.exists() else []


def input_flow(folder, name, text):
    wait_node(lambda n: 'VNC · ' in label(n))
    wait_node(lambda n: '640×480' in label(n))
    boxes = framebuffer_pixels(screenshot(name))
    before = len(events(folder))
    box = boxes['blue']
    adb('shell', 'input', 'tap', str((box[0]+box[2])//2), str((box[1]+box[3])//2))
    tap('显示键盘')
    wait_node(lambda n: label(n) == '隐藏键盘')
    adb('shell', 'input', 'text', text)
    tap('Ctrl-C')
    deadline = time.monotonic()+5
    while time.monotonic() < deadline:
        delivered = events(folder)[before:]
        keys = [e['key'] for e in delivered if 'key' in e]
        if all(ord(c) in keys for c in text) and 65507 in keys and ord('c') in keys and any(e.get('button') == 1 for e in delivered):
            break
        time.sleep(.1)
    assert all(ord(c) in keys for c in text), delivered
    assert 65507 in keys and ord('c') in keys, 'Ctrl-C missing from GTK events'
    pointer = next(e for e in delivered if e.get('button') == 1)
    assert 320 <= pointer['x'] <= 639 and 0 <= pointer['y'] <= 479, pointer
    screenshot(name+'-keyboard')
    tap('隐藏键盘')
    wait_node(lambda n: label(n) == '显示键盘')
    return {'framebuffer': [640, 480], 'screenshot_color_boxes': boxes, 'gtk_events': delivered, 'keyboard_text': text, 'ctrl_c': True, 'touch_in_blue_panel': True}


def screen_lock_flow(folder):
    before = len(events(folder))
    adb('shell', 'input', 'keyevent', '223')
    wait_node(lambda n: '等待系统解锁' in label(n))
    screenshot('screen-locked')
    adb('shell', 'input', 'text', 'blocked')
    adb('shell', 'input', 'tap', '810', '1300')
    time.sleep(.5)
    assert len(events(folder)) == before, 'Input leaked to GTK while Android screen locked'
    adb('shell', 'input', 'keyevent', '224')
    adb('shell', 'wm', 'dismiss-keyguard')
    wait_node(lambda n: 'VNC · SSH 隧道' in label(n))
    screenshot('screen-unlocked')
    return {'system_locked_ui': True, 'suppressed_gtk_events': True, 'session_restored': True}


def free_port():
    with socket.socket() as sock:
        sock.bind(('127.0.0.1', 0))
        return sock.getsockname()[1]


def wait_file(path, process):
    deadline = time.monotonic()+15
    while not path.exists():
        assert process.poll() is None and time.monotonic() < deadline, 'Fixture failed to start: '+str(path)
        time.sleep(.05)


def main():
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    processes, logs, reverses = [], [], []
    emulator = None
    report = {'captured_at': datetime.datetime.now(datetime.timezone.utc).isoformat(), 'serial': args.serial,
              'scope': 'Real main-entry Flutter Android release UI, TigerVNC 1.16.2, GTK3 and OpenSSH; x86_64 emulator arm64 translation, not physical device evidence',
              'not_verified': ['Physical Android arm64 device', 'Application lock with existing unknown master password']}
    device_key = '/sdcard/Download/SalpAndroidVncFixtureKey'
    with tempfile.TemporaryDirectory(prefix='salp-android-vnc-') as temporary:
        folder = Path(temporary)
        apk = folder/'main-arm64.apk'
        try:
            if not args.skip_build:
                subprocess.run([sys.executable, str(APP/'tool/run.py'), 'flutter', 'build', 'apk', '--release', '--target-platform', 'android-arm64', '-t', 'lib/main.dart'], check=True)
            shutil.copy2(APP/'build/app/outputs/flutter-apk/app-release.apk', apk)
            report['apk_sha256'] = hashlib.sha256(apk.read_bytes()).hexdigest()
            report['apk_built_at'] = datetime.datetime.fromtimestamp(apk.stat().st_mtime, datetime.timezone.utc).isoformat()
            devices = subprocess.check_output([str(SDK/'platform-tools/adb'), 'devices'], text=True)
            if args.serial+'\tdevice' not in devices:
                env = os.environ.copy()
                env['ANDROID_AVD_HOME'] = str(BASE/'android-avd')
                emulator_log = (EVIDENCE/'android-vnc-emulator.log').open('w')
                logs.append(emulator_log)
                emulator = subprocess.Popen([str(SDK/'emulator/emulator'), '-avd', 'salp_verify', '-port', args.serial.split('-')[1], '-no-window', '-no-audio', '-no-boot-anim', '-no-snapshot-save', '-gpu', 'swiftshader_indirect'], env=env, stdout=emulator_log, stderr=emulator_log)
            deadline = time.monotonic()+120
            while True:
                try:
                    if adb('shell', 'getprop', 'sys.boot_completed').strip() == '1':
                        break
                except subprocess.SubprocessError:
                    pass
                assert time.monotonic() < deadline, 'AVD boot timeout'
                time.sleep(.5)
            assert adb('shell', 'getprop', 'ro.kernel.qemu').strip() == '1', 'Dedicated emulator required'
            report['abis'] = adb('shell', 'getprop', 'ro.product.cpu.abilist').strip()
            adb('shell', 'input', 'keyevent', '224')
            adb('shell', 'wm', 'dismiss-keyguard')
            adb('install', '-r', str(apk))
            adb('shell', 'am', 'force-stop', 'dev.salp.salp')
            adb('shell', 'am', 'start', '-n', 'dev.salp.salp/.MainActivity')
            wait_node(lambda n: '连接到你的工作现场' in label(n))
            screenshot('before')
            display = next(f':{n}' for n in range(180, 280) if not Path(f'/tmp/.X11-unix/X{n}').exists() and not Path(f'/tmp/.X{n}-lock').exists())
            auth = folder/'xauthority'
            auth.touch(mode=0o600)
            subprocess.run(['xauth', '-f', str(auth), 'add', display, 'MIT-MAGIC-COOKIE-1', secrets.token_hex(16)], check=True)
            binaries = BASE/'vnc-verify/usr/bin'
            password = folder/'password'
            password.write_bytes(subprocess.check_output([str(binaries/'vncpasswd'), '-f'], input=b'fixture8\n'))
            password.chmod(0o600)
            vnc_port, ssh_port = free_port(), free_port()
            env = os.environ.copy()
            env.update(DISPLAY=display, XAUTHORITY=str(auth), GDK_BACKEND='x11')
            def start(command, logname):
                log = (EVIDENCE/('android-vnc-'+logname+'.log')).open('w')
                logs.append(log)
                process = subprocess.Popen(command, env=env, stdout=log, stderr=log)
                processes.append(process)
                return process
            server = start([str(binaries/'Xvnc'), display, '-geometry', '640x480', '-depth', '24', '-auth', str(auth), '-nolisten', 'tcp', '-interface', '127.0.0.1', '-rfbport', str(vnc_port), '-SecurityTypes', 'VncAuth', '-PasswordFile', str(password), '-AlwaysShared'], 'server')
            wait_file(Path(f'/tmp/.X11-unix/X{display[1:]}'), server)
            desktop = start([sys.executable, str(APP/'tool/fixtures/vnc_desktop.py'), temporary], 'gtk')
            wait_file(folder/'ready', desktop)
            subprocess.run(['xdotool', 'search', '--name', 'salp-vnc-fixture', 'windowfocus', '--sync'], env=env, check=True)
            for key in ('host_key', 'client_key'):
                subprocess.run(['ssh-keygen', '-q', '-t', 'ed25519', '-N', '', '-f', str(folder/key)], check=True)
            (folder/'authorized_keys').write_bytes((folder/'client_key.pub').read_bytes())
            fingerprint = subprocess.check_output(['ssh-keygen', '-lf', str(folder/'host_key.pub')], text=True).split()[1].removeprefix('SHA256:')
            (folder/'sshd_config').write_text(f'ListenAddress 127.0.0.1\nPort {ssh_port}\nHostKey {folder}/host_key\nPidFile {folder}/sshd.pid\nAuthorizedKeysFile {folder}/authorized_keys\nStrictModes no\nPasswordAuthentication no\nKbdInteractiveAuthentication no\nUsePAM no\nAllowTcpForwarding yes\nPermitRootLogin no\nLogLevel VERBOSE\n')
            start(['/usr/bin/sshd', '-D', '-e', '-f', str(folder/'sshd_config')], 'ssh')
            for port in (vnc_port, ssh_port):
                adb('reverse', f'tcp:{port}', f'tcp:{port}')
                reverses.append(port)
            print('Checking direct VNC Android framebuffer and input', flush=True)
            configure('AndroidVncDirectFixture', 'VNC', '127.0.0.1', vnc_port, 'fixture8')
            save()
            connect('AndroidVncDirectFixture', direct=True)
            report['direct'] = input_flow(folder, 'direct', 'salpvnc')
            tap('关闭会话')
            print('Checking wrong VNC password rejection', flush=True)
            configure('AndroidVncWrongPasswordFixture', 'VNC', '127.0.0.1', vnc_port, 'wrongpass')
            save()
            connect('AndroidVncWrongPasswordFixture', direct=True)
            wait_node(lambda n: 'VNC 密码错误或认证失败' in label(n))
            screenshot('wrong-password')
            report['wrong_password_rejected'] = True
            tap('关闭会话')
            print('Checking SSH private-key picker and VNC tunnel', flush=True)
            adb('push', str(folder/'client_key'), device_key)
            configure('AndroidVncSshFixture', 'SSH', '127.0.0.1', ssh_port, username=getpass.getuser())
            adb('shell', 'am', 'force-stop', 'com.google.android.documentsui')
            tap('选择私钥')
            # DocumentsUI may reopen an earlier directory; its root menu is stable.
            tap_node(wait_node(lambda n: 'Show roots' in label(n) or '显示根目录' in label(n)))
            tap('Downloads')
            tap('SalpAndroidVncFixtureKey')
            wait_node(lambda n: label(n) == '已加载私钥（加密保存）')
            save()
            configure('AndroidVncJumpFixture', 'VNC', '127.0.0.1', vnc_port, 'fixture8')
            # The form scrolls; bring its jump selector into view.
            adb('shell', 'input', 'swipe', '500', '1700', '500', '800', '400')
            if not any(label(n) == '1. AndroidVncSshFixture' for n in tree().iter('node')):
                tap('添加跳板主机')
                tap('AndroidVncSshFixture')
            save()
            connect('AndroidVncJumpFixture')
            wait_node(lambda n: fingerprint in label(n))
            screenshot('ssh-trust')
            tap('信任并保存这把密钥')
            wait_node(lambda n: '主机密钥已保存' in label(n))
            tap('关闭会话')
            connect('AndroidVncJumpFixture')
            wait_node(lambda n: 'VNC · SSH 隧道' in label(n))
            report['ssh_jump'] = input_flow(folder, 'ssh-jump', 'tunnel')
            report['ssh_fingerprint_matches_fixture'] = True
            print('Checking Android screen lock suppresses VNC input', flush=True)
            report['screen_lock'] = screen_lock_flow(folder)
            report['after_screen_unlock'] = input_flow(folder, 'after-screen-unlock', 'resume')
            tap('关闭会话')
            report['gtk_events'] = events(folder)
            report['passed'] = True
        except Exception as error:
            report.update(passed=False, error=str(error))
            try:
                screenshot('failure')
                (EVIDENCE/'android-vnc-failure-ui.log').write_text(ET.tostring(tree(), encoding='unicode'))
            except Exception:
                pass
            raise
        finally:
            report['finished_at'] = datetime.datetime.now(datetime.timezone.utc).isoformat()
            if (folder/'events.jsonl').exists():
                (EVIDENCE/'android-vnc-events.log').write_text((folder/'events.jsonl').read_text())
            for port in reverses:
                try:
                    adb('reverse', '--remove', f'tcp:{port}')
                except subprocess.SubprocessError:
                    pass
            for process in reversed(processes):
                process.terminate()
                try:
                    process.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    process.kill()
                    process.wait()
            if apk.exists():
                try:
                    adb('shell', 'input', 'keyevent', '224')
                    adb('shell', 'wm', 'dismiss-keyguard')
                    adb('shell', 'rm', '-f', device_key)
                    adb('shell', 'am', 'force-stop', 'dev.salp.salp')
                    adb('install', '-r', str(apk))
                    report['main_entry_apk_restored'] = True
                except subprocess.SubprocessError as error:
                    report['restore_error'] = str(error)
            if emulator or args.stop_emulator:
                try:
                    adb('emu', 'kill')
                    report['emulator_stopped'] = True
                except subprocess.SubprocessError:
                    pass
                if emulator:
                    emulator.wait(timeout=20)
            for log in logs:
                log.close()
            (EVIDENCE/'android-vnc-runtime.json').write_text(json.dumps(report, ensure_ascii=False, indent=2)+'\n')
            print(json.dumps(report, ensure_ascii=False, indent=2), flush=True)


if __name__ == '__main__':
    main()
