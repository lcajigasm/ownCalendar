"""Rehearse preview storage upgrade and rollback in an isolated folder."""
from pathlib import Path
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

def main():
    with tempfile.TemporaryDirectory() as name:
        work = Path(name)
        old = build(work/"original", True)
        current = build(work/"candidate", False)
        for binary,stage in [(old,"seed"),(current,"limited"),(current,"upgrade"),(old,"rollback")]:
            subprocess.run([binary,stage],cwd=work,check=True,timeout=60,
                           preexec_fn=limit_writes if stage=="limited" else None,restore_signals=False)

if __name__ == "__main__":
    main()
