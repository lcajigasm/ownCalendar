from urllib.parse import urlsplit
from bs4 import BeautifulSoup
import json
from build import OUT, ROUTES, LANGS, href
from content import ROOT, pages

source=pages()
anchors={}
links=[]
for lang in LANGS:
    folder=OUT/lang
    search=json.loads((folder/'search.json').read_text())
    for name in ROUTES:
        path=folder/href(name)
        page=BeautifulSoup(path.read_text(),'html.parser')
        assert page.html['lang']==lang and page.find('h1'),path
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
        if name=='home':
            continue
        def content(s,sel):
            return [x.get_text() for x in s.select(sel)]
        assert content(page.article,'code')==content(source[name],'code'),path
        assert len(page.select('article tr'))==len(source[name].select('tr')),path
        for heading in page.select('article h2'):
            assert any(row[0]==path.name+'#'+heading['id'] for row in search),path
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
