# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Write, check and show the pages of the website. SITE is the folder with index.html, here website/page.

fonts SITE              fetch the font files from the branch site, because dev doesn't keep them
pages SITE              write tutorial.html, faq.html and privacy.html from the documents of the app
check SITE...           look for dead links, foreign requests, missing parts, heavy files and wrong claims
publish SITE OUT        put the website with all it needs into OUT, the worktree of the branch site
shoot SITE OUT [NAME]   take pictures of a page (index.html) on a wide screen, a laptop and a phone
serve FOLDER [PORT]     show a folder on this Mac only, and print the address

docs/engineering/site.md explains the site and its rules.
"""

import base64
import concurrent.futures
from datetime import datetime, timezone
import gzip
from html import escape
from html.parser import HTMLParser
import http.server
import io
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
from urllib.parse import unquote, urlsplit

ROOT = Path(__file__).resolve().parents[1]
REPOSITORY = "https://github.com/VirtualVFix/CopyFrost"
ADDRESS = "https://virtualvfix.github.io/CopyFrost/"  # until OUT has a CNAME file
BLOB = REPOSITORY + "/blob/main/"

# Pages made from the documents

# The document, the line under the head (search engines show it, too), and the title of the tab, which says what a stranger searches for
PAGES = {
    "tutorial.html": ("docs/release/docs/tutorial.md", "How to open your clipboard history on a Mac, search it, paste without formatting and protect secrets, "
                      "with CopyFrost step by step.", "How to use clipboard history on a Mac: tutorial"),
    "faq.html": ("docs/release/docs/faq.md", "How to see the clipboard history on a Mac, whether a clipboard manager is safe for passwords, "
                 "and what to do when CopyFrost doesn't do what you expect.", "Clipboard manager for Mac: questions and answers"),
    "privacy.html": ("PRIVACY.md", "What CopyFrost keeps on your Mac, what it skips and for how long.", "Privacy policy"),
}
LINKS = {
    "tutorial.md": "tutorial.html", "faq.md": "faq.html", "PRIVACY.md": "privacy.html", "README.md": "index.html",
    "SUPPORT.md": "index.html#help", "building.md": BLOB + "docs/building.md",
    "local-history.md": BLOB + "docs/engineering/local-history.md",
}
KEYS = re.compile(r"[⌃⌥⇧⌘]+(?:Return|Space|[A-Z0-9.↑↓⌫])|(?<![^ (|>*])[⌃⌥⇧⌘⌫↑↓](?=[ ,.)|<*]|$)")


def anchor(text):
    return re.sub(r"[^a-z0-9]+", "-", re.sub(r"<[^>]+>|&\w+;|'", "", text).lower()).strip("-")


def link(target):
    if re.match(r"https?:|mailto:|#", target):
        return target
    name = target.split("/")[-1]
    if name not in LINKS:
        raise SystemExit("No page on the site for the link " + target)
    return LINKS[name]


def label(text):
    # A visitor doesn't know the files behind the pages.
    return text[:-3].capitalize() if text in LINKS else text


def inline(text):
    parts = re.split(r"(`[^`]+`)", text)
    for number, part in enumerate(parts):
        if part.startswith("`"):
            parts[number] = "<code>%s</code>" % escape(part[1:-1])
            continue
        part = escape(part, quote=False)
        part = KEYS.sub(lambda match: "<kbd>%s</kbd>" % match.group(), part)
        part = re.sub(r"\[([^\]]+)\]\(([^)\s]+)\)", lambda match: '<a href="%s">%s</a>' % (link(match[2]), label(match[1])), part)
        parts[number] = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", part)
    return "".join(parts)


def table(lines):
    cells = [[cell.strip() for cell in line.strip().strip("|").split("|")] for line in lines]
    head = "".join('<th scope="col">%s</th>' % inline(cell) for cell in cells[0])
    # A phone shows the cells of a wide table one below the other, so the short ones say what they are.
    tell = ["" if i < 2 else ' data-head="%s"' % escape(cell) for i, cell in enumerate(cells[0])]
    body = "".join("<tr>%s</tr>" % "".join("<td%s>%s</td>" % (tell[i], inline(cell)) for i, cell in enumerate(row)) for row in cells[2:])
    return '<div class="table"><table><thead><tr>%s</tr></thead><tbody>%s</tbody></table></div>' % (head, body)


PICTURE = re.compile(r'!\[([^\]]+)\]\((images/[\w./-]+\.webp)(?: "([^"]+)")?\)')


def size_of(path):
    """Width and height from the head of a WebP file."""
    data = path.read_bytes()[:30]
    number = lambda start, length: int.from_bytes(data[start:start + length], "little")
    kind = data[12:16]
    if data[:4] != b"RIFF" or kind not in (b"VP8X", b"VP8L", b"VP8 "):
        raise SystemExit("Not a WebP picture: " + str(path))
    if kind == b"VP8X":
        return number(24, 3) + 1, number(27, 3) + 1
    if kind == b"VP8L":
        return (number(21, 4) & 0x3FFF) + 1, (number(21, 4) >> 14 & 0x3FFF) + 1
    return number(26, 2) & 0x3FFF, number(28, 2) & 0x3FFF


def figure(match, folder):
    """A picture of a document. On the site it lies in img/ instead of images/."""
    path = folder / match[2]
    if not path.is_file():
        return ""
    caption = "<figcaption>%s</figcaption>" % inline(match[3]) if match[3] else ""
    return '<figure><img src="%s" alt="%s" width="%d" height="%d" loading="lazy">%s</figure>' % (
        match[2].replace("images/", "img/", 1), escape(match[1]), *size_of(path), caption)


def convert(text, folder=ROOT):
    """Turn the Markdown of our own documents into HTML. Return the title, the body and the headings."""
    text = re.sub(r"<!-- dev only >>> -->.*?<!-- <<< dev only -->\n?", "", text, flags=re.S)
    # The links to related documents at the top are the navigation of the site.
    head, rest = text.split("\n## ", 1)
    head = re.sub(r"^(?:\*\*[^*\n]+\*\*:\n\n)?(?:>.*\]\(.*\n)+", "", head, flags=re.M)
    # A question right below a heading is a block of its own.
    text = re.sub(r"^(#{2,3} .+)\n(?=\S)", r"\1\n\n", head + "\n## " + rest, flags=re.M)
    title, body, headings = "", [], []
    for block in re.split(r"\n{2,}", text.strip()):
        lines = block.split("\n")
        first = lines[0]
        if first.startswith("# "):
            title = first[2:]
        elif match := re.match(r"(#{2,3}) (.+)", first):
            level, words = len(match[1]), inline(match[2])
            headings.append((level, anchor(words), words))
            body.append('<h%d id="%s">%s</h%d>' % (level, anchor(words), words, level))
        elif len(lines) == 1 and re.fullmatch(r'\*\*.+[?.]"?\*\*', first):
            # A question of the answers page, or a complaint that needs an answer.
            words = inline(first[2:-2])
            headings.append((3, anchor(words), words))
            body.append('<h3 id="%s">%s</h3>' % (anchor(words), words))
        elif len(lines) == 1 and (match := PICTURE.fullmatch(first)):
            body.append(figure(match, folder))
        else:
            body.append(blocks(lines))
    return title, "\n".join(body), headings


def blocks(lines):
    if lines[0].startswith("|"):
        return table(lines)
    if lines[0].startswith("> "):
        return "<blockquote><p>%s</p></blockquote>" % inline(" ".join(line.lstrip("> ") for line in lines))
    for pattern, tag in ((r"\d+\. ", "ol"), (r"- ", "ul")):
        if re.match(pattern, lines[0]):
            return "<%s>%s</%s>" % (tag, "".join("<li>%s</li>" % inline(re.sub("^" + pattern, "", line)) for line in lines), tag)
    # A list can follow its sentence without an empty line.
    for number, line in enumerate(lines[1:], 1):
        if re.match(r"\d+\. |- |\|", line):
            return blocks(lines[:number]) + blocks(lines[number:])
    return "<p>%s</p>" % inline(" ".join(lines))


def write_pages(site):
    template, missing = (site / "help.template.html").read_text("utf-8"), []
    for name, (source, description, page_title) in PAGES.items():
        text, folder = (ROOT / source).read_text("utf-8"), (ROOT / source).parent
        for _, target, _ in PICTURE.findall(text):
            copy = site / target.replace("images/", "img/", 1)
            if (folder / target).is_file():
                copy.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(folder / target, copy)
            else:
                missing.append(target)
        title, body, headings = convert(text, folder)
        title = title.removeprefix("CopyFrost ").capitalize()
        contents = "".join('<li class="level-%d"><a href="#%s">%s</a></li>' % entry for entry in headings if entry[0] == 2)
        page = template
        for key, value in dict(title=title, page_title=page_title, description=description, name=name.removesuffix(".html"), body=body,
                               contents="<ul>%s</ul>" % contents).items():
            page = page.replace("{{%s}}" % key, value)
        (site / name).write_text(page, "utf-8")
        print("wrote %s, %d sections" % (name, sum(1 for entry in headings if entry[0] == 2)))
    if missing:
        raise SystemExit("These pictures are missing, so the pages don't show them: " + ", ".join(missing))


def fetch_fonts(site):
    """The branch site is the only one that holds font files."""
    git = lambda *arguments: subprocess.run(["git", "-C", str(ROOT), *arguments], capture_output=True)
    for branch in ("origin/site", "site"):
        names = git("ls-tree", "--name-only", branch, "fonts/").stdout.decode().split()
        names = [name for name in names if name.endswith(".woff2")]
        if names:
            break
    else:
        raise SystemExit("The branch site isn't here yet. Run this first: git fetch origin site:refs/remotes/origin/site")
    (site / "fonts").mkdir(exist_ok=True)
    for name in names:
        (site / name).write_bytes(git("show", "%s:%s" % (branch, name)).stdout)
    print("%d fonts from %s" % (len(names), branch))


# Checks

# Hosts a visitor may be sent to. Nothing may be loaded from them.
HOSTS = ("github.com", "apps.apple.com", "docs.github.com", "www.gnu.org", "copyfrost.app", "virtualvfix.github.io", "youtube.com", "www.youtube.com")
PARTS = ("hero", "demo", "why", "features", "privacy", "tutorial", "faq", "help")
WORDS = (
    ("price", r"[$€£]\s?\d|\bpric(?:e|es|ing)\b|\bdiscount|\bfor free\b|\bfree (?:app|download|trial)\b|\bbuy now\b|\bpurchase"),
    ("claim we can't keep", r"\bunhackable|\bmilitary[- ]grade|\bbank[- ](?:level|grade)|\b100 ?%|\bguarantee|\bimpossible\b|\bzero[- ]knowledge"
                            r"|\blooks? like (?:a )?passwords?|\b(?:every|all) (?:of )?(?:your )?(?:passwords?|secrets?)\b|\bnever miss|\bcompletely (?:safe|secure|private)"
                            r"|\bfully encrypted|\beverything is encrypted"),
    ("word from the banned list", r"\b(?:seamless(?:ly)?|effortless(?:ly)?|supercharge|revolution\w*|game[- ]changer|cutting[- ]edge|unleash"
                                  r"|unlock the|elevate|leverag\w+|robust|delve|empower\w*|next[- ]level|blazing\w*|simply\b)"),
    ("dash", "[—–](?!\\d)"),
)
KILOBYTE = 1000
ADDRESSES = ("src", "href", "poster", "srcset", "data-src", "data-srcset", "data-small", "data-large", "data-tall")  # a name with data- loads later, or when it's needed
USUAL_STYLE = "ice"  # the style of USUAL in events.js
LIMITS = {"image": 500, "film": 15000, "code": 160, "dressed": 169, "fonts": 260, "start": 1800}
# The page sends and asks for nothing. The one exception are its own films: opening.js gets each of them whole before it plays.
FILMS = "await fetch(address, { signal: stop.signal })"
# The first that fits the end of the address. opening/ has the parts of the motion behind the first words.
LOOPS = ((r"opening/.*-small", 380), (r"opening/.*-tall", 480), (r"opening/", 1250), (r"-short", 8000))


class Page(HTMLParser):
    VOID = {"area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "source", "track", "wbr"}

    def __init__(self, text):
        super().__init__(convert_charrefs=True)
        self.tags, self.ids, self.words, self.stack = [], set(), [], []
        self.feed(text)

    def handle_starttag(self, tag, attributes):
        attributes = {key: value or "" for key, value in attributes}
        self.tags.append((tag, attributes, self.getpos()[0], [name for name, _ in self.stack]))
        if attributes.get("id"):
            self.ids.add(attributes["id"])
        for key in ("alt", "aria-label", "title", "content"):
            if attributes.get(key) and tag != "link":
                self.words.append((self.getpos()[0], attributes[key]))
        if tag not in self.VOID:
            self.stack.append((tag, attributes))

    def handle_endtag(self, tag):
        while self.stack and any(name == tag for name, _ in self.stack):
            if self.stack.pop()[0] == tag:
                break

    def handle_data(self, data):
        if data.strip() and not any(name in ("script", "style") for name, _ in self.stack):
            self.words.append((self.getpos()[0], data))


def files_of(value):
    """The addresses in a srcset or in a plain attribute."""
    return [part.split()[0] for part in value.split(",") if part.strip()]


def check_site(site):
    found, pages = [], {}
    names = sorted(path for path in site.glob("*.html") if not path.name.endswith(".template.html"))
    for path in names:
        pages[path.resolve()] = Page(path.read_text("utf-8"))
    if site.joinpath("index.html").resolve() not in pages:
        return ["index.html is missing"]
    for path, page in pages.items():
        found += ["%s:%s %s" % (path.name, line, text) for line, text in check_page(site, path, page, pages)]
    used = {part for _, attributes, _, _ in pages[site.joinpath("index.html").resolve()].tags
            for part in attributes.get("data-part", "").split()}
    found += ['index.html has no data-part="%s"' % part for part in PARTS if part not in used]
    styles = "\n".join(path.read_text("utf-8") for path in reachable(site, pages) if path.suffix == ".css")
    styles += "\n".join(path.read_text("utf-8") for path in names)
    for path in reachable(site, pages):
        if path.suffix == ".css":
            found += ["%s leads nowhere: %s" % (path.name, target) for target in addresses_in(path)
                      if not (path.parent / unquote(target)).is_file()]
    if re.search(r"@keyframes|transition:|requestAnimationFrame", styles) and "prefers-reduced-motion" not in styles:
        found.append("motion without a prefers-reduced-motion rule")
    return found + weigh(site, pages)


def check_page(site, path, page, pages):
    tags = page.tags
    one = lambda name: [entry for entry in tags if entry[0] == name]
    if not any(attributes.get("lang") for _, attributes, _, _ in one("html")):
        yield 1, "html without lang"
    if len(one("h1")) != 1:
        yield 1, "%d h1 headings" % len(one("h1"))
    if not any(attributes.get("name") == "description" and attributes.get("content") for _, attributes, _, _ in one("meta")):
        yield 1, "no description"
    if not any(attributes.get("name") == "viewport" for _, attributes, _, _ in one("meta")):
        yield 1, "no viewport"
    level = 0
    for tag, _, line, _ in tags:
        if re.fullmatch("h[1-6]", tag):
            if int(tag[1]) > level + 1:
                yield line, "%s follows h%d" % (tag, level)
            level = int(tag[1])
    for tag, attributes, line, parents in tags:
        for key in ADDRESSES:
            for target in files_of(attributes[key]) if key.endswith("srcset") and attributes.get(key) else [attributes.get(key)]:
                if target:
                    yield from ((line, text) for text in check_target(tag, key, target, path, page, pages))
        if tag == "img" and "alt" not in attributes:
            yield line, "img without alt"
        if tag == "img" and not (attributes.get("width") and attributes.get("height")):
            yield line, "img without width and height"
        if tag == "video":
            if not attributes.get("poster"):
                yield line, "video without a poster"
            if "autoplay" in attributes and not ("muted" in attributes and "playsinline" in attributes):
                yield line, "autoplay needs muted and playsinline"
            # One that's hidden from screen readers has its words beside it.
            if not any(attributes.get(name) for name in ("aria-label", "aria-describedby")) and attributes.get("aria-hidden") != "true":
                yield line, "video without a description"
        if tag in ("iframe", "object", "embed", "form"):
            yield line, tag + " isn't allowed"
        if tag == "script" and attributes.get("type") == "module":
            yield line, "module scripts don't run from a file, use defer"
    for line, text in page.words:
        for name, pattern in WORDS:
            for match in re.finditer(pattern, text, re.I):
                yield line, "%s: %s" % (name, match.group())


def check_target(tag, key, target, path, page, pages):
    parts = urlsplit(target)
    if parts.scheme in ("data", "mailto"):
        return
    if parts.scheme or target.startswith("//"):
        # The page for a wrong address is shown at every address, so it names its own files in full.
        own = path.name == "404.html" and target.startswith(home(path.parent))
        if tag not in ("a",) and not own and not (tag in ("link", "meta") and key == "href"):
            yield "loads %s" % target
        elif parts.hostname not in HOSTS:
            yield "leads to an unknown host: %s" % target
        elif re.search(r"(^|&)(labels|assignees|milestone|projects)=", parts.query):
            yield "labels need rights, GitHub shows visitors a 404: %s" % target
        return
    file = (path.parent / unquote(parts.path)).resolve() if parts.path else path.resolve()
    if file.is_dir():
        file = file / "index.html"
    if not file.is_file():
        yield "leads nowhere: %s" % target
    elif parts.fragment and file.suffix == ".html":
        other = pages.get(file)
        if other and unquote(parts.fragment) not in other.ids:
            yield "no such place: %s" % target


def addresses_in(style):
    """The files a style names, without those that lie in it."""
    return [target for target in re.findall(r"url\([\"']?([^\"')]+)", style.read_text("utf-8")) if not re.match(r"data:|#|https?:|//", target)]


def reachable(site, pages):
    """Local files that the pages, their styles and their scripts name."""
    found = set()
    for path, page in pages.items():
        for _, attributes, _, _ in page.tags:
            for key in ADDRESSES:
                for target in files_of(attributes.get(key, "")):
                    if target.startswith("data:"):
                        break
                    file = (path.parent / unquote(urlsplit(target).path)).resolve()
                    if not urlsplit(target).scheme and file.is_file():
                        found.add(file)
    for path in [path for path in found if path.suffix == ".css"]:
        for target in addresses_in(path):
            file = (path.parent / unquote(target)).resolve()
            if file.is_file():
                found.add(file)
    return found


def travels(name, text):
    """Code without its notes. They stay in the repository, so a visitor on a slow line doesn't load them."""
    if name.endswith(".js"):
        return re.sub(r"^[ \t]*//(?! Copyright| SPDX).*\n", "", text, flags=re.M)
    if name.endswith(".css"):
        return re.sub(r"^[ \t]*/\*(?! Copyright)(?:(?!\*/).)*\*/[ \t]*\n", "", text, flags=re.M | re.S)
    return text


