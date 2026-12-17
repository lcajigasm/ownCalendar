# SPDX-License-Identifier: MPL-2.0
"""Prepare the macOS host plist before signing. Desktop credentials are public."""
import os
import plistlib
import re
import sys
from pathlib import Path


def settings(env):
    google = env.get("OWNCAL_GOOGLE_ID", "").strip()
    secret = env.get("OWNCAL_GOOGLE_DESKTOP_SECRET", "").strip()
    microsoft = env.get("OWNCAL_MICROSOFT_ID", "").strip()
    result = {}
    if google or secret:
        if not re.fullmatch(r"[0-9]+-[a-zA-Z0-9_-]+\.apps\.googleusercontent\.com", google):
            raise ValueError("Invalid OWNCAL_GOOGLE_ID")
        if not re.fullmatch(r"[a-zA-Z0-9_-]+", secret):
            raise ValueError("Missing or invalid OWNCAL_GOOGLE_DESKTOP_SECRET")
        result.update(OwnGoogleClientID=google, OwnGoogleDesktopSecret=secret)
    if microsoft:
        if not re.fullmatch(r"[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}", microsoft):
            raise ValueError("Invalid OWNCAL_MICROSOFT_ID")
        result["OwnMicrosoftClientID"] = microsoft
    if env.get("OWNCAL_REQUIRE_OAUTH") == "1" and not (google and microsoft):
        raise ValueError("Both desktop OAuth clients are required for distribution")
    return result


if __name__ == "__main__":
    values = settings(os.environ)
    if sys.argv[1] == "--verify":
        info = plistlib.loads(Path(sys.argv[2]).read_bytes())
        if any(info.get(k) != v for k, v in values.items()):
            sys.exit("OAuth configuration mismatch in built app")
    else:
        info = plistlib.loads(Path("Info.plist").read_bytes())
        info.update(values)
        Path(sys.argv[1]).write_bytes(plistlib.dumps(info))
