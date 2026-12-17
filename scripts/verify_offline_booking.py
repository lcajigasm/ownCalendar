# SPDX-License-Identifier: MPL-2.0
"""Check the booking origin after the separate macOS publisher job has ended."""
from datetime import datetime, timezone
from pathlib import Path
import tempfile
import threading
import time
from urllib.error import HTTPError
from urllib.request import urlopen

from scripts.verify_sync import booking, snapshot


def check(source, dest):
    snapshot.copy_database(source, dest)
    book = booking.Book(dest)
    with book.transaction() as con:
        token, admin = con.execute("SELECT token,admin FROM pages").fetchone()
        updated, expires = con.execute("SELECT updated,expires FROM resources").fetchone()
        assert expires - updated == 8
        assert con.execute("SELECT count(*) FROM occupied").fetchone()[0] == 1
        assert book.slots(con, token)[1]["start"] > time.time()
    time.sleep(max(0, expires - time.time()) + 0.1)
    with booking.ThreadingHTTPServer(("127.0.0.1",0), booking.handler(book)) as server:
        thread = threading.Thread(target=server.serve_forever)
        thread.start()
        try:
            url = f"http://127.0.0.1:{server.server_port}/{token}?zone=UTC"
            with urlopen(url, timeout=5) as response:
                form = response.read().decode()
            assert datetime.fromtimestamp(updated,timezone.utc).isoformat() in form
            assert "Reservas suspendidas" in form and 'name="slot"' not in form
            try:
                urlopen(url, b"name=Test&request=stale&slot=2", timeout=5).close()
            except HTTPError as error:
                error.close()
                assert error.code == 409
            else:
                raise AssertionError("A stale form made a booking")
            assert book.export(admin) == []
            print("Expired Swift publication: last update visible, form closed and POST rejected")
        finally:
            server.shutdown()
            thread.join()


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as folder:
        check(".build/booking-offline.sqlite",Path(folder) / "restored.sqlite")
