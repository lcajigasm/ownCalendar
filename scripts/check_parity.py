# SPDX-License-Identifier: MPL-2.0
"""Find changes in the public Mac manuals for human review, without publishing third-party text."""
from argparse import ArgumentParser
from concurrent.futures import ThreadPoolExecutor
from hashlib import sha256
import csv
import json
from pathlib import Path
import re
import time
from urllib.parse import quote, urljoin, urlsplit
from urllib.request import Request, urlopen

from bs4 import BeautifulSoup

ROOT = Path(__file__).resolve().parents[1]
BASELINE = ROOT/"docs"/"manuals.json"
INDEX = {
    "B": ("https://www.busymac.com/docs/busycal/70585-getting-started-with-busycal-for-mac/",
          ".sidebar-busycal-mac > ul > li > a"),
    "F": ("https://flexibits.com/fantastical/help",'#tocTopics a[href^="/fantastical/help"]'),
}


def fetch(url):
    request = Request(url,headers={"User-Agent":"ownCalendar documentation review (+https://github.com/lcajigasm/ownCalendar)"})
    with urlopen(request,timeout=25) as response:
        if urlsplit(response.geturl()).hostname != urlsplit(url).hostname:
            raise ValueError(f"Unexpected redirect from {url}")
        return BeautifulSoup(response.read(), "html.parser")


def fingerprint(page):
    article = page.select_one("article")
    if not article:
        raise ValueError("Missing article")
    for tag in article.select("script,style,footer,nav,.hash-link,.theme-doc-breadcrumbs"):
        tag.decompose()
    content = " ".join(article.stripped_strings)
    if not content:
        raise ValueError("Empty article")
    return chapter_digest(sha256(content.encode()).hexdigest(), sections(article))


def chapter_digest(text_digest, outline):
    """Include heading hierarchy, order and links even when article text is unchanged."""
    links = [(key, fragment) for key, _, fragment in outline]
    return sha256(json.dumps([text_digest, links], separators=(",", ":")).encode()).hexdigest()


def sections(article):
    """Keep nested headings distinct even if a manual has no fragment links."""
    path = {}
    seen = {}
    for heading in article.select("h2,h3,h4,h5,h6"):
        name = " ".join(heading.stripped_strings)
        if not name:
            continue
        level = int(heading.name[1])
        path = {depth: label for depth,label in path.items() if depth < level}
        path[level] = name
        label = " / ".join(path.values())
        seen[label] = seen.get(label,0) + 1
        identity = sha256(f"{label}:{seen[label]}".encode()).hexdigest()[:12]
        anchor = heading.get("id")
        yield identity, label, "#" + quote(anchor,safe="-._~") if anchor else ""


def spreadsheet(value):
    # The manual is external input. Keep formulas inert when importing into Numbers or Excel.
    return "'" + value if value.lstrip().startswith(("=", "+", "-", "@")) else value


def worksheet(file, outlines, text):
    rows = re.findall(r"^\| \[([BF]\d+)\]\((https://[^)]+)\) \| ([^|]+) \| ([^|]+) \|",text,re.M)
    if {r[1] for r in rows} != set(outlines) or len(rows) != len(outlines):
        raise ValueError("Chapter metadata does not match the reviewed manuals")
    writer = csv.writer(file)
    writer.writerow(["ID","Producto","Versión","Plan","Entorno","Capítulo","Apartado","Enlace",
                     "Red","Pasos","Acciones","Errores","Resultado","Incidencia","Estado"])
    count = 0
    for code,url,surface,chapter in rows:
        product = "BusyCal" if code.startswith("B") else "Fantastical"
        for key,label,fragment in [("", "", ""), *outlines[url]]:
            for network in ("Con red","Sin red"):
                row = [code + ("." + key if key else ""),product,"","",surface,chapter,label,
                       url + fragment,network,"","","","","","Sin probar"]
                writer.writerow(map(spreadsheet,row))
                count += 1
    return count


def inspect(prefix, outlines=None):
    url,selector = INDEX[prefix]
    page = fetch(url)
    links = [urljoin(url,a["href"]) for a in page.select(selector)]
    if not links or len(set(links)) != len(links):
        raise ValueError(f"Unrecognized manual index at {url}")
    result = {}
    for link in links:
        if urlsplit(link).netloc != urlsplit(url).netloc or urlsplit(link).scheme != "https":
            raise ValueError("Unexpected chapter origin")
        time.sleep(0.45)
        for attempt in range(3):
            try:
                chapter = fetch(link)
                result[link] = fingerprint(chapter)
                if outlines is not None:
                    outlines[link] = list(sections(chapter.select_one("article")))
                break
            except (OSError,ValueError):
                if attempt == 2:
                    print("Could not verify",link,flush=True)
                    raise
                time.sleep(3*(attempt+1))
    print(prefix,len(result),"chapters",flush=True)
    return result


def compare(current, baseline):
    changes = []
    for link in sorted(current.keys() | baseline.keys()):
        if current.get(link) != baseline.get(link):
            state = "added" if link not in baseline else "removed" if link not in current else "changed"
            changes.append(f"{state} {link}")
    return changes


def matrix():
    text = (ROOT/"docs"/"paridad.md").read_text()
    entries = re.findall(r"^\| \[([BF]\d+)\]\((https://[^)]+)\)",text,re.M)
    if len(set(entries)) != len(entries) or len(dict(entries)) != len(entries):
        raise ValueError("Duplicate reference")
    return dict(entries)


if __name__ == "__main__":
    parser = ArgumentParser()
    parser.add_argument("--record",action="store_true",help="Save the reviewed baseline locally")
    parser.add_argument("--offline",action="store_true",help="Check the matrix against the recorded baseline")
    parser.add_argument("--worksheet",type=Path,help="Generate a new local CSV of chapter and section trials")
    args = parser.parse_args()
    if args.offline and args.record:
        parser.error("--record requires a live review")
    if args.worksheet and (args.offline or args.record):
        parser.error("--worksheet requires live verification against the existing baseline")
    if args.worksheet and args.worksheet.exists():
        parser.error("Choose a new worksheet path to preserve the existing test log")
    outlines = {p: {} if args.worksheet else None for p in INDEX}
    if args.offline:
        current = json.loads(BASELINE.read_text())
    else:
        with ThreadPoolExecutor(2) as pool:
            current = dict(zip(INDEX,pool.map(inspect,INDEX,outlines.values())))
    expected = current if args.record else json.loads(BASELINE.read_text())
    entries = matrix()
    changed = False
    for prefix in INDEX:
        changes = compare(current[prefix],expected[prefix])
        urls = [url for key,url in entries.items() if key.startswith(prefix)]
        if len(urls) != len(set(urls)) or set(urls) != set(current[prefix]):
            changes.append("Review matrix links for "+prefix)
        if changes:
            print("\n".join(changes))
            changed = True
    if changed:
        raise SystemExit(1)
    if args.record:
        BASELINE.write_text(json.dumps(current,indent=2)+"\n")
    print(len(entries),"manual references verified")
    if args.worksheet:
        args.worksheet.parent.mkdir(parents=True, exist_ok=True)
        with args.worksheet.open("x",encoding="utf-8-sig",newline="") as file:
            count = worksheet(file,{url:items for group in outlines.values() for url,items in group.items()},
                              (ROOT/"docs"/"paridad.md").read_text())
        print(count,"trials in",args.worksheet)
