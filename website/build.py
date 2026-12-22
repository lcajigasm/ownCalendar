# SPDX-License-Identifier: MPL-2.0
"""Generate self-contained GitHub Pages documentation in all supported languages."""
from bs4 import BeautifulSoup
from copy import deepcopy
from html import escape
from pathlib import Path
import json
import plistlib
import re
import markdown
import shutil
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED
from content import ROOT, FILES, pages, strings
from labels import GROUPS, LANGS, labels
from icons import icon

VERSION = plistlib.loads((ROOT / 'Info.plist').read_bytes())['CFBundleShortVersionString']
HERE = Path(__file__).parent
OUT = ROOT / '.build' / 'site'
REPO = 'https://github.com/lcajigasm/ownCalendar'
ROUTES = ['home'] + [name for section in GROUPS.values() for name in section]
LINKS = {'GUIDE.es.md':'start.html', 'ownCalendar.xcodeproj':REPO+'/tree/main/ownCalendar.xcodeproj',
         '../GUIDE.es.md#entrada-de-correos-reenviados':'automation.html#part-4',
         'GUIDE.es.md#Migración-desde-Calendario-BusyCal-o-Fantastical':'migration.html#part-1',
         'TODO.md':'plan.html', **{'docs/'+file+'.md':name+'.html' for name,file in FILES.items()}}
def href(route):
    return 'index.html' if route == 'home' else route+'.html'

def translate(soup,lang,dictionary):
    for anchor in soup.select('a[href]'):
        address = anchor['href']
        if not address.startswith('https://'):
            anchor['href'] = LINKS[address]
    for node in list(strings(soup)):
        source = str(node)
        key = source.strip()
        translation_key = key
        if key.startswith(('☑','☐')) and key not in dictionary:
            translation_key = ('☐' if key.startswith('☑') else '☑') + key[1:]
        rendered = dictionary[translation_key] if lang != 'es' else key
        if key.startswith(('☑','☐')):
            rendered = key[0]+' '+rendered.lstrip('☐☑ ').strip()
        if not rendered.strip():
            raise ValueError(f'{lang} empty translation for {key}')
        node.replace_with(source.replace(key,rendered))
    for entry in soup.select('li'):
        if entry.get_text().startswith(('☑','☐')):
            entry['class']='task done' if entry.get_text().startswith('☑') else 'task'
    for i,heading in enumerate(soup.select('h2'),1):
        heading['id']=f'part-{i}'
    return soup

def nav(name,t):
    def link(key):
        current = ' aria-current="page"' if key == name else ''
        return f'<a href="{href(key)}"{current}>{icon(key)}<span>{t[key]}</span></a>'
    return link('home')+''.join(f'<h3>{t[g]}</h3>'+''.join(map(link,items)) for g,items in GROUPS.items())

def screenshot(key,t):
    src = f"../images/{key}.png"
    caption = escape(t['shot_'+key])
    return f"""<figure class="screenshot"><a href="{src}"><img loading="lazy" src="{src}" alt="{caption}">
      <span>{caption} · {t['shot_enlarge']}</span></a></figure>"""

