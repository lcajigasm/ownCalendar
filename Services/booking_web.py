# SPDX-License-Identifier: MPL-2.0
"""Server-rendered booking pages with keyboard navigation and no remote assets."""
import secrets

STYLE = """
:root{color-scheme:light dark;font:112.5%/1.5 system-ui,sans-serif;--bg:#f4f6fb;--paper:#fff;
--text:#172539;--line:#637084;--accent:#174f98;--focus:#aa4100}
@media(prefers-color-scheme:dark){:root{--bg:#101822;--paper:#1d2938;--text:#f4f7fc;--line:#abb8ca;
--accent:#a9d2ff;--focus:#ffc170}}
*{box-sizing:border-box}
body{margin:0;color:var(--text);background:var(--bg);overflow-wrap:anywhere}
main{width:min(100%,38rem);margin:2rem auto;padding:clamp(1rem,5vw,2.4rem);background:var(--paper);border-radius:1rem}
header{color:var(--accent);font-weight:700}
h1{font-size:1.75rem;line-height:1.2}
a{color:var(--accent)}
form{margin-block:1.25rem}
label,legend{display:block;font-weight:600}
input,select,button{display:block;max-width:100%;width:100%;font:inherit;border:1px solid var(--line);
border-radius:.5rem;padding:.6rem;margin-block:.4rem;background:var(--paper);color:var(--text)}
button{cursor:pointer;background:var(--accent);color:var(--paper);font-weight:650;border:none;margin-block:1rem}
fieldset{min-width:0;margin:1.5rem 0;padding:0;border:none}
fieldset label{display:flex;align-items:center;gap:.7rem;cursor:pointer;font-weight:400;
border:1px solid var(--line);border-radius:.5rem;padding:.6rem}
fieldset label:has(:checked){border:2px solid var(--accent);font-weight:600}
input:is([type=checkbox],[type=radio]){width:1.25rem;height:1.25rem;flex-shrink:0;accent-color:var(--accent)}
:focus-visible{outline:3px solid var(--focus);outline-offset:3px}
@media(max-width:40rem){main{margin:0;border-radius:0}}
@media(forced-colors:active){button{border:2px solid ButtonText}}
"""


def render(body, status):
    nonce = secrets.token_urlsafe(24)
    if status >= 400:
        body = '<h1>No se pudo completar la solicitud</h1><div role="alert">'+body+'</div>'
    title = body.partition("<h1>")[2].partition("</h1>")[0] or "Reservas"
    content = f"""<!doctype html><html lang="es"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title} · ownCalendar</title><style nonce="{nonce}">{STYLE}</style></head>
<body><main><header>ownCalendar</header>{body}</main></body></html>"""
    policy = f"default-src 'none'; style-src 'nonce-{nonce}'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'"
    return content.encode(),policy
