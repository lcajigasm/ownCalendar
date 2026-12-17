# SPDX-License-Identifier: MPL-2.0
"""Check the app, embedded extensions and optional release tag before signing."""
from pathlib import Path
import plistlib
import re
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
    project = (root / "ownCalendar.xcodeproj/project.pbxproj").read_text()
    configs = re.findall(r"isa\s*=\s*XCBuildConfiguration;\s*name\s*=\s*(\w+);\s*"
                         r"buildSettings\s*=\s*\{([^{}]*)\}", project)
    for target in ("OwnCalendarMobile", "OwnCalendarTV"):
        found = []
        for mode, body in configs:
            settings = dict(re.findall(r"(\w+)\s*=\s*([^;]+);", body))
            if settings.get("PRODUCT_NAME") != target:
                continue
            found.append(mode)
            for name, value in (("MARKETING_VERSION", version),
                                ("CURRENT_PROJECT_VERSION", host["CFBundleVersion"])):
                if settings.get(name) != value:
                    raise ValueError(f"{target} {mode} {name} must match {value}")
        if sorted(found) != ["Debug", "Release"]:
            raise ValueError(f"{target}: missing or duplicate configuration")
    if ref.startswith("refs/tags/") and ref != f"refs/tags/v{version}":
        raise ValueError(f"{ref} does not match v{version}")


if __name__ == "__main__":
    check(ROOT, sys.argv[1] if len(sys.argv) > 1 else "")
