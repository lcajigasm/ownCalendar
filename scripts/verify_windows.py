# SPDX-License-Identifier: MPL-2.0
"""Quit and relaunch an isolated macOS test bundle, retaining native scene state."""
import argparse
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
ID = "dev.owncalendar.mac.RelaunchCheck"


def launch(app, *args):
    invocation = [app / "Contents/MacOS/OwnCalendar", "--smoke-test",
                  "--audit-relaunch", "-NSQuitAlwaysKeepsWindows", "YES", *args]
    # Wait for the app itself, independent of inheritable pipes held by macOS helpers.
    with tempfile.TemporaryDirectory() as log_dir, tempfile.TemporaryFile(
            mode="w+t", encoding="utf-8") as log:
        try:
            with subprocess.Popen(invocation, stdout=log) as process:
                try:
                    code = process.wait(timeout=240 if "--audit-split" in args else 90)
                except subprocess.TimeoutExpired:
                    try:
                        if os.environ.get("OWNCAL_RUNNER") == "github-hosted":
                            trace = Path(log_dir) / "trace.txt"
                            subprocess.run(["sample", str(process.pid), "1", "-file", trace],
                                           timeout=10, check=False)
                            if trace.exists():
                                stack = trace.read_text(errors="replace").partition("Call graph:")[2]
                                print(stack[:4500])
                    finally:
                        if process.poll() is None:
                            process.kill()
                    raise
                if code:
                    raise subprocess.CalledProcessError(code, invocation)
        finally:
            log.seek(0)
            output = log.read()
            print(output, flush=True)
    scenes, frames = {}, {}
    for line in output.splitlines():
        if line.startswith("SCENE "):
            key, period, pinned, date = line[6:].split("|")
            scenes[key] = (period, pinned, int(date))
        elif line.startswith("FRAME ownCalendar.main."):
            key, rect = line.removeprefix("FRAME ownCalendar.main.").split(" ", 1)
            frames[key] = rect
    if len(scenes) != 2 or scenes.keys() != frames.keys() or len(set(frames.values())) != 2:
        raise RuntimeError("Two distinct windows with matching toolbar IDs are required")
    values = sorted(scenes.values(), key=lambda row: row[2])
    if ([row[:2] for row in values] != [("Día", "true"), ("Año", "false")]
            or values[1][2] - values[0][2] != 90_000_000):
        raise RuntimeError("Unexpected view, inspector or date in a window")
    return scenes, frames


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tiles", action="store_true", help="Check ordinary side-by-side windows on a wide display")
    parser.add_argument("--split", action="store_true", help="Wait for manual Split View pairing")
    args = parser.parse_args()
    if os.environ.get("OWNCAL_RUNNER") == "github-hosted":
        verify(ROOT / ".build/ownCalendar.app", args)
        return
    with tempfile.TemporaryDirectory(dir=ROOT / ".build") as temp:
        app = Path(temp) / "RelaunchCheck.app"
        subprocess.run(["ditto", ROOT / ".build/ownCalendar.app", app], check=True)
        subprocess.run(["plutil", "-replace", "CFBundleIdentifier", "-string", ID,
                        app / "Contents/Info.plist"], check=True)
        subprocess.run(["codesign", "--force", "--sign", "-", "--entitlements",
                        ROOT / "ownCalendar.entitlements", app], check=True)
        verify(app, args)


def verify(app, args):
    if launch(app, "--seed-scenes") != launch(app):
        raise RuntimeError("Native scene or frame changed after relaunch")
    print("Two independent dates, views, inspector settings and frames restored after quit")
    if args.tiles:
        launch(app, "--audit-tiles")
    if args.split:
        print("Pair both ownCalendar windows in Split View using the green window button. "
              "Keep the mini calendar visible. Timeout: 120 seconds.", flush=True)
        launch(app, "--audit-split")


if __name__ == "__main__":
    main()