def weigh(site, pages):
    found, files = [], reachable(site, pages)
    size = lambda path: path.stat().st_size / KILOBYTE
    kind = lambda *suffixes: [path for path in files if path.suffix in suffixes]
    for path in kind(".webp", ".png", ".jpg", ".avif", ".svg"):
        if size(path) > LIMITS["image"]:
            found.append("%s has %d KB" % (path.name, size(path)))
    for path in kind(".mp4", ".webm"):
        limit = next((limit for name, limit in LOOPS if re.search(name, "%s/%s" % (path.parent.name, path.name))), LIMITS["film"])
        if size(path) > limit:
            found.append("%s has %d KB, the limit is %d" % (path.name, size(path), limit))
    # Code counts as it travels: for one page, zipped, and without what only another style loads (data-only). A style for some
    # days may weigh a little more, because its scripts come last.
    for path, page in pages.items():
        only = {(site / attributes["data-src"]).resolve(): attributes["data-only"].split() for _, attributes, _, _ in page.tags if attributes.get("data-only")}
        code = {file: len(gzip.compress(travels(file.name, file.read_text("utf-8")).encode())) for file in reachable(site, {path: page}) if file.suffix in (".css", ".js")}
        for style in sorted({USUAL_STYLE, *(name for names in only.values() for name in names)}):
            total, limit = sum(weight for file, weight in code.items() if style in only.get(file, [style])) / KILOBYTE, LIMITS["code" if style == USUAL_STYLE else "dressed"]
            if total > limit:
                found.append("%s loads %d KB of zipped code%s, the limit is %d" % (path.name, total, " in the style %s" % style if only else "", limit))
    if sum(map(size, kind(".woff2"))) > LIMITS["fonts"]:
        found.append("fonts: %d KB together, the limit is %d" % (sum(map(size, kind(".woff2"))), LIMITS["fonts"]))
    if kind(".woff", ".ttf", ".otf"):
        found.append("fonts must be woff2")
    index = pages[site.joinpath("index.html").resolve()]
    early = {(site / unquote(urlsplit(target).path)).resolve() for tag, attributes, _, _ in index.tags
             if attributes.get("loading") != "lazy" and "defer-media" not in attributes.get("class", "")
             for key in ("src", "poster") if tag != "source" for target in files_of(attributes.get(key, ""))}
    total = sum(size(path) for path in {*early, *kind(".css", ".js", ".woff2")} if path.is_file() and path.suffix not in (".mp4", ".webm"))
    if total > LIMITS["start"]:
        found.append("the first view loads %d KB, the limit is %d" % (total, LIMITS["start"]))
    for path in kind(".js", ".css"):
        text = path.read_text("utf-8")
        if path.name == "opening.js":
            text = text.replace(FILMS, "", 1)
        # The seasons a visitor has seen stay in their browser. Nothing else does, and events.js alone reads and writes them.
        for name in ("localStorage", "sessionStorage", "document.cookie", "navigator.clipboard", "sendBeacon", "XMLHttpRequest", "fetch("):
            if name in text and (path.name, name) != ("events.js", "localStorage"):
                found.append("%s uses %s" % (path.name, name.rstrip("(")))
        if re.search(r"url\([\"']?(?:https?:)?//|@import", text):
            found.append("%s loads something from another place" % path.name)
    return found


