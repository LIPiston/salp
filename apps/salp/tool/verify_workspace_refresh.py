#!/usr/bin/env python3
"""Exercise the workspace on isolated X11 with real loopback SSH and HTTP."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile

app = Path(__file__).resolve().parents[1]
repo = app.parents[1]
evidence = Path(
    os.environ.get(
        "SALP_UI_EVIDENCE", repo / "docs/verification/workspace-refresh"
    )
).resolve()
evidence.mkdir(parents=True, exist_ok=True)

with tempfile.TemporaryDirectory(prefix="salp-workspace-shell-") as temporary:
    shell = Path(temporary) / "shell"
    shell.write_text(
        "#!/bin/sh\n"
        "export HISTFILE=/dev/null\n"
        "export PS1='salp-test> '\n"
        "exec /bin/bash --noprofile --norc\n"
    )
    shell.chmod(0o700)
    env = os.environ.copy()
    env.update(
        SHELL=str(shell), GDK_BACKEND="x11", SALP_UI_EVIDENCE=str(evidence)
    )
    result = subprocess.run(
        [
            "xvfb-run", "-a", "-s", "-screen 0 1920x1080x24",
            sys.executable, str(app / "tool/verify_ssh.py"), "-d", "linux",
            "integration_test/workspace_refresh_visual_test.dart",
        ],
        env=env,
    )
    raise SystemExit(result.returncode)
