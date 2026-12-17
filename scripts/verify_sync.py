# SPDX-License-Identifier: MPL-2.0
"""Run Swift clients against a disposable loopback account."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
import time

root = Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root/"Services"))
import booking
import resources
import snapshot
from sync_server import Origin, ThreadingHTTPServer, handler

def main(destination=None):
    print("Iniciando servidor temporal",flush=True)
    binary = Path(subprocess.check_output(["swift","build","--show-bin-path"],cwd=root,text=True).strip())/"SyncChecks"
    with tempfile.TemporaryDirectory() as folder:
        origin = Origin(str(Path(folder)/"integration.sqlite"))
        _, key = origin.register()
        _, recipient = origin.register()
        book = booking.Book(str(Path(folder)/"reservations.sqlite"))
        room = resources.create(book,"room" if destination is None else "calendar")
        start = int(time.time()) // 60 * 60 + 172800
        if destination is not None:
            token, admin = book.create("booking","Synthetic",1,
                [(start,start+900),(start+7200,start+8100)],start)
            resources.bind(book,room,admin)
        dropped = threading.Event()

        class LostReply(Exception):
            pass

        class Interrupted(handler(origin)):
            def send_response(self, code, message=None):
                # The origin has already committed /write before it sends its response.
                if self.path == "/write" and code == 200 and not dropped.is_set():
                    dropped.set()
                    raise LostReply()
                return super().send_response(code, message)

            def do_POST(self):
                try:
                    super().do_POST()
                except LostReply:
                    self.close_connection = True

        with ThreadingHTTPServer(("127.0.0.1",0), Interrupted) as server, ThreadingHTTPServer(("127.0.0.1",0), booking.handler(book)) as rooms:
            room_thread = threading.Thread(target=rooms.serve_forever)
            room_thread.start()
            thread = threading.Thread(target=server.serve_forever)
            thread.start()
            try:
                args = [binary] if destination is None else [binary, "--short-availability"]
                subprocess.run(args,check=True,timeout=60,env=dict(os.environ,
                    OWNCAL_SLOT_START=str(start), OWNCAL_BOOK_URL=f"http://127.0.0.1:{rooms.server_port}", OWNCAL_ROOM=room,
                    OWNCAL_DROP_REPLY="1",OWNCAL_TEST_KEY=key,OWNCAL_RECIPIENT=recipient,OWNCAL_TEST_PORT=str(server.server_port)))
                if not dropped.is_set():
                    raise AssertionError("Falta el corte de conexión tras confirmar la escritura")
                with book.transaction() as con:
                    blocked = con.execute("SELECT start,finish FROM occupied").fetchall()
                    if [tuple(row) for row in blocked] != [(start-900,start+3900)]:
                        raise AssertionError("El intervalo no respeta viaje, margen y estado libre")
                    if destination is not None:
                        page = booking.Book.page(con,token)
                        slots = book.slots(con,token)
                        assert [book.available(con,page,{},slot) for slot in slots] == [False, True]
                if destination is not None:
                    snapshot.copy_database(book.path, destination)
                print("Ocupación del Mac verificada en el servidor de reservas",flush=True)
                with origin.transaction() as con:
                    rows = con.execute("SELECT seq,payload IS NULL FROM changes ORDER BY seq").fetchall()
                    if [tuple(row) for row in rows] != [(1,0),(2,0),(3,0),(4,0),(5,1)]:
                        raise AssertionError("El historial no coincide con los cambios de los dos clientes")
                    if con.execute("SELECT count(*) FROM sessions").fetchone()[0] != 3:
                        raise AssertionError("Se esperaban tres sesiones independientes")
                print("Verificadas en SQLite tres sesiones y cinco cambios, sin duplicados",flush=True)
            finally:
                rooms.shutdown()
                room_thread.join()
                server.shutdown()
                thread.join()


if __name__ == "__main__":
    main()
