# SPDX-License-Identifier: MPL-2.0
"""Install two signed images and roll back in a temporary directory on a hosted Mac."""
import hashlib
import os
from pathlib import Path
import plistlib
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts.verify_windows import launch


def run(*args):
    subprocess.run(args, check=True, timeout=90)


def verify(app):
    run("codesign", "--verify", "--strict", "--deep", app)
    run("python3", ROOT / "scripts/verify_bundle.py", "--distribution", "8FE49DVT4T", app)
    run("xcrun", "stapler", "validate", app)
    run("spctl", "--assess", "--type", "execute", "-vv", app)
    version = plistlib.loads((app / "Contents/Info.plist").read_bytes())["CFBundleShortVersionString"]
    binary = app / "Contents/MacOS/OwnCalendar"
    for arch in ("arm64", "x86_64"):
        run("lipo", binary, "-verify_arch", arch)
    return version, hashlib.sha256(binary.read_bytes()).hexdigest()


def extract(disk, destination):
    checksum = Path(str(disk) + ".sha256").read_text().split()[0]
    if hashlib.sha256(disk.read_bytes()).hexdigest() != checksum:
        raise ValueError("Unexpected image checksum")
    run("xcrun", "stapler", "validate", disk)
    run("spctl", "--assess", "--type", "open", "--context", "context:primary-signature", "-vv", disk)
    mount = destination.parent / "image"
    mount.mkdir(exist_ok=True)
    run("hdiutil", "attach", "-readonly", "-nobrowse", "-quiet", "-mountpoint", mount, disk)
    try:
        run("ditto", mount / "OwnCalendar.app", destination)
    finally:
        run("hdiutil", "detach", "-quiet", mount)
    return verify(destination)


def replace(root, first, second):
    active = root / "OwnCalendar.app"
    backup = root / "Previous.app"
    replacement = root / "Candidate.app"
    previous = extract(first, active)
    candidate = extract(second, replacement)
    if previous[1] == candidate[1]:
        raise ValueError("Two different binaries are required")
    # Require the new app and both extensions to satisfy the installed code identities.
    for rel in (".", "Contents/PlugIns/Widgets.appex", "Contents/PlugIns/Share.appex"):
        old = subprocess.run(["codesign", "-d", "-r-", active / rel], check=True,
                             capture_output=True, text=True)
        requirement = next(line.partition(" => ")[2] for line in (old.stdout + old.stderr).splitlines()
                           if line.startswith("designated => "))
        if not requirement:
            raise ValueError("Missing designated requirement")
        run("codesign", "--verify", "--strict", "-R=" + requirement, replacement / rel)
    expected = launch(active, "--seed-scenes")
    active.rename(backup)
    replacement.rename(active)
    if verify(active) != candidate or launch(active) != expected:
        raise RuntimeError("Signed update or scene restoration failed")
    active.rename(replacement)
    backup.rename(active)
    if verify(active) != previous or launch(active) != expected:
        raise RuntimeError("Signed rollback or scene restoration failed")
    print("Signed replacement and rollback verified", previous, candidate)


if __name__ == "__main__":
    if os.environ.get("OWNCAL_RUNNER") != "github-hosted" or len(sys.argv) != 3:
        sys.exit("Use the signed-update workflow on a disposable GitHub Mac")
    with tempfile.TemporaryDirectory() as folder:
        replace(Path(folder), Path(sys.argv[1]), Path(sys.argv[2]))
