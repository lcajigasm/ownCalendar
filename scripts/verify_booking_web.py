# SPDX-License-Identifier: MPL-2.0
"""Exercise the actual booking form with keyboard navigation on a loopback server."""
import argparse
from pathlib import Path
import sys
import tempfile
import threading
import time
from playwright.sync_api import sync_playwright, expect

sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"Services"))
from booking import Book, ThreadingHTTPServer, handler


def check(page, base, book, kind, screenshot):
    start = (int(time.time())//86400+7)*86400+9*3600
    if page.viewport_size["width"] == 320:
        start += 86400
    slots = [[start,start+1800]]
    if kind != "rsvp":
        slots.append([start+3600,start+5400])
    token,admin = book.create(kind,"Revisión de diseño",2,slots,start,
                               profile={"zone":"Europe/Madrid","host":"Estudio","description":"Sesión de 30 minutos"})
    response = page.goto(base+token)
    assert response.status == 200 and "style-src 'nonce-" in response.headers["content-security-policy"]
    assert page.evaluate('document.documentElement.scrollWidth <= innerWidth')
    expect(page.get_by_role("heading",name="Revisión de diseño")).to_be_visible()
    page.keyboard.press("Tab")
    expect(page.get_by_role("combobox",name="Zona horaria")).to_be_focused()
    assert page.evaluate("getComputedStyle(document.activeElement).outlineStyle") != "none"
    page.keyboard.press("Tab")
    page.keyboard.press("Tab")
    expect(page.get_by_role("textbox",name="Nombre")).to_be_focused()
    page.keyboard.type("Alba")
    if screenshot:
        page.screenshot(path=screenshot,full_page=True)
    for _ in range(10):
        page.keyboard.press("Tab")
        if page.evaluate("document.activeElement.name") == "slot":
            break
    role = "checkbox" if kind == "poll" else "radio"
    choice = page.get_by_role(role).first
    expect(choice).to_be_focused()
    if not choice.is_checked():
        page.keyboard.press("Space")
    for _ in range(3):
        page.keyboard.press("Tab")
        if page.evaluate("document.activeElement.tagName") == "BUTTON":
            break
    expect(page.get_by_role("button",name="Guardar respuesta")).to_be_focused()
    page.keyboard.press("Enter")
    expect(page.get_by_role("heading",name="Respuesta guardada")).to_be_visible()
    assert book.export(admin)[0]["name"] == "Alba"
    page.keyboard.press("Tab")
    page.keyboard.press("Enter")
    expect(page.get_by_role("textbox",name="Nombre")).to_have_value("Alba")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--screenshot")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as folder, sync_playwright() as pw:
        book = Book(folder+"/test.sqlite")
        with ThreadingHTTPServer(("127.0.0.1",0),handler(book)) as server:
            thread = threading.Thread(target=server.serve_forever)
            thread.start()
            try:
                browser = pw.chromium.launch(channel="chrome",headless=True)
                for width,colors in [(880,"none"),(320,"active")]:
                    page = browser.new_page(viewport={"width":width,"height":850},forced_colors=colors)
                    for kind in ("booking","poll","rsvp"):
                        check(page,f"http://127.0.0.1:{server.server_port}/",book,kind,
                              args.screenshot if width==880 and kind=="booking" else None)
                        print(width,colors,kind,"OK")
                    page.close()
                browser.close()
            finally:
                server.shutdown()
                thread.join()
