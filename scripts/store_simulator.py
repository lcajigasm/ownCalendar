# SPDX-License-Identifier: MPL-2.0
"""Exercise the apps on fresh simulators. Never use an existing user's device."""
import argparse
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import time
import uuid

ROOT = Path(__file__).resolve().parents[1]
APP = "dev.owncalendar.mac"
DEVICES = {
    "iphone-medium": ("iOS", ["iPhone 17 Pro", "iPhone 16 Pro", "iPhone 15 Pro"]),
    "iphone": ("iOS", ["iPhone 17 Pro Max", "iPhone 16 Pro Max", "iPhone 15 Pro Max"]),
    "ipad": ("iOS", ["iPad Pro 13-inch (M5)", "iPad Pro 13-inch (M4)", "iPad Pro (12.9-inch) (6th generation)"]),
    "tv": ("tvOS", ["Apple TV 4K (3rd generation) (at 1080p)", "Apple TV 4K (at 1080p)", "Apple TV"]),
}


def run(*args, timeout=180, check=True):
    return subprocess.run(args, cwd=ROOT, text=True, stdout=subprocess.PIPE, timeout=timeout,
                          check=check).stdout.strip()


def sim(*args, **kwargs):
    return run("xcrun", "simctl", *args, **kwargs)


def select(inventory, kind):
    system, choices = DEVICES[kind]
    candidates = [r for r in inventory["runtimes"]
                  if r["isAvailable"] and r["name"].startswith(system + " ")]
    candidates.sort(key=lambda r: tuple(map(int, r["version"].split("."))), reverse=True)
    for runtime in candidates:
        available = runtime.get("supportedDeviceTypes") or inventory["devicetypes"]
        for name in choices:
            for device in available:
                if device["name"] == name:
                    return device["identifier"], runtime["identifier"]
    raise RuntimeError(f"No compatible simulator for {kind}. Install {system} in Xcode Settings.")


def build(system):
    target, sdk = ("Mobile", "iphonesimulator") if system == "iOS" else ("TV", "appletvsimulator")
    derived = ROOT / ".build" / (target + "Sim")
    scheme = "OwnCalendar" + target
    subprocess.run(["xcodebuild", "-quiet", "-project", "ownCalendar.xcodeproj", "-scheme", scheme,
                    "-configuration", "Debug", "-destination", f"generic/platform={system} Simulator",
                    "-derivedDataPath", derived, "ARCHS=" + platform.machine(), "build"],
                   cwd=ROOT, check=True, timeout=900)
    return derived / "Build/Products" / ("Debug-" + sdk) / (scheme + ".app")


def launch(device, marker, scenario):
    marker.unlink(missing_ok=True)
    sim("launch", "--terminate-running-process", device, APP, scenario,
        "-AppleLanguages", "(es)", "-AppleLocale", "es_ES")
    for _ in range(120):
        if marker.is_file():
            message = marker.read_text()
            if message != "OK":
                raise RuntimeError(message)
            return
        time.sleep(0.5)
    raise RuntimeError("The app did not confirm the requested scenario: " + scenario)


def exercise(kind, choice, app, output):
    device = str(uuid.UUID(sim("create", "ownCalendar QA " + kind, *choice)))
    try:
        sim("boot", device)
        sim("bootstatus", device, "-b", timeout=420)
        sim("install", device, app)
        container = Path(sim("get_app_container", device, APP, "data"))
        marker = container / ("Library/Caches" if kind == "tv" else "Documents") / "qa-result.txt"
        launch(device, marker, "--store-sample")
        time.sleep(3)
        dest = output / kind
        dest.mkdir(parents=True, exist_ok=True)
        raw = dest / "display.png"
        sim("io", device, "screenshot", raw)
        run("magick", raw, "-alpha", "off", "-strip", "PNG24:" + str(dest / "agenda.png"))
        raw.unlink()
        print(kind, run("magick", "identify", "-format", "%wx%h", dest / "agenda.png"), flush=True)
        if kind != "tv":
            sim("privacy", device, "grant", "calendar", APP)
            launch(device, marker, "--eventkit-test")
            launch(device, marker, "--eventkit-restored")
            sim("privacy", device, "revoke", "calendar", APP)
            launch(device, marker, "--eventkit-revoked")
            print(kind, "EventKit CRUD, recurring event, stale deletion, relaunch, revocation and disconnect OK")
        else:
            launch(device, marker, "--feed-test")
            print(kind, "Keychain, mock HTTPS feed and privacy OK")
    finally:
        sim("shutdown", device, check=False)
        sim("delete", device)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("device", choices=[*DEVICES, "all"], default="all", nargs="?")
    args = parser.parse_args()
    os.environ.setdefault("DEVELOPER_DIR", "/Applications/Xcode.app/Contents/Developer")
    if subprocess.run(["xcodebuild", "-checkFirstLaunchStatus"]).returncode:
        raise SystemExit("Finish Xcode setup before using simctl.")
    if not shutil.which("magick"):
        raise SystemExit("ImageMagick is required to generate RGB screenshots.")
    inventory = json.loads(sim("list", "--json"))
    products = {}
    output = ROOT / ".build" / "store-captures" / str(uuid.uuid4())
    print(output, flush=True)
    for kind in (DEVICES if args.device == "all" else [args.device]):
        choice = select(inventory, kind)
        system = DEVICES[kind][0]
        if system not in products:
            products[system] = build(system)
        exercise(kind, choice, products[system], output)


if __name__ == "__main__":
    main()
