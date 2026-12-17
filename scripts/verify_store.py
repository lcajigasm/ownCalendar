# SPDX-License-Identifier: MPL-2.0
"""Check built App Store products, without contacting Apple's servers."""
import plistlib
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REFERENCE = plistlib.loads((ROOT / "Info.plist").read_bytes())
CONFIG = {
    "MacOSX": ("OwnCalendar", [], "14.0"),
    "iPhoneOS": ("OwnCalendarMobile", [1, 2], "17.0"),
    "AppleTVOS": ("OwnCalendarTV", [3], "17.0"),
}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def verify(directory):
    archive = Path(directory)
    app, = (archive / "Products/Applications").glob("*.app")
    mac = (app / "Contents").is_dir()
    bundle = app / "Contents" if mac else app
    resources = bundle / "Resources" if mac else bundle
    info = plistlib.loads((bundle / "Info.plist").read_bytes())
    platform, = info["CFBundleSupportedPlatforms"]
    name, family, minimum = CONFIG[platform]
    require(app.stem == name and info["CFBundleExecutable"] == name, "Unexpected executable")
    for key in ("CFBundleIdentifier", "CFBundleShortVersionString", "CFBundleVersion",
                "LSApplicationCategoryType"):
        require(info[key] == REFERENCE[key], f"{name}: mismatched {key}")
    require(info.get("ITSAppUsesNonExemptEncryption") is False,
            f"{name}: review export compliance and ITSAppUsesNonExemptEncryption")
    require(info.get("UIDeviceFamily", []) == family, f"{name}: wrong device family")
    require(info["LSMinimumSystemVersion" if mac else "MinimumOSVersion"] == minimum, name)
    require(plistlib.loads((resources / "PrivacyInfo.xcprivacy").read_bytes()) ==
            plistlib.loads((ROOT / "PrivacyInfo.xcprivacy").read_bytes()), "Privacy manifest")
    binary = (bundle / "MacOS" if mac else bundle) / name
    archs = subprocess.check_output(["lipo", "-archs", binary], text=True).split()
    require("arm64" in archs and (not mac or "x86_64" in archs), "Architectures")
    if mac:
        require((resources / info["CFBundleIconFile"]).is_file(), "Missing Mac icon")
        for ext, display in (("Widgets", "ownCalendar Widgets"), ("Share", "ownCalendar")):
            path = bundle / "PlugIns" / (ext + ".appex") / "Contents/Info.plist"
            extension = plistlib.loads(path.read_bytes())
            require(extension.get("CFBundleDisplayName") == display, f"{ext}: CFBundleDisplayName")
            require(extension["CFBundleIdentifier"] == info["CFBundleIdentifier"] + "." + ext, ext)
            for key in ("CFBundleVersion", "CFBundleShortVersionString"):
                require(extension[key] == info[key], f"{ext}: {key}")
    else:
        require((resources / "Assets.car").is_file() and info["CFBundleIcons"]["CFBundlePrimaryIcon"],
                "Missing icon catalog")
        if platform == "AppleTVOS":
            require(info["TVTopShelfImage"]["TVTopShelfPrimaryImageWide"], "Top Shelf")
        else:
            require(info["CFBundleIcons~ipad"]["CFBundlePrimaryIcon"], "Missing iPad icon")
    if platform != "AppleTVOS":
        require(info["NSCalendarsFullAccessUsageDescription"].strip(), "Calendar purpose missing")
    print(platform, info["CFBundleShortVersionString"], info["CFBundleVersion"], archs, archive)


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit("Usage: verify_store.py ARCHIVE.xcarchive [...]")
    for item in sys.argv[1:]:
        verify(item)
