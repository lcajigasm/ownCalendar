# SPDX-License-Identifier: MPL-2.0
"""Verify a signed host and the widget provider in separate sandbox containers."""
import argparse
import os
import platform
from pathlib import Path
import plistlib
import re
import subprocess
import tempfile
import uuid

from check_profiles import check_bundle_profile


def run(host, team):
    signed = team is not None
    with tempfile.TemporaryDirectory() as folder:
        app = Path(folder) / "WidgetGroupCheck.app"
        binary = app / "Contents/MacOS/WidgetGroupCheck"
        binary.parent.mkdir(parents=True)
        (app / "Contents/Info.plist").write_bytes(plistlib.dumps({
            "CFBundleIdentifier": "dev.owncalendar.mac.Widgets" if signed else "dev.owncalendar.mac.GroupTest",
            "CFBundleExecutable": binary.name, "CFBundlePackageType": "APPL",
            "CFBundleVersion": "1", "LSBackgroundOnly": True,
        }))
        subprocess.run(["xcrun", "swiftc", "-target", platform.machine()+"-apple-macosx14.0",
                        "-parse-as-library", "-D", "WIDGET_GROUP_CHECK",
                        "Extensions/Widgets/CalendarWidgets.swift", "scripts/WidgetGroupCheck.swift",
                        "-o", binary], check=True)
        widget = host / "Contents/PlugIns/Widgets.appex"
        permissions = subprocess.check_output(
            ["codesign", "-d", "--entitlements", "-", "--xml", widget], stderr=subprocess.PIPE)
        entitlements = Path(folder) / "reader.entitlements"
        entitlements.write_bytes(permissions)
        if signed:
            profile = "Contents/embedded.provisionprofile"
            (app / profile).write_bytes((widget / profile).read_bytes())
        identity = os.environ["MACOS_SIGN_IDENTITY"] if signed else "-"
        subprocess.run(["codesign", "--force", "--options", "runtime", "--timestamp=none",
                        "--sign", identity, "--entitlements", entitlements, app], check=True)
        if signed:
            check_bundle_profile(app, "dev.owncalendar.mac.Widgets", plistlib.loads(permissions), team)
        else:
            # Never contact the real group in an ad hoc build.
            result = subprocess.run([binary, "--audit-widget-group", "invalid"], timeout=20)
            if result.returncode != 36:
                raise RuntimeError("Reader did not reject malformed probe identifier")
            print("Widget reader rejected an invalid identifier. App Group requires Developer ID.")
            return
        output = subprocess.check_output(
            [host / "Contents/MacOS/OwnCalendar", "--smoke-test", "--audit-widget-group"],
            timeout=60, text=True)
        match = re.search(r"^WIDGET_PROBE ([A-F0-9-]+)$", output, re.MULTILINE)
        if not match:
            raise RuntimeError("Missing test snapshot")
        nonce = str(uuid.UUID(match.group(1))).upper()
        reply = subprocess.check_output([binary, "--audit-widget-group", nonce], timeout=30, text=True)
        if reply.strip() != "WIDGET_GROUP_OK " + nonce:
            raise RuntimeError("Missing widget confirmation")
        print("App Group verified across the signed host and sandboxed widget reader")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path)
    parser.add_argument("--team")
    args = parser.parse_args()
    run(args.app.resolve(), args.team)
