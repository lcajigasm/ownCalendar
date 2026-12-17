# SPDX-License-Identifier: MPL-2.0
"""Reject common credential formats in tracked text without logging their values."""
from pathlib import Path
import re
import subprocess
import sys

patterns = [
    rb"-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----",
    rb"(?:gh[pousr]_|github_pat_)[a-zA-Z0-9_]{30,}",
    rb"AKIA[A-Z0-9]{16}",
    rb"AIza[0-9A-Za-z_-]{35}",
    rb"""(?i)(?:api_key|client_secret|access_token|refresh_token|password)\s*[:=]\s*['"][^'"]{12,}['"]""",
]
paths = subprocess.check_output(["git","ls-files","-z","--cached","--others","--exclude-standard"])
failed = False
for raw in paths.split(b"\0"):
    if not raw:
        continue
    path = Path(raw.decode())
    if not path.is_file() or path.is_symlink():
        continue
    data = path.read_bytes()
    if any(re.search(pattern, data) for pattern in patterns):
        print(f"Posible credencial en {path}",file=sys.stderr)
        failed = True
sys.exit(int(failed))
