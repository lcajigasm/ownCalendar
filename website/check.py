# SPDX-License-Identifier: MPL-2.0
from urllib.parse import urlsplit
from bs4 import BeautifulSoup
from zipfile import ZipFile
import json
import re
from xml.etree import ElementTree
import markdown
from build import SITE, VERSION, OUT, ROUTES, LANGS, href
from content import ROOT, pages

for document in ROOT.glob('*.md'):
    rendered = BeautifulSoup(markdown.markdown(document.read_text(), extensions=['tables', 'fenced_code']), 'html.parser')
    for anchor in rendered.select('a[href]'):
        url = urlsplit(anchor['href'])
        if not url.scheme and url.path:
            assert (ROOT / url.path).exists(), (document, url.path)

# The README is consumed on GitHub and is independent of the Pages renderer.
images=ROOT/'docs/images'
for document in [ROOT/'README.md', ROOT/'GUIDE.es.md', ROOT/'TODO.md', *(ROOT/'docs').glob('*.md')]:
    rendered=BeautifulSoup(markdown.markdown(document.read_text(), extensions=['tables']), 'html.parser')
    screenshots=[img for img in rendered.select('img[src]') if not urlsplit(img['src']).scheme]
    assert screenshots,document
    for img in screenshots:
        file=(document.parent/img['src']).resolve()
        assert (file.parent==images or file==ROOT/'website/assets/app-store/en.svg') and file.is_file() and img.get('alt','').strip(), (document,file)

with ZipFile(OUT/'ownCalendar-help.zip') as archive:
    for source_name, public_name in [('LICENSE', 'LICENSE.txt'), ('NOTICE.txt', 'NOTICE.txt')]:
        original = (ROOT/source_name).read_bytes()
        assert (OUT/public_name).read_bytes() == original, public_name
        assert archive.read(public_name) == original, public_name

source=pages()
canonicals=set()
descriptions={lang:set() for lang in LANGS}

def check_metadata(page,url,lang):
    assert page.select_one('link[rel=canonical]')['href']==url,url
    assert page.select_one('meta[property="og:url"]')['content']==url,url
    schema=json.loads(page.select_one('script[type="application/ld+json"]').string)
    assert schema['url']==url and schema['inLanguage']==lang,url
    assert schema['name']==page.title.get_text(),url
    desc=page.select_one('meta[name=description]')['content']
    assert desc and desc==schema['description'] and desc not in descriptions[lang],url
    descriptions[lang].add(desc)
    canonicals.add(url)

anchors={}
links=[]
for lang in LANGS:
    folder=OUT/lang
    search=json.loads((folder/'search.json').read_text())
    for name in ROUTES:
        path=folder/href(name)
        page=BeautifulSoup(path.read_text(),'html.parser')
        assert page.html['lang']==lang and page.find('h1'),path
        suffix='' if name=='home' else href(name)
        check_metadata(page,f'{SITE}{lang}/{suffix}',lang)
        alternates={tag['hreflang']:tag['href'] for tag in page.select('link[hreflang]')}
        expected={code:f'{SITE}{code}/{suffix}' for code in LANGS}
        expected['x-default']=expected['es']
        assert alternates==expected,path
        if name == 'home':
            assert f'v{VERSION}' in page.select_one('.version').get_text(), path
        ids=[t['id'] for t in page.select('[id]')]
        assert len(set(ids))==len(ids),path
        anchors[path]=ids
        for tag in page.select('a[href],link[href],img[src],script[src]'):
            link=tag.get('href',tag.get('src'))
            u=urlsplit(link)
            if u.scheme:
                assert u.scheme=='https',link
                continue
            links.append((path,u))
        assert page.select_one('figure.screenshot a img[alt]'),path
        photos=json.loads(page.select_one('#photos').string)
        paths={row[0] for row in photos}
        assert len(paths)==len(photos) and paths=={'../images/'+p.name for p in (ROOT/'docs/images').glob('*.png')}
        for src,caption,chapter,title in photos:
            target=urlsplit(chapter)
            assert caption.strip() and title.strip() and target.path in {href(k) for k in ROUTES}
            assert src in (folder/target.path).read_text()
            links.append((path,target))
        if name=='home':
            for key in ('iphone','ipad','tv'):
                badge=page.select_one(f'.actions a.{key}')
                assert badge['href']==f'https://apps.apple.com/app/id6848560723?platform={key}',path
                assert badge.img['src']==f'../assets/app-store/{lang}.svg' and badge.img['alt'],path
            assert page.select_one('.actions a.mac')['href'].endswith('/releases/latest'),path
            continue
        def content(s,sel):
            return [x.get_text() for x in s.select(sel)]
        assert content(page.article,'code')==content(source[name],'code'),path
        assert len(page.select('article tr'))==len(source[name].select('tr')),path
        for heading in page.select('article h2'):
            assert any(row[0]==path.name+'#'+heading['id'] for row in search),path
        if name=='coverage':
            chapters, access, fields, *walkthroughs = page.select('article table')
            assert len(walkthroughs)==7 and page.select_one('#test-dialog'),path
            cases={}
            for table in walkthroughs:
                for row in table.select('tbody tr'):
                    cells=row.select('td')
                    assert len(cells)==8 and cells[1].a and cells[6].text.strip()=='—',path
                    case=cells[0].code.text
                    assert case not in cases,path
                    cases[case]=cells[1].a.text
            assert len(cases)==76,path
            for case,product in cases.items():
                assert cases[case[:-1]+'F']=='Fantastical' and cases[case[:-1]+'B']=='BusyCal',case
            assert len(chapters.select('tbody tr')) == 105, path
            def providers(table):
                rows=table.select('tbody tr')
                assert len(rows)==14 and all(len(row.select('td'))==6 for row in rows),path
                return [row.select_one('td').get_text(strip=True) for row in rows]
            assert providers(access)==providers(fields) and len(set(providers(access)))==14,path
        if name=='plan':
            raw=(ROOT/'TODO.md').read_text()
            assert len(page.select('li.task.done'))==raw.count('- [x]'),path
            assert len(page.select('li.task:not(.done)'))==raw.count('- [ ]'),path
for path,u in links:
    target=(path.parent/u.path).resolve() if u.path else path
    assert target.is_relative_to(OUT) and target.is_file(),(path,target)
    if u.fragment:
        assert u.fragment in anchors[target],(path,u)
print(len(anchors),'localized pages,',len(links),'local references verified')

for slug in ('privacy', 'support'):
    document = BeautifulSoup((OUT/f'{slug}.html').read_text(), 'html.parser')
    check_metadata(document,SITE+slug+'.html','es')
    assert document.select_one('h1') and document.select_one('a[href^="mailto:"]')
    for link in document.select('a[href]'):
        address = link['href']
        if not address.startswith(('mailto:', 'https://')):
            assert (OUT/address).is_file(), address

sitemap=ElementTree.parse(OUT/'sitemap.xml')
locations=[node.text for node in sitemap.findall('.//{http://www.sitemaps.org/schemas/sitemap/0.9}loc')]
assert sorted(locations)==sorted(canonicals)
index=(OUT/'llms.txt').read_text()
guide=(OUT/'guide.es.md').read_text()
assert canonicals.issubset(set(re.findall(r'\]\(([^)]+)\)',index)))
for url in re.findall(r'\]\(([^)]+)\)',index+'\n'+guide):
    if url.startswith(SITE):
        target=OUT/url.removeprefix(SITE).split('#')[0]
        assert (target/'index.html' if target.is_dir() else target).is_file(),url
print(len(locations),'canonical URLs, sitemap and documentation index verified')