# The public folder

PUBLIC = (".html", ".css", ".js", ".md")
SHARED = "../shared/"


def link_preview(page, address, name):
    """What a chat or a social network shows for a link to the page."""
    title = re.search(r"<title>(.*?)</title>", page)[1]
    about = re.search(r'<meta name="description" content="([^"]*)">', page)[1]
    lines = ['<link rel="canonical" href="%s">' % (address + ("" if name == "index.html" else name))]
    lines += ['<meta property="og:%s" content="%s">' % entry for entry in (
        ("type", "website"), ("site_name", "CopyFrost"), ("title", title), ("description", about),
        ("url", address + ("" if name == "index.html" else name)), ("image", address + "img/preview.jpg"),
        ("image:width", "1200"), ("image:height", "630"), ("image:alt", "CopyFrost, a clipboard manager for the Mac"))]
    return page.replace("</head>", "\n".join([*lines, '<meta name="twitter:card" content="summary_large_image">', "</head>"]), 1)


def named(path, text):
    """If the pages or scripts name this shared file. Scripts add the folder, the tone and sometimes a number to the name of a window."""
    window = path.stem.removesuffix("-dark")
    return "%s/%s" % (path.parent.name, path.name) in text or (path.parent.name == "app" and window != path.stem and any(
        quote + name + quote in text for quote in "'\"`" for name in {window, re.sub(r"(?<=-)\d+$", "", window)}))


