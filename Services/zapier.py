# SPDX-License-Identifier: MPL-2.0
"""Code by Zapier (Python) after a Catch Raw Hook. See README for field mapping."""
import hashlib
import hmac
import json
import re
import time


def verify(inputs, now):
    stamp = inputs["timestamp"]
    raw = inputs["raw"]
    secret = inputs["secret"]
    if not secret or not re.fullmatch(r"[0-9]{1,12}", stamp) or abs(now-int(stamp)) > 300:
        raise ValueError("Clave ausente o entrega caducada")
    digest = hmac.new(secret.encode(), (stamp+"."+raw).encode(), hashlib.sha256).hexdigest()
    if not hmac.compare_digest(digest, inputs["signature"]):
        raise ValueError("Firma incorrecta")
    message = json.loads(raw)
    uid = message["id"]
    if not re.fullmatch("[0-9a-f]{32}", uid) or inputs["key"] != uid:
        raise ValueError("Identificador de entrega incorrecto")
    return {"id": uid, "event": message["event"], "delivery_key": "oc_"+uid,
            "payload": json.dumps(message["data"], ensure_ascii=False)}


if "input_data" in globals():
    output = verify(input_data, time.time())
