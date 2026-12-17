# SPDX-License-Identifier: MPL-2.0
"""Match the latest valid Mac upload to a public release or a candidate on main."""
import json
import os
from pathlib import Path
import plistlib
import re
import subprocess
import sys
import time
from urllib.parse import urlencode
from urllib.request import Request, urlopen

from scripts.check_version import check, ROOT


def latest():
    import jwt

    now = int(time.time())
    token = jwt.encode(
        {"iss": os.environ["ISSUER"], "iat": now, "exp": now + 300, "aud": "appstoreconnect-v1"},
        os.environ["KEY"], algorithm="ES256", headers={"kid": os.environ["KEY_ID"]},
    )
    query = urlencode({
        "filter[app]": "6848560723", "filter[preReleaseVersion.platform]": "MAC_OS",
        "filter[processingState]": "VALID", "sort": "-uploadedDate",
        "include": "preReleaseVersion", "limit": 1,
    })
    request = Request("https://api.appstoreconnect.apple.com/v1/builds?" + query,
                      headers={"Authorization": "Bearer " + token})
    with urlopen(request, timeout=30) as response:
        return parse(json.load(response))


def parse(payload):
    build, = payload["data"]
    rel = build["relationships"]["preReleaseVersion"]["data"]
    train, = [item["attributes"] for item in payload["included"]
              if item["type"] == "preReleaseVersions" and item["id"] == rel["id"]]
    if train["platform"] != "MAC_OS" or build["attributes"]["processingState"] != "VALID":
        raise ValueError("Expected a valid Mac build")
    pair = train["version"], build["attributes"]["version"]
    if not all(re.fullmatch(r"[0-9]+(?:\.[0-9]+){0,2}", s) for s in pair):
        raise ValueError("Invalid version or build")
    return pair


def version(data):
    info = plistlib.loads(data)
    return info["CFBundleShortVersionString"], info["CFBundleVersion"]


def verify(app, expected):
    for suffix in ("", "Widgets", "Share"):
        bundle = app / "Contents/PlugIns" / (suffix + ".appex") if suffix else app
        data = (bundle / "Contents/Info.plist").read_bytes()
        identifier = "dev.owncalendar.mac" + ("." + suffix if suffix else "")
        if plistlib.loads(data)["CFBundleIdentifier"] != identifier or version(data) != expected:
            raise ValueError(f"{bundle}: expected {identifier} {expected}, found {version(data)}")
        print(identifier, *expected)


def plan(apple, main, published):
    if published is not None:
        if published != apple:
            raise ValueError(f"Existing release {published} differs from Apple {apple}. Use a new version.")
        return "verify"
    if main != apple:
        raise ValueError(f"Apple {apple} does not match main {main}")
    return "publish"


def public_action(action, apple_version, latest_tag):
    # A GitHub-only Mac update can be newer than the last App Store upload.
    if not re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+", latest_tag):
        raise ValueError("Unexpected public release tag")
    current = tuple(map(int, latest_tag[1:].split(".")))
    candidate = tuple(map(int, apple_version.split(".")))
    if action == "verify" and candidate < current:
        return "superseded"
    if action == "publish" and candidate <= current:
        raise ValueError("Refusing to downgrade the public release")
    return action


def detect():
    apple = latest()
    tag = "v" + apple[0]
    print("App Store Connect macOS:", *apple, flush=True)
    main = version((ROOT / "Info.plist").read_bytes())
    published = None
    if (ROOT / ".git").exists() and subprocess.run(
        ["git", "show-ref", "--verify", "--quiet", "refs/tags/" + tag]
    ).returncode == 0:
        published = version(subprocess.check_output(["git", "show", f"refs/tags/{tag}:Info.plist"]))
    action = plan(apple, main, published)
    if action == "publish":
        check(ROOT, "refs/tags/" + tag)
    releases = json.loads(subprocess.check_output(["gh", "release", "view", "--json", "tagName"]))
    action = public_action(action, apple[0], releases["tagName"])
    if action == "superseded":
        print(f"Homebrew follows newer public release {releases['tagName']}, skipping {tag}")
    with open(os.environ["GITHUB_OUTPUT"], "a") as out:
        print(f"action={action}\ntag={tag}\nversion={apple[0]}\nbuild={apple[1]}", file=out)


if __name__ == "__main__":
    if len(sys.argv) == 1:
        detect()
    else:
        verify(Path(sys.argv[1]), tuple(sys.argv[2:]))