def welcome(t,lang):
    devices = [('iphone','iPhone'), ('ipad','iPad'), ('tv','Apple TV'), ('mac','Mac')]
    choices = ''.join(f'<input type="radio" name="device" id="{key}" {"checked" if key=="iphone" else ""}>'
                      f'<label for="{key}">{name}</label>' for key,name in devices)
    badges = ''.join(f'<a class="{key}" href="https://apps.apple.com/app/id6848560723?platform={key}">'
                     f'<img src="../assets/app-store/{lang}.svg" height="44" alt="{t["store"]} · {name}"></a>'
                     for key,name in devices if key!='mac')
    cards = ''.join(f"""<a class="card {key}" href="{href(key)}">
        <span class="icon">{icon(key)}</span><div><h3>{t[key]} {icon('arrow')}</h3>
        <p>{t[key+'Desc']}</p></div></a>""" for key in ['start','calendar','migration','sync','shortcuts','privacy'])
    previews = ''.join(f'<img class="{key}" src="../images/{key}.png" alt="ownCalendar · {name}" loading="lazy">'
                       for key,name in devices if key!='mac')
    views = ''.join(f'<div><h3>{t[title]}</h3>{screenshot(key,t)}</div>'
                    for key,title in [('day','focus'), ('month','overview'), ('tasks','todo')])
    return f"""<section class="hero"><div>
      <a class="version" href="{REPO}/releases/latest"><i></i>ownCalendar · Mac v{VERSION} {icon('arrow')}</a>
      <h1>{t['headline']} <em>{t['accent']}</em></h1>
      <div class="summary"><p class="lead">{t['lead']}</p><p class="tvLead">{t['tvLead']}</p></div>
      <fieldset class="devices">
        <legend>{t['device']}</legend>
        {choices}
        <div class="actions">
          {badges}
          <a class="mac primary" href="{REPO}/releases/latest">Mac · DMG {icon('arrow')}</a>
          <a href="start.html">{t['begin']}</a>
        </div>
      </fieldset></div>
      <div class="stage">
        <a class="desktop" href="../images/week-light.png"><img src="../images/week-light.png" alt="{t['shot_week-light']}"></a>
        {previews}
      </div></section>
      <section class="tour"><h2>{t['views']}</h2><div class="views">{views}</div></section>
      <section id="guide"><h2>{t['explore']}</h2><p>{t['intro']}</p><div class="cards">{cards}</div></section>"""

def worksheet(t):
    return f"""
    <section id="worksheet" hidden>
      <h3>{t['worksheet']}</h3>
      <p>{t['localLog']}</p>
      <div class="record-bar">
        <output id="run-count" data-label="{t['completedRuns']}"></output>
        <button id="export-runs" disabled>{t['exportLog']}</button>
        <button id="import-runs">{t['importLog']}</button>
        <input hidden type="file" id="run-file" accept=".json">
      </div>
      <p id="run-error" role="alert" hidden>{t['invalidLog']}</p>
      <dialog id="test-dialog" aria-labelledby="test-heading" data-record="{t['record']}">
        <form id="test-form" autocomplete="off">
          <h3 id="test-heading"></h3>
          <div class="test-wide" id="test-instructions"></div>
          <label>{t['connection']}<select name="network"><option value="online">{t['onlineRun']}</option><option value="offline">{t['offlineRun']}</option></select></label>
          <label>{t['runState']}<select name="status" required><option value="">—</option><option value="pass">{t['passRun']}</option><option value="fail">{t['failRun']}</option><option value="blocked">{t['blockedRun']}</option></select></label>
          <label>{t['testVersion']}<input name="version" required maxlength="80" pattern=".*\\S.*"></label>
          <label>{t['testPlan']}<input name="plan" required maxlength="80" pattern=".*\\S.*"></label>
          <label>{t['stepCount']}<input name="steps" type="number" min="0" max="99999" required></label>
          <label>{t['errorCount']}<input name="errors" type="number" min="0" max="99999" required></label>
          <label class="test-wide">{t['observed']}<textarea name="outcome" required maxlength="1000"></textarea></label>
          <label class="test-wide">{t['issueRef']}<input name="issue" maxlength="200"></label>
          <button type="button" id="cancel-test">{t['close']}</button>
          <button type="submit">{t['saveRun']}</button>
        </form>
      </dialog>
    </section>
    <script defer src="../assets/worksheet.js"></script>"""

def chapter(name,t,soup,search):
    for image in soup.select('p > img'):
        key = Path(image['src']).stem
        image.parent.replace_with(BeautifulSoup(screenshot(key,t),'html.parser').figure)
    if name=='coverage':
        chapters, _, _, *groups = soup.select('table')
        for table in [chapters, *groups]:
            table['class']='recordable'
        chapters.parent.insert_before(BeautifulSoup(worksheet(t),'html.parser'))
    position=ROUTES.index(name)
    section=next(k for k in GROUPS if name in GROUPS[k])
    toc=''
    for heading in soup.select('h2'):
        title=heading.get_text(strip=True)
        body=[]
        for sibling in heading.next_siblings:
            if sibling.name=='h2':
                break
            if sibling.name:
                body.append(sibling.get_text(' ',strip=True))
        target='#'+heading['id']
        search.append([href(name)+target,t[name],title,' '.join(body)])
        toc+=f'<a href="{target}">{escape(title)}</a>'
    links=''
    for direction,n in [('prev',position-1),('next',position+1)]:
        if n<len(ROUTES):
            k=ROUTES[n]
            links+=f'<a href="{href(k)}"><small>{t[direction]}</small>{t[k]}</a>'
    aside=f'<aside><b>{t["onpage"]}</b>{toc}</aside>' if len(soup.select("h2"))>1 else ''
    return f"""<div class="reading"><article>
        <div class="crumb"><a href="index.html">{t['home']}</a> / {t[section]}</div>
        <h1>{t[name]}</h1>{soup}
        <nav class="pager">{links}</nav></article>{aside}</div>"""

