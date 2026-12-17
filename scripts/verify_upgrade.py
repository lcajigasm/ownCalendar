# SPDX-License-Identifier: MPL-2.0
"""Rehearse preview storage upgrade and rollback in an isolated folder."""
from pathlib import Path
import os
import resource
import shutil
import signal
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
BASE = "14de6ce9c638c212cf09c743d658637cb030699e"
MODULES = ("Sources/Domain", "Sources/Storage", "Sources/Sync")
PACKAGE = """// swift-tools-version: 5.10
import PackageDescription
let package = Package(name:"Upgrade", platforms:[.macOS(.v14)],targets:[
  .target(name:"Domain"),.target(name:"Storage",dependencies:["Domain"]),
  .target(name:"Sync",dependencies:["Domain"]),
  .executableTarget(name:"Upgrade",dependencies:["Domain","Storage","Sync"])
])
"""

def build(folder, historical):
    folder.mkdir()
    if historical:
        archive = subprocess.check_output(["git","archive",BASE,*MODULES],cwd=ROOT)
        subprocess.run(["tar","-xf","-"],input=archive,cwd=folder,check=True)
    else:
        for module in MODULES:
            shutil.copytree(ROOT/module, folder/module)
    shutil.copytree(ROOT/"scripts/Upgrade", folder/"Sources/Upgrade")
    (folder/"Package.swift").write_text(PACKAGE)
    subprocess.run(["swift","build"],cwd=folder,check=True)
    path = subprocess.check_output(["swift","build","--show-bin-path"],cwd=folder,text=True)
    return Path(path.strip())/"Upgrade"

def limit_writes():
    signal.signal(signal.SIGXFSZ,signal.SIG_IGN)
    resource.setrlimit(resource.RLIMIT_FSIZE,(1_048_576,1_048_576))

def disk_failure(old, current):
    # A separate, fixed-size image bounds the test even if the host disk is large.
    mib = 1024 * 1024
    folder = Path(tempfile.mkdtemp(prefix="owncalendar-disk-"))
    image = folder / "test.dmg"
    volume = folder / "mounted"
    volume.mkdir()
    subprocess.run(["hdiutil", "create", "-size", "64m", "-fs", "HFS+",
                    "-volname", "ownCalendarTest", image], check=True)
    subprocess.run(["hdiutil", "attach", "-quiet", "-nobrowse", "-mountpoint", volume, image],
                   check=True)
    try:
        if volume.stat().st_dev == folder.stat().st_dev or shutil.disk_usage(volume).total > 64*mib:
            raise RuntimeError("Not the isolated test disk")
        subprocess.run([old, "seed"], cwd=volume, check=True, timeout=60)
        filler = volume / "padding"
        remaining = shutil.disk_usage(volume).free - mib
        if not 0 < remaining <= 64*mib:
            raise RuntimeError("Unexpected free space on the test disk")
        with filler.open("xb") as stream:
            while remaining:
                remaining -= stream.write(b"x" * min(remaining, mib))
            stream.flush()
            os.fsync(stream.fileno())
        subprocess.run([current, "disk-full"], cwd=volume, check=True, timeout=60)
        filler.unlink()
        subprocess.run([current, "upgrade"], cwd=volume, check=True, timeout=60)
        subprocess.run([old, "rollback"], cwd=volume, check=True, timeout=60)
    finally:
        subprocess.run(["hdiutil", "detach", "-quiet", volume], check=True)
        volume.rmdir()
        image.unlink()
        folder.rmdir()


def main():
    with tempfile.TemporaryDirectory() as name:
        work = Path(name)
        old = build(work/"original", True)
        current = build(work/"candidate", False)
        disk_failure(old, current)
        for binary,stage in [(old,"seed"),(current,"limited"),(current,"upgrade"),(old,"rollback")]:
            subprocess.run([binary,stage],cwd=work,check=True,timeout=60,
                           preexec_fn=limit_writes if stage=="limited" else None,restore_signals=False)

if __name__ == "__main__":
    main()
