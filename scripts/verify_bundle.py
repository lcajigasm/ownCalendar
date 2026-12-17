# SPDX-License-Identifier: MPL-2.0
"""Inspect signed macOS products, including the two embedded extensions."""
from pathlib import Path
import argparse
import json
import plistlib
import subprocess


def verify_release(bundle, expected_id, permissions, distribution=False):
    host = expected_id == "dev.owncalendar.mac"
    if distribution:
        # Developer ID: the provisioned permissions, plus the identifiers that
        # check_bundle_profile has already matched against the profile.
        expected = Path(__file__).resolve().parents[1] / "Extensions" / (
            "Host.entitlements" if host else "Extensions.entitlements")
        permissions = {key: value for key, value in permissions.items()
                       if key not in ("com.apple.application-identifier",
                                      "com.apple.developer.team-identifier")}
    else:
        expected = Path(__file__).resolve().parents[1] / (
            "ownCalendar.entitlements" if host else "Extensions/Local.entitlements")
    baseline = plistlib.loads(expected.read_bytes())
    if permissions.get("com.apple.security.get-task-allow") or permissions != baseline:
        raise ValueError(f"Permisos inesperados en Release de {expected_id}")
    signature = subprocess.run(["codesign", "-dv", bundle], capture_output=True,
                               text=True, check=True).stderr
    if not any("runtime" in line for line in signature.splitlines() if line.startswith("CodeDirectory ")):
        raise ValueError(f"Falta Hardened Runtime en {expected_id}")


def verify(bundle, expected_id, release, team=None, distribution=False):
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
    if team is not None:
        if __package__:
            from .check_profiles import check_bundle_profile
        else:
            from check_profiles import check_bundle_profile
        check_bundle_profile(bundle, expected_id, permissions, team)
    if release:
        verify_release(bundle, expected_id, permissions, distribution)
    if expected_id == "dev.owncalendar.mac":
        if not info.get("NSLocationUsageDescription") or not permissions.get("com.apple.security.personal-information.location"):
            raise ValueError("Configuración de ubicación incompleta")
        if "dev.owncalendar.mac.event" not in info.get("NSUserActivityTypes",[]) or not any(
                entry.get("NSMessage")=="captureSelection" for entry in info.get("NSServices",[])):
            raise ValueError("Falta la actividad de Notas rápidas o el servicio de texto")
        metadata = bundle/"Contents"/"Resources"/"Metadata.appintents"/"extract.actionsdata"
        catalog = json.loads(metadata.read_bytes())
        required = {"ReadAgendaIntent", "SearchAgendaIntent", "GoToDayIntent", "CreateEntryIntent",
                    "FinishTaskIntent", "SelectSetIntent"}
        shortcuts = {entry["actionIdentifier"] for entry in catalog["autoShortcuts"]}
        if not required <= shortcuts or not required <= catalog["actions"].keys():
            raise ValueError("Catálogo de Atajos incompleto")
        focus = catalog["actions"]["CalendarFocusFilter"]
        if "com.apple.link.systemProtocol.FocusConfiguration" not in focus["systemProtocols"]:
            raise ValueError("Falta el filtro de concentración")
    if expected_id.endswith(".Widgets"):
        metadata = bundle/"Contents"/"Resources"/"Metadata.appintents"
        if not metadata.is_dir() or not any(metadata.iterdir()):
            raise ValueError("Faltan metadatos de configuración de widgets")
    print(f"{expected_id} · firma y sandbox verificados")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("app", type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--preview-release", action="store_true")
    mode.add_argument("--provisioned", metavar="TEAM_ID", help="Check development profiles and App Group")
    mode.add_argument("--distribution", metavar="TEAM_ID",
                      help="Check a Developer ID release with its profiles and App Group")
    args = parser.parse_args()
    app = args.app
    release = args.preview_release or args.distribution is not None
    team = args.provisioned or args.distribution
    distribution = args.distribution is not None
    verify(app, "dev.owncalendar.mac", release, team, distribution)
    for name in ("Widgets", "Share"):
        verify(app/"Contents"/"PlugIns"/(name+".appex"), "dev.owncalendar.mac."+name, release, team, distribution)
