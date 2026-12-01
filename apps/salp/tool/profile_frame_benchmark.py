#!/usr/bin/env python3
"""Prepare isolated app snapshots and run profile frame benchmarks offscreen.

No command here touches DISPLAY=:0 or a real Wayland session. Each run gets a
fresh HOME, XDG tree, SALP_DATA_DIR and an Xvfb display chosen by xvfb-run.
Builds happen only inside the snapshot passed on the command line.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import signal
import subprocess
import sys
import tempfile
import time

APP = Path(__file__).resolve().parents[1]
REPO = APP.parents[1]
DEFAULT_TOOLCHAIN = Path.home() / ".local/share/salp-flutter-spike"
BACKGROUND_FILES = [
    "lib/core/background_service.dart",
    "lib/ui/background_settings.dart",
    "lib/ui/background_surface.dart",
]
HASH_FILES = BACKGROUND_FILES + [
    "integration_test/profile_ui_frame_benchmark_test.dart",
    "integration_test/profile_frame_support.dart",
    "integration_test/profile_frame_probe_test.dart",
    "test_driver/profile_benchmark_driver.dart",
    "pubspec.lock",
]
COPY_IGNORE = shutil.ignore_patterns(
    "build",
    ".dart_tool",
    ".git",
    ".artideck",
    "experiments",
    "ephemeral",
    "*.log",
)


def digest(path):
    h = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def hashes(root):
    result = {}
    for relative in HASH_FILES:
        path = root / relative
        result[relative] = digest(path) if path.is_file() else None
    return result


def copy_package_metadata(source, destination):
    tool_dir = source / ".dart_tool"
    target_dir = destination / ".dart_tool"
    target_dir.mkdir(parents=True, exist_ok=True)
    for name in ("package_config.json", "package_graph.json", "version"):
        source_file = tool_dir / name
        if source_file.is_file():
            shutil.copy2(source_file, target_dir / name)
    plugins = source / ".flutter-plugins-dependencies"
    if plugins.is_file():
        shutil.copy2(plugins, destination / plugins.name)


def prepare(kind, destination):
    destination = destination.resolve()
    if destination.exists() and any(destination.iterdir()):
        raise SystemExit(f"refusing to overwrite non-empty snapshot: {destination}")
    destination.mkdir(parents=True, exist_ok=True)
    shutil.copytree(APP, destination, dirs_exist_ok=True, ignore=COPY_IGNORE)
    # Platform ephemeral files embed the original absolute project path.
    for relative in ("linux/flutter/ephemeral", "windows/flutter/ephemeral"):
        shutil.rmtree(destination / relative, ignore_errors=True)
    copy_package_metadata(APP, destination)
    replaced = []
    if kind == "previous":
        for relative in BACKGROUND_FILES:
            value = subprocess.run(
                ["git", "show", f"HEAD:apps/salp/{relative}"],
                cwd=REPO,
                check=True,
                capture_output=True,
            ).stdout
            (destination / relative).write_bytes(value)
            replaced.append(relative)
    manifest = {
        "kind": kind,
        "destination": str(destination),
        "source_app": str(APP),
        "head": subprocess.run(
            ["git", "rev-parse", "HEAD"],
            cwd=REPO,
            check=True,
            capture_output=True,
            text=True,
        ).stdout.strip(),
        "replaced_with_head": replaced,
        "hashes": hashes(destination),
        "preparedAt": time.strftime("%Y-%m-%dT%H:%M:%S%z"),
    }
    (destination / "profile_snapshot_manifest.json").write_text(
        json.dumps(manifest, indent=2), encoding="utf-8"
    )
    print(json.dumps(manifest, indent=2))
    return 0


def isolated_environment(evidence):
    root = Path(tempfile.mkdtemp(prefix="salp-profile-env-", dir="/tmp/opencode"))
    env = os.environ.copy()
    for name in ("DISPLAY", "WAYLAND_DISPLAY", "WAYLAND_SOCKET"):
        env.pop(name, None)
    home = root / "home"
    home.mkdir()
    shell = root / "shell"
    shell.write_text(
        "#!/bin/sh\n"
        "export HISTFILE=/dev/null\n"
        "export PS1='salp-bench> '\n"
        "exec /bin/bash --noprofile --norc\n",
        encoding="utf-8",
    )
    shell.chmod(0o700)
    env.update(
        HOME=str(home),
        XDG_DATA_HOME=str(root / "xdg/data"),
        XDG_CONFIG_HOME=str(root / "xdg/config"),
        XDG_CACHE_HOME=str(root / "xdg/cache"),
        XDG_RUNTIME_DIR=str(root / "xdg/runtime"),
        SALP_DATA_DIR=str(root / "salp-data"),
        TMPDIR=str(root / "tmp"),
        SALP_UI_EVIDENCE=str(evidence),
        SALP_TOOLCHAIN=os.environ.get("SALP_TOOLCHAIN", str(DEFAULT_TOOLCHAIN)),
        SHELL=str(shell),
        GDK_BACKEND="x11",
        LIBGL_ALWAYS_SOFTWARE="1",
        GALLIUM_DRIVER="llvmpipe",
        MESA_LOADER_DRIVER_OVERRIDE="llvmpipe",
        CI="true",
        FLUTTER_SUPPRESS_ANALYTICS="true",
    )
    for name in (
        "SALP_DATA_DIR",
        "TMPDIR",
        "XDG_RUNTIME_DIR",
    ):
        Path(env[name]).mkdir(parents=True, exist_ok=True)
    return root, env


def flutter_metadata(toolchain):
    version_file = toolchain / "flutter/bin/cache/flutter.version.json"
    if version_file.is_file():
        return json.loads(version_file.read_text(encoding="utf-8"))
    return {"path": str(toolchain)}


def run(args):
    app = Path(args.app_dir).resolve()
    if not (app / "pubspec.yaml").is_file():
        raise SystemExit(f"not a Flutter app snapshot: {app}")
    evidence = Path(args.evidence).resolve()
    evidence.mkdir(parents=True, exist_ok=True)
    env_root, env = isolated_environment(evidence)
    env["SALP_BENCH_LABEL"] = args.label
    toolchain = Path(env["SALP_TOOLCHAIN"])
    before = hashes(app)
    metadata = {
        "label": args.label,
        "target": args.target,
        "appDir": str(app),
        "evidence": str(evidence),
        "startedAt": time.strftime("%Y-%m-%dT%H:%M:%S%z"),
        "environmentRoot": str(env_root),
        "isolatedEnv": {
            key: env.get(key)
            for key in (
                "HOME",
                "XDG_DATA_HOME",
                "XDG_CONFIG_HOME",
                "XDG_CACHE_HOME",
                "XDG_RUNTIME_DIR",
                "SALP_DATA_DIR",
                "SALP_UI_EVIDENCE",
                "SALP_TOOLCHAIN",
                "SHELL",
                "GDK_BACKEND",
                "LIBGL_ALWAYS_SOFTWARE",
                "GALLIUM_DRIVER",
                "MESA_LOADER_DRIVER_OVERRIDE",
                "DISPLAY",
                "WAYLAND_DISPLAY",
            )
        },
        "flutter": flutter_metadata(toolchain),
        "sourceHashesBefore": before,
    }
    command = [
        "dbus-run-session",
        "--",
        "xvfb-run",
        "-a",
        "-s",
        "-screen 0 1280x900x24 -nolisten tcp",
        sys.executable,
        str(app / "tool/run.py"),
        "flutter",
        "drive",
        "--profile",
        "--no-pub",
        "-d",
        "linux",
        "--driver=test_driver/profile_benchmark_driver.dart",
        f"--target={args.target}",
    ]
    metadata["command"] = command
    log_path = evidence / "run.log"
    with log_path.open("w", encoding="utf-8") as log:
        log.write(json.dumps(metadata, indent=2) + "\n")
        log.flush()
        process = subprocess.Popen(
            command,
            cwd=app,
            env=env,
            stdout=log,
            stderr=subprocess.STDOUT,
            start_new_session=True,
            text=True,
        )
        exit_code = None
        try:
            exit_code = process.wait(timeout=args.timeout)
        except subprocess.TimeoutExpired:
            os.killpg(process.pid, signal.SIGTERM)
            try:
                process.wait(timeout=20)
            except subprocess.TimeoutExpired:
                os.killpg(process.pid, signal.SIGKILL)
                process.wait(timeout=20)
            exit_code = 124
            log.write("\nPROFILE_BENCH_TIMEOUT\n")
    metadata["exitCode"] = exit_code
    metadata["finishedAt"] = time.strftime("%Y-%m-%dT%H:%M:%S%z")
    metadata["sourceHashesAfter"] = hashes(app)
    (evidence / "metadata.json").write_text(
        json.dumps(metadata, indent=2), encoding="utf-8"
    )
    print(f"exitCode={exit_code}")
    print(f"log={log_path}")
    print(f"metadata={evidence / 'metadata.json'}")
    tail = log_path.read_text(encoding="utf-8", errors="replace").splitlines()[-40:]
    print("\n".join(tail))
    return exit_code


def main():
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest="mode", required=True)
    prep = sub.add_parser("prepare")
    prep.add_argument("kind", choices=["current", "previous"])
    prep.add_argument("destination", type=Path)
    run_parser = sub.add_parser("run")
    run_parser.add_argument("--app-dir", required=True, type=Path)
    run_parser.add_argument("--evidence", required=True, type=Path)
    run_parser.add_argument("--label", required=True)
    run_parser.add_argument("--target", required=True)
    run_parser.add_argument("--timeout", type=int, default=1800)
    args = parser.parse_args()
    if args.mode == "prepare":
        return prepare(args.kind, args.destination)
    return run(args)


if __name__ == "__main__":
    raise SystemExit(main())