def sitemap(files, out, address, today):
    """The list of the webpages for search engines. A page that is the same as in OUT keeps the date it has there."""
    old = out / "sitemap.xml"
    dates = dict(re.findall("<loc>(.*?)</loc><lastmod>(.*?)</lastmod>", old.read_text("utf-8"))) if old.is_file() else {}
    lines = ['<?xml version="1.0" encoding="UTF-8"?>', '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">']
    for name in ("index.html", *PAGES):
        if name in files:
            page = address + ("" if name == "index.html" else name)
            same = (out / name).is_file() and (out / name).read_bytes() == files[name]
            lines.append("<url><loc>%s</loc><lastmod>%s</lastmod></url>" % (page, dates.get(page, today) if same else today))
    return "\n".join([*lines, "</urlset>", ""]).encode()


def home(out):
    domain = out / "CNAME"
    return "https://%s/" % domain.read_text("utf-8").strip() if domain.is_file() else ADDRESS


def publish(site, out):
    found = check_site(site)
    if found:
        raise SystemExit("Fix these first:\n  " + "\n  ".join(found))
    if not (out / ".git").exists() and out.exists() and any(out.iterdir()):
        raise SystemExit("OUT must be empty or a worktree")
    domain, address = out / "CNAME", home(out)
    files = {".nojekyll": b"", "LICENSE": (ROOT / "LICENSE").read_bytes()}
    if domain.is_file():
        files["CNAME"] = domain.read_bytes()
    sources = [path for path in sorted(site.iterdir()) if path.suffix in PUBLIC and path.name != "help.template.html"]
    words = "\n".join(path.read_text("utf-8") for path in sources)
    for path in sources:
        text = path.read_text("utf-8").replace(SHARED, "media/").replace("{{address}}", address)
        if path.suffix == ".html" and ".template." not in path.name:
            text = link_preview(text, address, path.name)
        files[path.name.replace(".template.", ".")] = travels(path.name, text).encode()
    for folder in ("img", "fonts"):
        for path in sorted((site / folder).rglob("*")):
            if path.is_file() and not path.name.startswith("."):
                files[path.relative_to(site).as_posix()] = path.read_bytes()
    shared = (site / SHARED).resolve()
    for path in sorted(shared.rglob("*")):
        if path.is_file() and named(path, words):
            files["media/" + path.relative_to(shared).as_posix()] = path.read_bytes()
    files["sitemap.xml"] = sitemap(files, out, address, datetime.now(timezone.utc).date().isoformat())
    for path in out.rglob("*"):
        name = path.relative_to(out).as_posix()
        if path.is_file() and name.split("/")[0] != ".git" and name not in files:
            path.unlink()
    for name, data in files.items():
        (out / name).parent.mkdir(parents=True, exist_ok=True)
        (out / name).write_bytes(data)
    found = check_site(out)
    print("%d files, %.1f MB in %s for %s" % (len(files), sum(map(len, files.values())) / 1e6, out, address))
    if not (out / ".git").exists():
        print("This folder is no worktree, so nothing in it goes online.")
    if found:
        raise SystemExit("The public folder has faults:\n  " + "\n  ".join(found))


