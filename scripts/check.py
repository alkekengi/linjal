"""Part of check.sh: finds missing translations and broken links. Prints every problem, then fails if there was one."""
import json
import re
import sys
from pathlib import Path

problems = []


def compare(name, found, expected):
    problems.extend(f"{name}: missing {key!r}" for key in sorted(expected - found))
    problems.extend(f"{name}: not used {key!r}" for key in sorted(found - expected))


# The app: every language has every text, with the same %@ and %d in it.
STRING = r'"((?:[^"\\]|\\.)*)"'
apps = {}
for path in sorted(Path("Translations").glob("*.lproj/Localizable.strings")):
    source = re.sub(r"/\*.*?\*/", "", path.read_text(encoding="utf-8"), flags=re.S)
    apps[path] = dict(re.findall(rf"^\s*{STRING}\s*=\s*{STRING}\s*;", source, re.M))
    for line in source.splitlines():
        if line.strip() and not line.strip().startswith("//") and not re.fullmatch(rf"\s*{STRING}\s*=\s*{STRING}\s*;\s*", line):
            problems.append(f"{path}: cannot read {line.strip()!r}")
english = apps[Path("Translations/en.lproj/Localizable.strings")]
for path, texts in apps.items():
    compare(path, set(texts), set(english))
    for key, text in texts.items():
        if sorted(re.findall(r"%(?:\d+\$)?([@df])", key)) != sorted(re.findall(r"%(?:\d+\$)?([@df])", text)):
            problems.append(f"{path}: different % in {key!r}")
for path in sorted(Path("LinjalApp").glob("*.swift")):
    for key in re.findall(rf"\bL\({STRING}", path.read_text(encoding="utf-8")):
        if key not in english:
            problems.append(f"{path}: {key!r} is not in Translations")

# The website: every language has the texts that the page asks for, and a link in the page.
page = Path("site/index.html").read_text(encoding="utf-8")
names = set(re.findall(r'data-(?:text|done-text|label)="(\w+)"', page))
languages = set(re.search(r"OTHERS = \[(.*?)\]", Path("site/language.js").read_text(encoding="utf-8"))[1].replace('"', "").split(", "))
compare("site/text", {path.stem for path in Path("site/text").glob("*.json")}, languages)
compare("The languages in site/index.html", set(re.findall(r'href="\?lang=(\w+)"', page)) - {"en"}, languages)
for path in sorted(Path("site/text").glob("*.json")):
    texts = json.loads(path.read_text(encoding="utf-8"))
    compare(path, set(texts), names)
    for name in ("by_hand", "license"):
        if len(re.findall(r"<a>.+?</a>", texts.get(name, ""))) != 1:
            problems.append(f"{path}: {name!r} needs one <a>link</a>")

# The guides: links to files and headings of this repository.
def headings(path):
    titles = re.findall(r"^#+ (.+)$", path.read_text(encoding="utf-8"), re.M)
    return {re.sub(r"[^\w\- ]", "", title.lower()).replace(" ", "-") for title in titles}


pages = [(path, re.findall(r'\]\(([^)\s]+)\)|(?:src|href)="([^"]+)"', path.read_text(encoding="utf-8")))
         for path in [*Path(".").glob("*.md"), Path("scripts/README.md")]]
pages.append((Path("site/index.html"), re.findall(r'(?:src|href)="([^"]+)"()', page)))
for path, links in pages:
    for link in (a or b for a, b in links):
        if re.match(r"\w+:|\?", link):
            continue
        file, _, heading = link.partition("#")
        target = path.parent / file if file else path
        if not target.exists():
            problems.append(f"{path}: broken link {link}")
        elif heading and target.suffix == ".md" and heading not in headings(target):
            problems.append(f"{path}: no heading for {link}")
        elif heading and target.suffix == ".html" and f'id="{heading}"' not in target.read_text(encoding="utf-8"):
            problems.append(f"{path}: no place for {link}")

print("\n".join(problems) or f"{len(apps)} languages in the app, {len(languages) + 1} on the website, {len(pages)} pages with good links.")
sys.exit(bool(problems))