SITE = 'https://lcajigasm.github.io/ownCalendar/'
PUBLIC = {
    'support': ('Soporte', 'Ayuda para usar ownCalendar en Mac, iPhone, iPad y Apple TV y contactar con el desarrollador.'),
    'privacy': ('Política de privacidad', 'Cómo guarda ownCalendar tus datos, qué permisos solicita y cuándo se conecta a servicios externos.'),
}

def page_url(lang,name):
    return SITE+lang+'/'+('' if name=='home' else href(name))

def metadata(url,title,description,lang,name=None):
    image=SITE+'images/week-light.png'
    data={'@context':'https://schema.org', '@type':'TechArticle' if name and name!='home' else 'WebPage',
          'url':url, 'name':title, 'headline':title, 'description':description, 'inLanguage':lang}
    if name=='home':
        data['mainEntity']={'@type':'SoftwareApplication', 'name':'ownCalendar',
            'applicationCategory':'ProductivityApplication', 'url':url, 'screenshot':image,
            'operatingSystem':['macOS','iOS','iPadOS','tvOS'],
            'downloadUrl':['https://apps.apple.com/app/id6848560723',REPO+'/releases/latest']}
    schema=json.dumps(data,ensure_ascii=False).replace('<',r'\u003c')
    title,description=escape(title),escape(description)
    tags=f"""<title>{title}</title>
<meta name="description" content="{description}">
<link rel="canonical" href="{url}">
<link rel="sitemap" type="application/xml" href="{SITE}sitemap.xml">
<link rel="alternate" type="text/plain" href="{SITE}llms.txt" title="ownCalendar documentation index">
<meta property="og:site_name" content="ownCalendar">
<meta property="og:type" content="website">
<meta property="og:title" content="{title}">
<meta property="og:description" content="{description}">
<meta property="og:url" content="{url}">
<meta property="og:image" content="{image}">
<meta name="twitter:card" content="summary_large_image">
<script type="application/ld+json">{schema}</script>"""
    if name:
        for code in [*LANGS,'x-default']:
            target=page_url('es' if code=='x-default' else code,name)
            tags+=f'\n<link rel="alternate" hreflang="{code}" href="{target}">'
    return tags

def indexes():
    urls=[SITE+slug+'.html' for slug in PUBLIC]
    lines=['# ownCalendar','',
           '> A calendar for Mac, iPhone and iPad. Apple TV displays a read-only family ICS feed. '
           'Local events stay on the device. Use a shared calendar account to sync events.',
           '', '## Downloads and support','',
           '- [iPhone, iPad and Apple TV](https://apps.apple.com/app/id6848560723)',
           f'- [Mac release]({REPO}/releases/latest): Universal DMG for macOS 14 or later.',
           f'- [Support]({SITE}support.html)', f'- [Privacy policy]({SITE}privacy.html)',
           f'- [Source code]({REPO})', f'- [Mac guide in Markdown]({SITE}guide.es.md)']
    def guide_link(match):
        path=match.group(1)
        if path.startswith('docs/images/'):
            url=SITE+path.removeprefix('docs/')
        else:
            assert (ROOT/path).exists(),path
            kind='tree' if (ROOT/path).is_dir() else 'blob'
            url=f'{REPO}/{kind}/main/{path}'
        return f']({url})'
    guide=re.sub(r'\]\((?![a-z]+:|#)([^)]+)\)',guide_link,(ROOT/'GUIDE.es.md').read_text())
    (OUT/'guide.es.md').write_text(guide)
    for lang,label in LANGS.items():
        t=labels(lang)
        lines.extend(['',f'## {label}',''])
        for name in ROUTES:
            url=page_url(lang,name)
            urls.append(url)
            lines.append(f"- [{t[name]}]({url}): {t['lead'] if name=='home' else t[name+'Desc']}")
        lines.append(f'- [JSON]({SITE}{lang}/search.json): Section links, chapter titles, headings and text.')
    (OUT/'llms.txt').write_text('\n'.join(lines)+'\n')
    entries=''.join(f'  <url><loc>{escape(url)}</loc></url>\n' for url in urls)
    (OUT/'sitemap.xml').write_text('<?xml version="1.0" encoding="UTF-8"?>\n'
        '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'+entries+'</urlset>\n')


