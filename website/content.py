# SPDX-License-Identifier: MPL-2.0
"""One documentation source, stable cross-language section IDs."""
from pathlib import Path
import re
import markdown
from bs4 import BeautifulSoup

ROOT = Path(__file__).resolve().parents[1]
GUIDE = {
    'start':[0,1,2], 'calendar':[28,7,19,22,24], 'migration':[6,3],
    'sources':[20,29,32,34,35,36], 'meetings':[13,27,31], 'sync':[25],
    'booking':[4,12,18,30], 'automation':[9,17,26,15,10,14],
    'extensions':[11,23], 'development':[8,21,5,16,33],
}
FILES = {'shortcuts':'automatizacion','privacy':'privacidad','performance':'rendimiento',
         'coverage':'paridad','plan':'TODO'}

def chunks():
    text = (ROOT / 'GUIDE.es.md').read_text()
    text = re.sub(r'(?m)^\[Documentación web\].*$', '', text)
    return re.split(r'(?m)(?=^#{2,3} )', text)

def render(text):
    text = re.sub(r'(?m)^- \[([ x])\] ',lambda m:'- '+('☑ ' if m[1]=='x' else '☐ '),text)
    html = markdown.markdown(text,extensions=['tables','fenced_code','sane_lists'])
    soup = BeautifulSoup(html,'html.parser')
    for el in soup.find_all('table'):
        parent=soup.new_tag('div',attrs={'class':'table-scroll','tabindex':'0'})
        el.wrap(parent)
    for el in soup.find_all('h1'):
        el.name='h2'
    for el in soup.find_all('h3'):
        el.name='h2'
    return soup

def pages():
    parts=chunks()
    assert sorted(n for nums in GUIDE.values() for n in nums)==list(range(len(parts)))
    result={name:render('\n'.join(parts[n] for n in ids)) for name,ids in GUIDE.items()}
    for name,file in FILES.items():
        path=ROOT/'TODO.md' if name=='plan' else ROOT/'docs'/f'{file}.md'
        result[name]=render(path.read_text())
    return result

def strings(soup):
    for node in list(soup.find_all(string=True)):
        if node.parent.name in ('code','pre') or not re.search('[a-zA-ZáéíóúñÁÉÍÓÚ]',node):
            continue
        if re.fullmatch(r'(?:[BF][0-9]+|[0-9,]+ ms|ownCalendar|URL|AppleScript|Raycast|ICS|JSON|SQLite|Zapier)',node.strip()):
            continue
        yield node
