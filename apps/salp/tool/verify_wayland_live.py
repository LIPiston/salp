#!/usr/bin/env python3
"""Check mapping and GTK thread responsiveness on an existing niri session.

Requires explicit WAYLAND_DISPLAY and NIRI_SOCKET. Uses fresh temporary app
data, never unlocks the session or injects input, and closes its own processes.
This is not a visual or physical-device interaction test.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import signal
import subprocess
import tempfile
import time

APP = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--binary", type=Path,
                        default=APP / "build/linux/x64/release/bundle/salp")
    parser.add_argument("--evidence", type=Path,
                        default=APP.parents[1] /
                        "docs/verification/wayland-scaling/live")
    args = parser.parse_args()
    env = os.environ.copy()
    assert env.get("WAYLAND_DISPLAY") and env.get("NIRI_SOCKET"), \
        "Set WAYLAND_DISPLAY and NIRI_SOCKET for the session being checked"
    env["GDK_BACKEND"] = "wayland"
    env.pop("WAYLAND_DEBUG", None)
    evidence = args.evidence.resolve()
    evidence.mkdir(parents=True, exist_ok=True)
    binary = args.binary.resolve()
    report = {
        "binary_sha256": hashlib.sha256(binary.read_bytes()).hexdigest(),
        "wayland_display": env["WAYLAND_DISPLAY"],
        "outputs": json.loads(subprocess.check_output(
            ["niri", "msg", "-j", "outputs"], env=env)),
        "runs": [],
        "limits": "No unlock, screenshot, physical input or cross-monitor test.",
    }
    try:
        for run in range(3):
            with tempfile.TemporaryDirectory(prefix="salp-live-") as temporary, \
                    (evidence / f"startup-{run}.log").open("w") as log:
                env["SALP_DATA_DIR"] = temporary
                process = subprocess.Popen(
                    ["gdb", "-batch", "-ex", "set pagination off",
                     "-ex", "set print thread-events off",
                     "-ex", "set debuginfod enabled off", "-ex", "run",
                     "-ex", "thread 1", "-ex", "bt 20", "-ex", "kill",
                     "--args", str(binary)],
                    env=env, stdout=log, stderr=subprocess.STDOUT,
                    start_new_session=True)
                try:
                    time.sleep(3)
                    children = Path(
                        f"/proc/{process.pid}/task/{process.pid}/children"
                    ).read_text().split()
                    windows = [
                        window for window in json.loads(subprocess.check_output(
                            ["niri", "msg", "-j", "windows"], env=env))
                        if str(window["pid"]) in children
                    ]
                    os.killpg(process.pid, signal.SIGINT)
                    process.wait(timeout=15)
                finally:
                    if process.poll() is None:
                        os.killpg(process.pid, signal.SIGKILL)
                        process.wait(timeout=5)
            trace = (evidence / f"startup-{run}.log").read_text()
            # In the broken build the GTK thread waits on Flutter's frame mutex
            # inside gtk_widget_size_allocate_with_baseline instead of polling.
            responsive = "g_main_context_iteration" in trace and \
                "gtk_widget_size_allocate_with_baseline" not in trace
            report["runs"].append(
                {"mapped": bool(windows), "gtk_main_loop_idle": responsive,
                 "windows": windows})
            assert windows and responsive, \
                f"Startup {run}: missing window or GTK thread blocked; inspect log"
        report["passed"] = True
    except Exception as error:
        report["passed"] = False
        report["error"] = str(error)
        raise
    finally:
        (evidence / "result.json").write_text(
            json.dumps(report, ensure_ascii=False, indent=2) + "\n")
        print(json.dumps(report, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
