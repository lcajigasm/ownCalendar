# SPDX-License-Identifier: MPL-2.0
"""Preflight local macOS development builds without uploading profiles or keys."""
import datetime
from pathlib import Path
import plistlib
import subprocess
import tempfile

GROUPS = "com.apple.security.application-groups"
GROUP = "group.dev.owncalendar.mac"
APP_ID = "com.apple.application-identifier"
TEAM = "com.apple.developer.team-identifier"


def check_profile(profile, signed, bundle_id, team, certificate, now):
    expiration = profile.get("ExpirationDate")
    if not isinstance(expiration, datetime.datetime) or expiration <= now:
        raise ValueError(f"{bundle_id} · perfil caducado o sin fecha")
    if not team or profile.get("TeamIdentifier") != [team] or signed.get(TEAM) != team:
        raise ValueError(f"{bundle_id} · equipo incorrecto")
    if not certificate or certificate not in profile.get("DeveloperCertificates", []):
        raise ValueError(f"{bundle_id} · certificado ajeno al perfil")
    grants = profile.get("Entitlements", {})
    allowed = {f"{prefix}.{bundle_id}" for prefix in profile.get("ApplicationIdentifierPrefix", [])}
    if signed.get(APP_ID) not in allowed or grants.get(APP_ID) != signed[APP_ID]:
        raise ValueError(f"{bundle_id} · identificador de aplicación incorrecto")
    groups = grants.get(GROUPS)
    if not isinstance(groups, list) or GROUP not in groups or signed.get(GROUPS) != [GROUP]:
        raise ValueError(f"{bundle_id} · App Group incorrecto")
    name = "Host" if bundle_id == "dev.owncalendar.mac" else "Extensions"
    path = Path(__file__).resolve().parents[1] / "Extensions" / (name + ".entitlements")
    for key, value in plistlib.loads(path.read_bytes()).items():
        if signed.get(key) != value:
            raise ValueError(f"{bundle_id} · falta el permiso {key}")


def check_bundle_profile(bundle, bundle_id, permissions, team):
    path = bundle / "Contents" / "embedded.provisionprofile"
    if not path.is_file():
        raise ValueError(f"{bundle_id} · falta el perfil integrado de macOS")
    profile = plistlib.loads(subprocess.check_output(["security", "cms", "-D", "-i", path]))
    subprocess.run(["codesign", "--verify", "--strict", "-R=anchor apple generic", bundle],
                   check=True)
    with tempfile.TemporaryDirectory() as directory:
        subprocess.run(["codesign", "-d", "--extract-certificates", bundle.resolve()],
                       cwd=directory, check=True)
        certificate = (Path(directory) / "codesign0").read_bytes()
    check_profile(profile, permissions, bundle_id, team, certificate,
                  datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None))
