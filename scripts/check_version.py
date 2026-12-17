# SPDX-License-Identifier: MPL-2.0
"""Check the app, embedded extensions and optional release tag before signing."""
from pathlib import Path
import plistlib
import sys

ROOT = Path(__file__).resolve().parents[1]


def check(root, ref):
    host = plistlib.loads((root / "Info.plist").read_bytes())
    version = host["CFBundleShortVersionString"]
    for extension in ("Share", "Widgets"):
        info = plistlib.loads((root / "Extensions" / (extension + ".plist")).read_bytes())
        for key in ("CFBundleShortVersionString", "CFBundleVersion"):
            if info[key] != host[key]:
                raise ValueError(f"{extension} {key} {info[key]} differs from app {host[key]}")
    if ref.startswith("refs/tags/") and ref != f"refs/tags/v{version}":
        raise ValueError(f"{ref} does not match v{version}")


if __name__ == "__main__":
    check(ROOT, sys.argv[1] if len(sys.argv) > 1 else "")
