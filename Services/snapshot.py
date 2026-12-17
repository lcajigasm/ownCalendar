# SPDX-License-Identifier: MPL-2.0
"""Consistent SQLite copy for backup and restoration into a new file."""
import argparse
from contextlib import closing
import os
from pathlib import Path
import sqlite3
import tempfile


def verify(db):
    if db.execute("PRAGMA integrity_check").fetchall() != [("ok",)]:
        raise ValueError("Integridad SQLite incorrecta")
    if db.execute("PRAGMA foreign_key_check").fetchone():
        raise ValueError("Referencias incorrectas")
    tables = {r[0] for r in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
    if not ({"pages","answers","slots","deliveries"} <= tables or {"aliases","drafts"} <= tables):
        raise ValueError("Base de datos de servicio desconocida")


def copy_database(source, destination):
    destination = Path(destination)
    with closing(sqlite3.connect(Path(source).resolve().as_uri()+"?mode=ro", uri=True)) as src:
        src.execute("PRAGMA trusted_schema=OFF")
        verify(src)
        with tempfile.TemporaryDirectory(dir=destination.parent) as temp:
            path = Path(temp)/"copy.sqlite"
            path.touch(mode=0o600)
            with closing(sqlite3.connect(path)) as target:
                src.backup(target)
                target.execute("PRAGMA trusted_schema=OFF")
                verify(target)
                target.execute("PRAGMA journal_mode=DELETE")
            os.link(path, destination)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("source")
    parser.add_argument("destination")
    opts = parser.parse_args()
    copy_database(opts.source, opts.destination)