# Pictures

SIZES = {"wide": (1728, 1000, 1), "laptop": (1280, 760, 1), "phone": (390, 844, 2)}
WATCH = """window.__errors=[];addEventListener('error',e=>__errors.push(e.message||('did not load: '+(e.target.src||e.target.href))),true);
addEventListener('unhandledrejection',e=>__errors.push(String(e.reason)));"""


def shoot(site, out, name="index.html"):
    """One picture of each screenful. The first view is taken three times, because it moves."""
    sys.path.insert(0, str(ROOT / "docs/ui/frost"))
    from refresh import Browser
    out.mkdir(parents=True, exist_ok=True)
    # Browsers start one after the other, because each needs two fixed file numbers for a moment.
    browsers = {size: Browser() for size in SIZES}
    with concurrent.futures.ThreadPoolExecutor() as pool:
        for notes in pool.map(lambda size: shoot_size(browsers[size], size, site, out, name), SIZES):
            print("\n".join(notes))


def shoot_size(browser, size, site, out, name):
    width, height, scale = SIZES[size]
    try:
        browser.call("Page.enable")
        browser.call("Page.addScriptToEvaluateOnNewDocument", source=WATCH)
        browser.call("Emulation.setDeviceMetricsOverride", width=width, height=height, deviceScaleFactor=scale, mobile=size == "phone")
        wait = lambda seconds: browser.run("new Promise(done=>setTimeout(done,%d))" % (seconds * 1000))

        def picture(label):
            data = browser.call("Page.captureScreenshot", format="jpeg", quality=82)["data"]
            (out / ("%s-%s-%s.jpg" % (Path(name).stem, size, label))).write_bytes(base64.b64decode(data))

        # Without a style in its address the page begins with the season of the day, or goes on where the last visit ended.
        browser.call("Page.navigate", url=(site / name).resolve().as_uri() + "?style=" + USUAL_STYLE)
        for moment in (0.6, 2.4, 5):
            wait(moment)
            picture("0-start-%s" % str(moment).replace(".", ""))
        total = browser.run("document.documentElement.scrollHeight")
        step, position, number = int(height * 0.88), 0, 0
        while position + height < total and number < 40:
            position, number = position + step, number + 1
            browser.run("window.scrollTo({top:%d,behavior:'instant'})" % position)
            wait(0.9)
            picture("%02d" % number)
        wide = browser.run("document.documentElement.scrollWidth")
        note = "%s: %d px high, %d screens" % (size, total, number + 1)
        return [note + (", scrolls sideways to %d px" % wide if wide > width else ""),
                *("  " + error for error in browser.run("window.__errors"))]
    finally:
        browser.close()