def frame(lang,name,t,body,gallery):
    options=''.join(f'<option value="{code}" lang="{code}"{" selected" if code==lang else ""}>{value}</option>'
                    for code,value in LANGS.items())
    title='ownCalendar · '+t['product'] if name=='home' else t[name]+' · ownCalendar'
    description=t['lead'] if name=='home' else t[name+'Desc']
    return f"""<!doctype html><html lang="{lang}"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
{metadata(page_url(lang,name),title,description,lang,name)}
<link rel="icon" href="../assets/logo.svg"><link rel="stylesheet" href="../assets/site.css">
<script src="../assets/site.js" defer></script></head>
<body class="{'home' if name=='home' else 'chapter'}" data-copy="{t['copy']}" data-copied="{t['copied']}">
<a href="#main" class="skip">{t['skip']}</a>
<header><div class="bar">
<button class="mini" id="menu" aria-label="{t['menu']}" aria-controls="sidebar" aria-expanded="false">{icon('menu')}</button>
<a class="brand" href="index.html"><img src="../assets/logo.svg" width="32" height="32" alt="">ownCalendar</a>
<a class="brandtag" href="start.html">{t['docs']}</a>
<button id="search" aria-label="{t['search']}">{icon('search')}<span>{t['search']}</span><kbd>⌘ K</kbd></button>
<div class="tools"><label>{icon('locale')}<select id="lang" aria-label="{t['language']}">{options}</select>{icon('down')}</label>
<button class="mini" id="theme" aria-label="{t['theme']}">{icon('theme')}</button>
<a class="mini" href="{REPO}" aria-label="{t['source']}">{icon('github')}</a></div>
</div></header>
<div class="layout"><nav id="sidebar" aria-label="{t['docs']}">{nav(name,t)}</nav>
<main id="main">{body}
<footer><span>ownCalendar {VERSION} · <a href="{REPO}/releases/latest">{t['note']}</a></span><a href="../es/{href(name)}" lang="{lang}">{t['translated']}</a>
<a download href="../ownCalendar-help.zip">{t["offline"]} (ZIP)</a>
<a href="../LICENSE.txt">MPL-2.0</a><a href="../NOTICE.txt">{t['rights']}</a>
<a lang="es" href="../support.html">Soporte</a><a lang="es" href="../privacy.html">Privacidad</a>
<a href="{REPO}">GitHub {icon('out')}</a></footer>
</main></div>
<dialog id="finder" aria-label="{t['search']}"><form method="dialog">{icon('search')}
<input type="search" id="query" aria-label="{t['search']}" placeholder="{t['search']}" autocomplete="off">
<button class="mini" aria-label="{t['close']}">{icon('close')}</button></form>
<div id="results" data-empty="{t['empty']}"></div></dialog>
<dialog id="gallery" aria-label="{t['gallery']}">
<div class="photo-controls">
<button id="back-photo" aria-label="{t['prev']}">←</button>
<span id="photo-count"></span>
<button id="next-photo" aria-label="{t['next']}">→</button>
<button id="photo-zoom" aria-pressed="false">{t['actual_size']}</button>
<button id="close-photo" aria-label="{t['close']}">{icon('close')}</button>
</div>
<div class="photo-area" tabindex="0"></div>
<div id="photo-caption" aria-live="polite"></div>
</dialog>
<script type="application/json" id="photos">{gallery}</script>
</body></html>"""

