#!/usr/bin/env python3
"""Verify native Wayland in an isolated niri compositor hosted by Xvfb.

The app connects to niri's Wayland socket, never to Xvfb/XWayland. The X11
server only hosts the compositor. Requires niri, Xvfb, wtype, wayland-scanner,
a C compiler, Wayland development headers, and Python Pillow.
"""
import argparse
from contextlib import ExitStack
import hashlib
import json
import os
from pathlib import Path
import re
import selectors
import shlex
import subprocess
import tempfile
import time

from PIL import Image

APP = Path(__file__).resolve().parents[1]
REPO = APP.parents[1]


def wait_for(check, description, timeout=15):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        result = check()
        if result:
            return result
        time.sleep(0.1)
    raise AssertionError(f"Timed out: {description}")


def stop(process):
    if process.poll() is None:
        process.terminate()
        try:
            process.wait(timeout=10)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait(timeout=5)


def read_line(process, timeout=15):
    with selectors.DefaultSelector() as selector:
        selector.register(process.stdout, selectors.EVENT_READ)
        if not selector.select(timeout):
            raise AssertionError("Child process did not become ready")
    return process.stdout.readline().strip()


def build_client(directory):
    source = APP / "tool/wayland"
    for protocol in ("ext-session-lock-v1", "wlr-virtual-pointer-unstable-v1"):
        for kind, suffix in (
            ("client-header", "-client-protocol.h"),
            ("private-code", "-protocol.c"),
        ):
            subprocess.run(
                ["wayland-scanner", kind, str(source / f"{protocol}.xml"),
                 str(directory / (protocol + suffix))],
                check=True,
            )
    flags = shlex.split(subprocess.check_output(
        ["pkg-config", "--cflags", "--libs", "wayland-client"], text=True))
    executable = directory / "wayland-test-client"
    subprocess.run(
        ["cc", "-Wall", "-Wextra", "-Werror", "-I", str(directory),
         str(source / "client.c"),
         *map(str, directory.glob("*-protocol.c")), *flags,
         "-o", str(executable)],
        check=True,
    )
    return executable


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--binary", type=Path,
                        default=APP / "build/linux/x64/release/bundle/salp")
    parser.add_argument("--evidence", type=Path,
                        default=REPO / "docs/verification/wayland-scaling/after")
    parser.add_argument("--skip-probe", action="store_true")
    args = parser.parse_args()
    evidence = args.evidence.resolve()
    evidence.mkdir(parents=True, exist_ok=True)
    report = {
        "environment": "niri nested on isolated Xvfb; app uses native Wayland",
        "binary_sha256": hashlib.sha256(args.binary.read_bytes()).hexdigest(),
        "checks": [],
    }
    try:
        with tempfile.TemporaryDirectory(prefix="salp-wayland-") as temp, \
                ExitStack() as stack:
            directory = Path(temp)
            client = build_client(directory)
            env = os.environ.copy()
            for key in ("WAYLAND_DISPLAY", "NIRI_SOCKET", "GDK_SCALE",
                        "GDK_DPI_SCALE", "GDK_BACKEND", "WAYLAND_DEBUG"):
                env.pop(key, None)
            for key, suffix in (
                ("SALP_DATA_DIR", "vault"), ("XDG_CONFIG_HOME", "config"),
                ("XDG_DATA_HOME", "data"), ("XDG_CACHE_HOME", "cache"),
            ):
                env[key] = str(directory / suffix)
            # Keep processes in this invocation; every created process is
            # stopped before removing its private data.
            def launch(command, name, **kwargs):
                log = stack.enter_context((evidence / f"{name}.log").open("w"))
                process = subprocess.Popen(
                    command, env=env, stdout=kwargs.pop("stdout", log),
                    stderr=log, **kwargs)
                stack.callback(stop, process)
                return process

            xvfb = launch(
                ["Xvfb", "-displayfd", "1", "-screen", "0", "2560x1600x24",
                 "-nolisten", "tcp"], "xvfb", stdout=subprocess.PIPE, text=True)
            env.update(DISPLAY=":" + read_line(xvfb), WINIT_UNIX_BACKEND="x11")
            config = directory / "niri.kdl"
            config.write_text(
                'output "winit" {\n scale 1.5\n}\n'
                'prefer-no-csd\nanimations { off; }\n')
            niri = launch(["niri", "-c", str(config)], "niri")
            runtime = Path(env.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}"))
            socket = wait_for(
                lambda: next(runtime.glob(f"niri.*.{niri.pid}.sock"), None),
                "isolated niri socket")
            env.update(NIRI_SOCKET=str(socket),
                       WAYLAND_DISPLAY=socket.name.split(".")[1],
                       GDK_BACKEND="wayland")
            env.pop("DISPLAY", None)  # No accidental X11 fallback for the app.
            report["wayland_display"] = env["WAYLAND_DISPLAY"]

            def msg(*arguments):
                return subprocess.check_output(
                    ["niri", "msg", *arguments], env=env, text=True, timeout=10)

            def windows(pid):
                return [window for window in json.loads(msg("-j", "windows"))
                        if window["pid"] == pid]

            def window(pid):
                return wait_for(lambda: next(iter(windows(pid)), None),
                                f"mapped window for PID {pid}")

            def screenshot(pid, name):
                path = evidence / f"{name}.png"
                path.unlink(missing_ok=True)
                msg("action", "screenshot-window", "--id", str(window(pid)["id"]),
                    "--path", str(path))
                wait_for(lambda: path.exists(), name)
                with Image.open(path) as image:
                    image.load()
                    return image.convert("RGB")

            report["outputs"] = json.loads(msg("-j", "outputs"))
            locker = launch(
                [str(client), "lock"], "lock", stdin=subprocess.PIPE,
                stdout=subprocess.PIPE, text=True)
            assert read_line(locker) == "locked"
            env["WAYLAND_DEBUG"] = "1"
            release = launch([str(args.binary.resolve())], "release")
            env.pop("WAYLAND_DEBUG")
            # Compositors may continue sending frame callbacks while locked.
            # Check the actual parent/child buffer submission order below.
            time.sleep(1)
            report["mapped_while_locked"] = bool(windows(release.pid))
            locked_log = (evidence / "release.log").read_text()
            report["renderer_started_while_locked"] = (
                "Using the Impeller rendering backend" in locked_log)
            locker.stdin.write("\n")
            locker.stdin.flush()
            assert locker.wait(timeout=10) == 0
            window(release.pid)
            wait_for(
                lambda: "Using the Impeller rendering backend" in
                (evidence / "release.log").read_text(),
                "Flutter rendering after unlocking the isolated compositor")
            time.sleep(1)
            image = screenshot(release.pid, "release-unlocked")
            assert len(image.getcolors(image.width * image.height)) > 32, \
                "Mapped window has no application content"
            assert report["mapped_while_locked"], "GTK parent did not map"
            trace = (evidence / "release.log").read_text()
            surfaces = re.search(
                r"get_subsurface\(new id wl_subsurface#\d+, "
                r"wl_surface#(\d+), wl_surface#(\d+)\)", trace)
            assert surfaces, "No native Flutter Wayland subsurface"
            child, parent = surfaces.groups()
            parent_attach = trace.find(f"wl_surface#{parent}.attach(")
            child_attach = trace.find(f"wl_surface#{child}.attach(")
            assert 0 <= parent_attach < child_attach, \
                "Flutter presented before the GTK parent had a buffer"
            report["parent_buffer_precedes_flutter"] = True
            report["checks"].append("launch while locked, render after unlock")
            for width in (600, 1000, 800):
                msg("action", "set-window-width", "--id",
                    str(window(release.pid)["id"]), str(width))
                wait_for(lambda: window(release.pid)["layout"]["window_size"][0]
                         == width, f"resize to {width}")
            screenshot(release.pid, "release-resized")
            report["checks"].append("release resize 600, 1000, 800 logical px")
            msg("action", "close-window", "--id", str(window(release.pid)["id"]))
            assert release.wait(timeout=15) == 0
            report["checks"].append("release closes normally")

            if not args.skip_probe:
                env["SALP_DISPLAY_TEST"] = str(directory)
                # These logs also prove that the probe uses wl_surfaces.
                env["WAYLAND_DEBUG"] = "1"
                probe = launch(
                    ["python3", str(APP / "tool/run.py"), "flutter", "test",
                     "-d", "linux", "--no-pub", "--reporter", "expanded",
                     "integration_test/linux_display_test.dart"], "probe")
                status_path = directory / "status.json"

                def status():
                    if not status_path.exists():
                        return None
                    return json.loads(status_path.read_text())

                first = wait_for(status, "native Flutter probe", timeout=120)
                probe_pid = first["pid"]
                scales = []
                taps = first["taps"]
                keys = first["keys"]
                for scale in (1.5, 1, 1.25, 2, 1.5):
                    msg("output", "winit", "scale", str(scale))
                    time.sleep(0.5)
                    output = json.loads(msg("-j", "outputs"))["winit"]["logical"]
                    current = window(probe_pid)
                    expected = [output["width"], output["height"]]
                    if current["layout"]["window_size"] != expected:
                        msg("action", "fullscreen-window", "--id",
                            str(current["id"]))
                    wait_for(lambda: window(probe_pid)["layout"]["window_size"]
                             == expected, f"fullscreen at {scale}")
                    wait_for(lambda: status()["logical"] == expected,
                             f"Flutter metrics at {scale}")
                    time.sleep(0.3)
                    shot = screenshot(probe_pid, f"probe-scale-{scale}")
                    for label, x, y, color in (
                        ("nw", 2500, 2500, (204, 34, 34)),
                        ("ne", 7500, 2500, (34, 204, 34)),
                        ("sw", 2500, 7500, (34, 34, 204)),
                        ("se", 7500, 7500, (204, 204, 34)),
                    ):
                        pixel = shot.getpixel(
                            (shot.width * x // 10000, shot.height * y // 10000))
                        assert max(abs(a - b) for a, b in zip(pixel, color)) <= 2, \
                            f"{scale} {label}: wrong pixels {pixel}, want {color}"
                        subprocess.run([str(client), "click", str(x), str(y)],
                                       env=env, check=True, timeout=10)
                        taps += 1
                        value = wait_for(
                            lambda: status() if status()["taps"] == taps else None,
                            f"native click {label} at {scale}")
                        assert value["target"] == label, value
                        for actual, extent, coordinate in zip(
                                value["pointer"], expected, (x, y)):
                            assert abs(actual - extent * coordinate / 10000) < 1.5, \
                                value
                    subprocess.run(["wtype", "a"], env=env, check=True, timeout=10)
                    keys += 1
                    wait_for(lambda: status()["keys"] == keys,
                             f"native keyboard at {scale}")
                    value = status()
                    value["output_scale"] = scale
                    value["screenshot_pixels"] = [shot.width, shot.height]
                    value["window_id"] = window(probe_pid)["id"]
                    scales.append(value)
                report["scales"] = scales
                (directory / "finish").touch()
                assert probe.wait(timeout=30) == 0, "Flutter probe failed"
                report["checks"].append(
                    "1.5→1→1.25→2→1.5: full surface, metrics, 20 native clicks, "
                    "5 native keys; Dart state survives remaps")
            report["passed"] = True
    except Exception as error:
        report["passed"] = False
        report["error"] = str(error)
        raise
    finally:
        (evidence / "result.json").write_text(
            json.dumps(report, ensure_ascii=False, indent=2) + "\n")
        print(json.dumps(report, ensure_ascii=False, indent=2), flush=True)


if __name__ == "__main__":
    main()
