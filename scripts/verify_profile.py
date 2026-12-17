# SPDX-License-Identifier: MPL-2.0
"""Transfer a synthetic sync account between loopback servers without copying credentials."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import threading
import uuid

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "Services"))
from sync_server import Origin, ThreadingHTTPServer, handler


def phase(name, folder, run):
    exchange = folder / "exchange"
    exchange.mkdir(parents=True, exist_ok=True)
    history = exchange / "history.json"
    binary = Path(subprocess.check_output(
        ["swift", "build", "--show-bin-path"], cwd=ROOT, text=True).strip()) / "ProfileChecks"
    with tempfile.TemporaryDirectory() as tmp:
        origin = Origin(str(Path(tmp) / "origin.sqlite"))
        if name == "send":
            account, key = origin.register()
        else:
            # Only the synthetic account ID and calendar log travel with the profile.
            rows = json.loads(history.read_bytes())
            account = str(uuid.UUID(rows[0][0]))
            with origin.transaction() as con:
                con.execute("INSERT INTO accounts(id, credential, seq) VALUES(?, ?, ?)",
                            (account, "", len(rows)))
                con.executemany("INSERT INTO changes(account,seq,object,payload,operation,signature) "
                                "VALUES(?,?,?,?,?,?)", rows)
            key = origin.rotate(account)
        with ThreadingHTTPServer(("127.0.0.1", 0), handler(origin)) as server:
            thread = threading.Thread(target=server.serve_forever)
            thread.start()
            try:
                subprocess.run([binary], check=True, timeout=120, env=dict(
                    os.environ, PROFILE_DIR=str(folder.resolve()), PROFILE_RUN=run,
                    PROFILE_PHASE=name, PROFILE_TOKEN=key, PROFILE_PORT=str(server.server_port)))
            finally:
                server.shutdown()
                thread.join()
        with origin.transaction() as con:
            changes = con.execute("SELECT account,seq,object,payload,operation,signature "
                                  "FROM changes ORDER BY seq").fetchall()
            if len(changes) != (1 if name == "send" else 2):
                raise AssertionError("El perfil creó escrituras inesperadas")
            history.write_text(json.dumps(list(map(list, changes))))
        for file in exchange.iterdir():
            if any(value in file.read_bytes() for value in
                   (key.encode(), b"privado-", b"contact-", b"Plantilla ")):
                raise AssertionError("Contenido privado en claro")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("step", nargs="?", choices=["send", "reply", "receive"])
    args = parser.parse_args()
    if args.step:
        phase(args.step, ROOT / ".build" / "profile-drill", os.environ["GITHUB_RUN_ID"])
        return
    with tempfile.TemporaryDirectory() as tmp:
        a, b = Path(tmp) / "a", Path(tmp) / "b"
        run = str(uuid.uuid4())
        phase("send", a, run)
        shutil.copytree(a / "exchange", b / "exchange")
        phase("reply", b, run)
        shutil.copytree(b / "exchange", a / "exchange", dirs_exist_ok=True)
        phase("receive", a, run)


if __name__ == "__main__":
    main()
