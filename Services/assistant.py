# SPDX-License-Identifier: MPL-2.0
"""Local JSON-RPC endpoint. A grant folder contains one limited agenda snapshot."""
import argparse
import hashlib
import json
import secrets
import sys
import time
from pathlib import Path


class Access:
    def __init__(self, directory):
        self.directory = Path(directory)
        self.permission = self.directory / "access.json"
        self.identity = self.read()["id"]

    def read(self):
        grant = json.loads(self.permission.read_text())
        if grant["expires"] < time.time():
            raise ValueError("Permiso caducado")
        return grant

    def audit(self, tool, result):
        path = self.directory/"access.log"
        with path.open("a") as log:
            log.write(json.dumps(dict(time=int(time.time()),tool=tool,result=result))+"\n")

    def current(self):
        grant = self.read()
        if self.identity != grant["id"]:
            raise ValueError("Autorización revocada")
        return grant

    def invoke(self, name, args):
        grant = self.current()
        if not isinstance(args, dict):
            raise ValueError("Argumentos incorrectos")
        allowed = {"agenda_search","agenda_read","agenda_openings"}
        if grant["drafts"]:
            allowed.add("draft_create")
            if grant.get("requests"):
                allowed.update(("request_send", "request_delete"))
        if name not in allowed:
            self.audit("unknown","denied")
            raise ValueError("Acción no permitida")
        self.audit(name,"access")
        rows = [r for r in grant["items"] if r["group"] in grant["groups"]]
        if name == "agenda_search":
            query = str(args.get("query","")).casefold()
            return [r for r in rows if query in r["title"].casefold()][:100]
        if name == "agenda_read":
            return next((r for r in rows if r["id"] == args["id"]),None)
        if name == "agenda_openings":
            return grant["slots"][:100]
        if name.startswith("request_"):
            row = next((r for r in rows if r["id"] == args["id"] and r.get("reviewable")), None)
            if row is None:
                raise ValueError("Elemento fuera del permiso")
            return self.propose(dict(title=row["title"], group=row["group"], grant=self.identity,
                                     action=name, target=row["id"]))
        title = args["title"]
        group = args["group"]
        if group not in grant["groups"] or not isinstance(title,str) or not 1<=len(title)<=250:
            raise ValueError("Borrador no permitido")
        return self.propose(dict(title=title,group=group,grant=self.identity))

    def propose(self, payload):
        token = secrets.token_hex(16)
        file = self.directory/(token+".pending")
        with file.open("x") as stream:
            json.dump(payload,stream)
        file.rename(self.directory/(token+".draft"))
        return {"draft":token,"status":"Pendiente de revisión en el Mac"}

    def process(self, message):
        method = message["method"]
        if "id" not in message:
            return None
        response = dict(jsonrpc="2.0",id=message["id"])
        try:
            if method == "initialize":
                response["result"] = dict(protocolVersion="2025-03-26",capabilities={"tools":{}},
                                          serverInfo=dict(name="ownCalendar",version="0.2"))
            elif method == "ping":
                response["result"] = {}
            elif method == "tools/list":
                methods = {"agenda_search":["query"],"agenda_read":["id"],"agenda_openings":[]}
                grant = self.current()
                if grant["drafts"]:
                    methods["draft_create"]=["title","group"]
                    if grant.get("requests"):
                        methods.update(request_send=["id"], request_delete=["id"])
                response["result"] = {"tools":[dict(name=name,description=name.replace("_"," "),
                    inputSchema=dict(type="object",properties={k:{"type":"string"} for k in keys},
                                     required=keys,additionalProperties=False)) for name,keys in methods.items()]}
            elif method == "tools/call":
                params = message["params"]
                result = self.invoke(params["name"],params.get("arguments",{}))
                response["result"] = dict(content=[dict(type="text",text=json.dumps(result,ensure_ascii=False))])
            else:
                response["error"] = dict(code=-32601,message="Método no disponible")
        except (KeyError,ValueError,OSError,TypeError):
            response["error"] = dict(code=-32602,message="Datos incorrectos o permiso no disponible")
        return response


def ingest(access, source):
    from email.parser import BytesParser
    from email.policy import default
    raw = Path(source).read_bytes()
    if len(raw)>10000000:
        raise ValueError("Mensaje demasiado grande")
    grant = access.read()
    if not grant["drafts"]:
        raise ValueError("Solo lectura")
    message = BytesParser(policy=default).parsebytes(raw)
    digest = hashlib.sha256(str(message["Message-ID"] or raw).encode()).hexdigest()
    marker = access.directory/(digest+".received")
    if marker.exists():
        return
    summary = str(message["Subject"] or "Mensaje")[:180]
    attachments = [str(p.get_filename()) for p in message.iter_attachments() if p.get_filename()]
    title = (summary+" "+" ".join(attachments))[:250]
    access.invoke("draft_create",dict(group=grant["groups"][0],title=title))
    marker.touch()
    access.audit("mail","draft")


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("directory")
    parser.add_argument("--mail")
    args=parser.parse_args()
    access=Access(args.directory)
    if args.mail:
        ingest(access,args.mail)
    else:
        for line in sys.stdin:
            try:
                reply=access.process(json.loads(line))
            except (ValueError,TypeError,KeyError):
                reply=dict(jsonrpc="2.0",id=None,error=dict(code=-32700,message="JSON inválido"))
            if reply is not None:
                print(json.dumps(reply,ensure_ascii=False),flush=True)
