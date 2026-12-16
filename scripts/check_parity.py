"""Find changes in the public Mac manuals for human review, without publishing third-party text."""
from argparse import ArgumentParser
from concurrent.futures import ThreadPoolExecutor
from hashlib import sha256
import json
from pathlib import Path
import re
import time
from urllib.parse import urljoin, urlsplit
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
    return sha256(content.encode()).hexdigest()


def inspect(prefix):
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
                result[link] = fingerprint(fetch(link))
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
    args = parser.parse_args()
    if args.offline:
        current = json.loads(BASELINE.read_text())
    else:
        with ThreadPoolExecutor(2) as pool:
            current = dict(zip(INDEX,pool.map(inspect,INDEX)))
    if args.record:
        BASELINE.write_text(json.dumps(current,indent=2)+"\n")
    expected = json.loads(BASELINE.read_text())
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
    print(len(entries),"manual references verified")
