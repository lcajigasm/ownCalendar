# SPDX-License-Identifier: MPL-2.0
"""Run after archiving. Reports outstanding automated release gates, never uploads."""
import argparse
import struct
import subprocess
import sys
from pathlib import Path
from urllib.request import urlopen
from verify_store import ROOT, verify

parser = argparse.ArgumentParser()
parser.add_argument("directory", type=Path, help="directory printed by scripts/appstore.sh")
parser.add_argument("--online", action="store_true", help="check the public GitHub Pages URLs")
args = parser.parse_args()
errors = []


def check(label, test):
    try:
        if not test():
            raise ValueError("missing or invalid")
        print("OK", label)
    except Exception as error:
        errors.append(label)
        print("BLOCKED", label, str(error))


def archive_check(name):
    archive = args.directory / (name + ".xcarchive")
    verify(archive)
    app = archive / "Products" / "Applications" / (name + ".app")
    subprocess.run(["codesign", "--verify", "--deep", "--strict", app], check=True)
    metadata = subprocess.check_output(["codesign", "-dvv", app], stderr=subprocess.STDOUT)
    return b"TeamIdentifier=" in metadata and b"TeamIdentifier=not set" not in metadata and (
        b"Authority=Apple Development:" in metadata or b"Authority=Apple Distribution:" in metadata)


def captures(folder, sizes):
    paths = list((ROOT / "AppStore/es" / folder).glob("*.png"))
    if not 1 <= len(paths) <= 10:
        return False
    for path in paths:
        data = path.read_bytes()
        if (data[:8] != b"\x89PNG\r\n\x1a\n" or struct.unpack(">II", data[16:24]) not in sizes
                or data[25] != 2 or b"tRNS" in data):
            raise ValueError(path.name)
    return True


def public_page(page):
    with urlopen(f"https://lcajigasm.github.io/ownCalendar/{page}.html", timeout=12) as response:
        return response.status == 200 and b"ownCalendar" in response.read(50000)


for name in ("OwnCalendar", "OwnCalendarMobile", "OwnCalendarTV"):
    check(name + " archive and team signature", lambda: archive_check(name))
for folder, sizes in {
    "": [(2560, 1600), (2880, 1800), (1440, 900), (1280, 800)],
    "iphone-medium": [(1206, 2622), (1179, 2556)],
    "iphone": [(1320, 2868), (1290, 2796)],
    "duo/outer": [(1398, 2034), (2034, 1398)],
    "duo/inner": [(2853, 2007), (2007, 2853)],
    "ipad": [(2064, 2752), (2048, 2732)],
    "tv": [(1920, 1080), (3840, 2160)],
}.items():
    check((folder or "mac") + " RGB PNG screenshots", lambda: captures(folder, sizes))
for page in ("privacy", "support"):
    check("local " + page, lambda: (ROOT / ".build/site" / (page + ".html")).is_file())
    if args.online:
        check("public " + page, lambda: public_page(page))
if not args.online:
    print("SKIPPED public URLs. Re-run with --online after deployment.")
print("Manual review, distribution validation and device checks remain in AppStore/README.md.")
sys.exit(1 if errors else 0)