# Local view

class Handler(http.server.SimpleHTTPRequestHandler):
    """Works like GitHub Pages: text travels zipped, a browser may keep a file and ask if it's still the same, and Safari gets
    the parts of a video that it asks for."""

    def send_head(self):
        match = re.fullmatch(r"bytes=(\d*)-(\d*)", self.headers.get("Range", ""))
        path = Path(self.translate_path(self.path))
        if path.is_dir() and self.path.split("?")[0].endswith("/"):
            path = path / "index.html"
        if path.suffix in (".html", ".css", ".js", ".svg") and path.is_file() and not match \
                and "gzip" in self.headers.get("Accept-Encoding", "") and "If-Modified-Since" not in self.headers:
            data = gzip.compress(path.read_bytes())
            self.send_response(200)
            self.send_header("Content-Type", self.guess_type(str(path)))
            self.send_header("Content-Encoding", "gzip")
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Last-Modified", self.date_time_string(path.stat().st_mtime))
            self.end_headers()
            return io.BytesIO(data)
        if not match or not path.is_file() or match.groups() == ("", ""):
            return super().send_head()
        size = path.stat().st_size
        start = int(match[1]) if match[1] else max(0, size - int(match[2]))
        end = min(int(match[2]) if match[1] and match[2] else size - 1, size - 1)
        if start > end:
            self.send_error(416)
            return None
        file = path.open("rb")
        file.seek(start)
        self.send_response(206)
        self.send_header("Content-Type", self.guess_type(str(path)))
        self.send_header("Content-Range", "bytes %d-%d/%d" % (start, end, size))
        self.send_header("Content-Length", str(end - start + 1))
        self.send_header("Last-Modified", self.date_time_string(path.stat().st_mtime))
        self.end_headers()
        self.left = end - start + 1
        return file

    def copyfile(self, source, output):
        left = getattr(self, "left", None)
        try:
            if left is None:
                return super().copyfile(source, output)
            while left and (data := source.read(min(left, 1 << 16))):
                output.write(data)
                left -= len(data)
        except (BrokenPipeError, ConnectionResetError):
            pass
        finally:
            self.left = None

    def end_headers(self):
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()

    def log_message(self, *arguments):
        pass


