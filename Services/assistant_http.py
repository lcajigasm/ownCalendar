# SPDX-License-Identifier: MPL-2.0
"""Stateless MCP endpoint for a single Mac grant, behind a trusted HTTPS proxy."""
import argparse
import json
import os
import secrets
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

from assistant import Access


def handler(access, key):
    if len(key) < 32 or not key.isascii() or not key.isalnum():
        raise ValueError("Usa una clave alfanumérica aleatoria de al menos 32 caracteres")

    class Service(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def respond(self, status, value=None):
            data = b"" if value is None else json.dumps(value).encode()
            self.send_response(status)
            if status == 401:
                self.send_header("WWW-Authenticate", "Bearer")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

        def do_GET(self):
            self.respond(405)

        def do_POST(self):
            self.connection.settimeout(10)
            if self.path != "/mcp":
                return self.respond(404)
            if "Origin" in self.headers:
                return self.respond(403)
            credentials = self.headers.get_all("Authorization", [])
            if len(credentials) != 1 or not secrets.compare_digest(
                    credentials[0].encode(), ("Bearer " + key).encode()):
                return self.respond(401)
            try:
                access.current()
            except (OSError, KeyError, TypeError, ValueError):
                return self.respond(403)
            if self.headers.get_content_type() != "application/json":
                return self.respond(415)
            try:
                if "Transfer-Encoding" in self.headers or len(self.headers.get_all("Content-Length", [])) != 1:
                    return self.respond(400)
                length = int(self.headers["Content-Length"])
                if not 0 < length <= 65536:
                    return self.respond(413)
                message = json.loads(self.rfile.read(length))
                if not isinstance(message, dict) or message.get("jsonrpc") != "2.0" or not isinstance(message.get("method"), str):
                    return self.respond(400)
                if "id" not in message and not message["method"].startswith("notifications/"):
                    return self.respond(400)
                reply = access.process(message)
            except (KeyError, ValueError, TypeError, RecursionError, TimeoutError):
                return self.respond(400)
            if reply is None:
                return self.respond(202)
            return self.respond(200, reply)

    return Service


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("directory")
    parser.add_argument("--port", type=int, default=8767)
    args = parser.parse_args()
    os.umask(0o077)
    service = handler(Access(args.directory), os.environ.pop("OWNCAL_MCP_KEY", ""))
    with ThreadingHTTPServer(("127.0.0.1", args.port), service) as server:
        server.serve_forever()
