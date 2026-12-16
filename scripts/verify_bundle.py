"""Inspect signed macOS products, including the two embedded extensions."""
from pathlib import Path
import plistlib
import subprocess
import sys


def verify(bundle, expected_id):
    info = plistlib.loads((bundle/"Contents"/"Info.plist").read_bytes())
    if info.get("CFBundleIdentifier") != expected_id:
        raise ValueError(f"Identificador incorrecto en {bundle}")
    executable = bundle/"Contents"/"MacOS"/info["CFBundleExecutable"]
    if not executable.is_file():
        raise ValueError(f"Falta {executable}")
    subprocess.run(["codesign", "--verify", "--strict", bundle], check=True)
    data = subprocess.check_output(["codesign", "-d", "--entitlements", "-", "--xml", bundle],
                                   stderr=subprocess.PIPE)
    permissions = plistlib.loads(data)
    if permissions.get("com.apple.security.app-sandbox") is not True:
        raise ValueError(f"Falta sandbox en {expected_id}")
    print(f"{expected_id} · firma y sandbox verificados")


if __name__ == "__main__":
    app = Path(sys.argv[1])
    verify(app, "dev.owncalendar.mac")
    for name in ("Widgets", "Share"):
        verify(app/"Contents"/"PlugIns"/(name+".appex"), "dev.owncalendar.mac."+name)
