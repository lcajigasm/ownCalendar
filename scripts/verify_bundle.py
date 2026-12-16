"""Inspect signed macOS products, including the two embedded extensions."""
from pathlib import Path
import json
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
    app = Path(sys.argv[1])
    verify(app, "dev.owncalendar.mac")
    for name in ("Widgets", "Share"):
        verify(app/"Contents"/"PlugIns"/(name+".appex"), "dev.owncalendar.mac."+name)
