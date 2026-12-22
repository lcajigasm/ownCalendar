# SPDX-License-Identifier: MPL-2.0
"""Optional functional checks with a local Chrome installation."""
from functools import partial
from http.server import SimpleHTTPRequestHandler,ThreadingHTTPServer
import json
import os
import threading
from playwright.sync_api import sync_playwright
from build import OUT, LANGS, ROUTES, href

def check_finder(page):
    page.locator('#search').click()
    page.wait_for_function("document.querySelector('#results a svg') !== null")
    assert page.locator('#results a').evaluate_all("""rows => rows.every(row => {
        const icon = row.querySelector('svg').getBoundingClientRect()
        const text = row.querySelector('span').getBoundingClientRect()
        return text.left - icon.right >= 10 &&
               Math.abs((icon.top + icon.bottom - text.top - text.bottom) / 2) <= 1
    })""")
    page.locator('#query').fill('webcal')
    page.wait_for_selector('#results b')
    assert page.locator('#results').evaluate('el => el.scrollWidth <= el.clientWidth')
    page.keyboard.press('Escape')
    assert not page.locator('#finder').is_visible()

def check_devices(page):
    for key in ('ipad','tv','mac','iphone'):
        page.locator(f'label[for="{key}"]').click()
        assert page.locator('.actions a[class]:visible').count()==1
        assert page.locator(f'.actions .{key}').is_visible()
        assert page.locator('.stage .desktop').is_visible()==(key in ('iphone','mac'))
        if key!='mac':
            preview=page.locator(f'.stage .{key}')
            assert preview.is_visible()
            preview.evaluate('img => img.decode()')
        assert page.evaluate('document.documentElement.scrollWidth <= innerWidth'),key

def check_gallery(page):
    first = page.locator('figure.screenshot a').first
    first.focus()
    page.keyboard.press('Enter')
    viewer = page.locator('#gallery')
    assert viewer.is_visible()
    photo = viewer.locator('img')
    photo.evaluate('img => img.decode()')
    original = photo.get_attribute('src')
    page.keyboard.press('ArrowLeft')
    assert photo.get_attribute('src') != original
    page.locator('#next-photo').click()
    assert photo.get_attribute('src') == original
    page.locator('#photo-zoom').click()
    assert page.locator('#photo-zoom').get_attribute('aria-pressed') == 'true'
    assert viewer.evaluate('el => el.scrollWidth <= el.clientWidth')
    if page.url.endswith('/es/index.html'):
        page.screenshot(path=str(OUT.parent/f"gallery-{page.viewport_size['width']}.png"))
    page.keyboard.press('Escape')
    assert not viewer.is_visible() and first.evaluate('a => a === document.activeElement')

def check_worksheet(page):
    assert page.locator('.log-test').count()==181
    case=page.locator('tr').filter(has=page.locator('code',has_text='W1-B')).locator('button')
    dialog=page.locator('#test-dialog')
    for case_id in ('G8-F','D5-B','A4-F'):
        row=page.locator('tr').filter(has=page.locator('code',has_text=case_id))
        row.locator('button').click(timeout=4000)
        product='BusyCal' if case_id.endswith('-B') else 'Fantastical'
        assert f'{product} · {case_id}' in dialog.locator('#test-heading').inner_text()
        assert row.locator('td').nth(5).inner_text() in dialog.locator('#test-instructions').inner_text()
        page.keyboard.press('Escape')
    for mode in ('online','offline'):
        case.click(timeout=4000)
        assert dialog.locator('[name=network]').input_value()==mode
        dialog.locator('[name=status]').select_option('pass')
        for field,value in [('version','demo'),('plan','test'),('steps','5'),('errors','0'),('outcome','sample / '+mode)]:
            dialog.locator('[name='+field+']').fill(value)
        dialog.locator('button[type=submit]').click()
        assert not dialog.is_visible()
    assert '(2/2)' in case.inner_text()
    with page.expect_download() as downloaded:
        page.locator('#export-runs').click()
    path=downloaded.value.path()
    data=json.loads(path.read_text())
    assert [r['network'] for r in data['records']]==['online','offline']
    assert all(r['steps']==5 and r['errors']==0 and r['product']=='BusyCal' and r['id']=='W1-B' for r in data['records'])
    page.reload()
    page.locator('#run-file').set_input_files(path)
    page.wait_for_function("document.querySelector('#run-count').textContent.includes('2 / 362')",timeout=3000)
    data['records'][1]['steps']=7
    page.locator('#run-file').set_input_files(dict(name='conflict.json',mimeType='application/json',buffer=json.dumps(data).encode()))
    page.wait_for_selector('#run-error',timeout=3000)
    case.click()
    dialog.locator('[name=network]').select_option('offline')
    assert dialog.locator('[name=steps]').input_value()=='5'
    page.keyboard.press('Escape')