def serve(folder, port=8791):
    os.chdir(folder)
    try:
        server = http.server.ThreadingHTTPServer(("127.0.0.1", int(port)), Handler)
    except OSError:
        raise SystemExit("Port %s is taken by another program. Give another one: serve FOLDER 8792" % port)
    print("http://127.0.0.1:%d/ shows %s. Stop it with Control-C." % (server.server_port, folder), flush=True)
    server.serve_forever()


def main(arguments):
    if len(arguments) < 2 or arguments[0] not in ("fonts", "pages", "check", "publish", "shoot", "serve"):
        raise SystemExit(__doc__)
    command, folder = arguments[0], Path(arguments[1]).resolve()
    if command == "fonts":
        fetch_fonts(folder)
    elif command == "pages":
        write_pages(folder)
    elif command == "publish":
        publish(folder, Path(arguments[2]).resolve())
    elif command == "shoot":
        shoot(folder, Path(arguments[2]).resolve(), *arguments[3:4])
    elif command == "serve":
        serve(folder, *arguments[2:3])
    else:
        failed = 0
        for folder in arguments[1:]:
            found = check_site(Path(folder).resolve())
            failed += bool(found)
            print("%s: %s" % (folder, "clean" if not found else "%d findings" % len(found)))
            print("".join("  %s\n" % text for text in found), end="")
        return bool(failed)


if __name__ == "__main__":
    sys.dont_write_bytecode = True
    sys.exit(main(sys.argv[1:]))
