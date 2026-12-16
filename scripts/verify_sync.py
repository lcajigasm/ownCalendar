"""Run Swift clients against a disposable loopback account."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading

root = Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root/"Services"))
from sync_server import Origin, ThreadingHTTPServer, handler

def main():
    print("Iniciando servidor temporal",flush=True)
    binary = Path(subprocess.check_output(["swift","build","--show-bin-path"],cwd=root,text=True).strip())/"SyncChecks"
    with tempfile.TemporaryDirectory() as folder:
        origin = Origin(str(Path(folder)/"integration.sqlite"))
        _, key = origin.register()
        with ThreadingHTTPServer(("127.0.0.1",0), handler(origin)) as server:
            thread = threading.Thread(target=server.serve_forever)
            thread.start()
            try:
                subprocess.run([binary],check=True,timeout=60,env=dict(os.environ,
                    OWNCAL_TEST_KEY=key,OWNCAL_TEST_PORT=str(server.server_port)))
                with origin.transaction() as con:
                    rows = con.execute("SELECT seq,payload IS NULL FROM changes ORDER BY seq").fetchall()
                    if [tuple(row) for row in rows] != [(1,0),(2,0),(3,1)]:
                        raise AssertionError("El historial no coincide con los cambios de los dos clientes")
                    if con.execute("SELECT count(*) FROM sessions").fetchone()[0] != 2:
                        raise AssertionError("Se esperaban dos sesiones independientes")
                print("Verificadas en SQLite dos sesiones y tres cambios, sin duplicados",flush=True)
            finally:
                server.shutdown()
                thread.join()


if __name__ == "__main__":
    main()