class Quiet(SimpleHTTPRequestHandler):
    def log_message(self,*args):
        pass

with ThreadingHTTPServer(('127.0.0.1',0),partial(Quiet,directory=str(OUT))) as server, sync_playwright() as pw:
    worker=threading.Thread(target=server.serve_forever,daemon=True)
    worker.start()
    base=f'http://127.0.0.1:{server.server_port}'
    browser=pw.chromium.launch(channel='chrome',headless=True)
    page=browser.new_page(color_scheme='light')
    errors=[]
    page.on('pageerror',lambda e: errors.append(str(e)))
    for width,height in [(1440,970),(390,844)]:
        page.set_viewport_size(dict(width=width,height=height))
        page.goto(base+'/es/index.html')
        page.screenshot(path=str(OUT.parent/f'home-{width}.png'))
        if width<700:
            page.locator('#menu').click()
            assert page.locator('#sidebar').is_visible()
            page.keyboard.press('Escape')
            assert not page.locator('#sidebar').is_visible()
        for lang in LANGS:
            for name in ROUTES:
                page.goto(f'{base}/{lang}/{href(name)}')
                if name == 'home':
                    check_finder(page)
                    check_devices(page)
                    check_gallery(page)
                if name == 'coverage': check_worksheet(page)
                for img in page.locator('figure.screenshot img').all():
                    img.evaluate("img => { img.loading = 'eager'; return img.decode() }")
                assert page.evaluate('document.documentElement.scrollWidth <= innerWidth'),(width,lang,name)
        page.goto(base+'/es/start.html#part-2')
        page.select_option('#lang','it')
        page.wait_for_url('**/it/start.html#part-2')
        page.keyboard.press('Control+k')
        page.locator('#query').fill('webcal')
        page.wait_for_selector('#results b')
        assert page.locator('#results p').count()>0
        page.keyboard.press('ArrowDown')
        page.keyboard.press('Enter')
        page.wait_for_function('!document.querySelector("dialog").open')
        page.locator('#theme').click()
        assert page.locator('html').get_attribute('data-theme')=='dark'
        page.reload()
        assert page.locator('html').get_attribute('data-theme')=='dark'
        page.locator('#theme').click()
        print('Chrome',width,len(LANGS)*len(ROUTES),'pages OK',flush=True)
    from tempfile import TemporaryDirectory
    from zipfile import ZipFile
    from pathlib import Path
    with TemporaryDirectory() as folder, ZipFile(OUT/'ownCalendar-help.zip') as archive:
        archive.extractall(folder)
        page.context.set_offline(True)
        for lang in LANGS:
            page.goto((Path(folder)/lang/'coverage.html').as_uri())
            check_worksheet(page)
            page.goto((Path(folder)/lang/'index.html').as_uri())
            check_gallery(page)
            page.locator('figure img').first.evaluate('img => { img.loading="eager"; return img.decode() }')
            page.keyboard.press('Control+k')
            page.locator('#query').fill('webcal')
            page.wait_for_selector('#results b',timeout=4000)
        print('Offline search and screenshots OK',flush=True)
    assert not errors,errors
    browser.close()
    server.shutdown()