def build():
    OUT.mkdir(parents=True, exist_ok=True)
    # Keep Search Console ownership verification at the root of the Pages site.
    shutil.copyfile(HERE/'googled184a081cbdc3335.html', OUT/'googled184a081cbdc3335.html')
    shutil.copytree(ROOT/'docs/images',OUT/'images',dirs_exist_ok=True)
    for device in ('iphone','ipad','tv'):
        shutil.copyfile(ROOT/'AppStore'/'es'/device/'agenda.png', OUT/'images'/f'{device}.png')
    for name in ('LICENSE', 'NOTICE.txt'):
        shutil.copyfile(ROOT/name, OUT/('LICENSE.txt' if name == 'LICENSE' else name))
    for slug,(title,description) in PUBLIC.items():
        body = markdown.markdown((HERE/f'{slug}.md').read_text())
        (OUT/f'{slug}.html').write_text(f"""<!doctype html>
<html lang="es"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
{metadata(SITE+slug+'.html',title+' · ownCalendar',description,'es')}
<style>body{{font:1.1rem/1.6 system-ui;color:#242737;max-width:68ch;margin:3rem auto;padding:0 6%}}
h1,h2{{line-height:1.2}}a{{color:#1656a1}}li{{margin-bottom:.8rem}}</style>
<main><a href="es/index.html"><img src="assets/logo.svg" width="48" alt="ownCalendar"></a>{body}</main></html>""")
    source=pages()
    assert set(ROUTES[1:])==set(source)
    shutil.copytree(HERE/'assets',OUT/'assets',dirs_exist_ok=True)
    (OUT/'.nojekyll').touch()
    (OUT/'index.html').write_text('<!doctype html><html lang="es"><meta charset="utf-8"><title>ownCalendar</title><link rel="canonical" href="'+SITE+'es/"><meta http-equiv="refresh" content="0;url=es/index.html"><a href="es/index.html">ownCalendar</a></html>')
    for lang in LANGS:
        t=labels(lang)
        dest=OUT/lang
        dest.mkdir(exist_ok=True)
        d={} if lang=='es' else json.loads((HERE/'i18n'/f'{lang}.json').read_text())
        shots = {}
        for route in ROUTES[1:]:
            for image in source[route].select('p > img'):
                shots.setdefault(Path(image['src']).stem, (route, len(image.find_all_previous('h2'))))
        assert set(shots) == {path.stem for path in (ROOT/'docs/images').glob('*.png')}
        gallery = json.dumps([[f'../images/{key}.png', t['shot_'+key], href(route)+f'#part-{part}', t[route]]
                              for key, (route,part) in shots.items()], ensure_ascii=False).replace('<',r'\u003c')
        search=[]
        for name in ROUTES:
            body=welcome(t,lang) if name=='home' else chapter(name,t,translate(deepcopy(source[name]),lang,d),search)
            (dest/href(name)).write_text(frame(lang,name,t,body,gallery))
        (dest/'search.json').write_text(json.dumps(search,ensure_ascii=False))
        print(lang,len(ROUTES),'pages',len(search),'sections')

    indexes()

    # Use stable metadata so local and deployed archives can be compared.
    archive = OUT/'ownCalendar-help.zip'
    with ZipFile(archive,'w') as bundle:
        for path in sorted(OUT.rglob('*')):
            if not path.is_file():
                continue
            if path.suffix not in {'.png','.svg','.css','.js','.html','.json'} and path.name not in {'NOTICE.txt','LICENSE.txt'}:
                continue
            data = path.read_bytes()
            if path.name == 'search.json':
                # Browsers restrict fetch() for file URLs. Load the local index as a classic script.
                data = b'window.offlineIndex = ' + data + b';'
                path = path.with_suffix('.js')
            elif path.suffix == '.html':
                data = data.replace(b'<script src="../assets/site.js"',
                                    b'<script src="search.js"></script><script src="../assets/site.js"')
                data = data.replace(b'<a download href="../ownCalendar-help.zip">',b'<a href="../index.html">')
                data = data.replace(b' (ZIP)</a>',b'</a>')
            entry = ZipInfo(path.relative_to(OUT).as_posix())
            bundle.writestr(entry,data,compress_type=ZIP_DEFLATED)

if __name__=='__main__':
    build()
