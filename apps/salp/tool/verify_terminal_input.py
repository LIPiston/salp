#!/usr/bin/env python3
"""Run native terminal UI tests with an isolated display and a clean Bash PTY."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile

app = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix="salp-terminal-shell-") as temporary:
    shell = Path(temporary) / "shell"
    shell.write_text(
        "#!/bin/sh\n"
        "export HISTFILE=/dev/null\n"
        "export PS1='salp-test> '\n"
        "exec /bin/bash --noprofile --norc\n"
    )
    shell.chmod(0o700)
    env = os.environ.copy()
    env.update(SHELL=str(shell), GDK_BACKEND="x11")
    tests = sys.argv[1:] or ["integration_test/terminal_input_visual_test.dart"]
    result = subprocess.run(
        [
            "xvfb-run", "-a", "-s", "-screen 0 1920x1080x24",
            sys.executable, str(app / "tool/run.py"),
            "flutter", "test", "--no-pub", "-d", "linux", *tests,
        ],
        env=env,
    )
    raise SystemExit(result.returncode)
