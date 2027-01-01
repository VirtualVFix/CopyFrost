# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later
"""python3 -B scripts/test_site.py tests the tool of the website."""

import gzip
import hashlib
import importlib.util
import json
from pathlib import Path
import re
import subprocess
import tempfile
import threading
import unittest
from unittest import mock
import urllib.request
from xml.etree import ElementTree

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("site_tool", ROOT / "scripts/site.py")
site_tool = importlib.util.module_from_spec(spec)
spec.loader.exec_module(site_tool)
spec = importlib.util.spec_from_file_location("commit_hook", ROOT / "scripts/check_commits.py")
commit_hook = importlib.util.module_from_spec(spec)
spec.loader.exec_module(commit_hook)

PARTS = "".join('<section data-part="%s" id="%s"></section>' % (part, part) for part in site_tool.PARTS)
HEAD = '<html lang="en"><head><title>A</title><meta name="description" content="A"><meta name="viewport" content="width=device-width">%s</head>'
PAGE = ROOT / "website/page"
TEMPLATE = HEAD.replace("<title>A<", "<title>{{page_title}} - CopyFrost<") % "" + "<body><h1>{{title}}</h1>{{contents}}{{body}}</body></html>"


class SiteTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.site = Path(folder.name).resolve()
        self.write()

    def write(self, body="", head="", name="index.html"):
        (self.site / name).write_text(HEAD % head + "<body><h1>Copy now</h1>%s%s</body></html>" % (PARTS, body), "utf-8")

    def finds(self, text, body="", head=""):
        self.write(body, head)
        found = site_tool.check_site(self.site)
        self.assertTrue(any(text in entry for entry in found), "%s not in %s" % (text, found))

    def test_a_small_page_is_clean(self):
        self.write('<a href="#faq">Questions</a><a href="https://github.com/VirtualVFix/CopyFrost">Source</a>')
        self.assertEqual(site_tool.check_site(self.site), [])

    def test_links_and_requests(self):
        self.finds("leads nowhere", '<a href="nothing.html">a</a>')
        self.finds("no such place", '<a href="#nothing">a</a>')
        self.finds("loads https", '<img alt="" width="1" height="1" src="https://github.com/a.png">')
        self.finds("loads https", head='<script defer src="https://apps.apple.com/a.js"></script>')
        self.finds("unknown host", '<a href="https://example.org/">a</a>')
        self.finds("labels need rights", '<a href="https://github.com/VirtualVFix/CopyFrost/issues/new?labels=bug">a</a>')
        self.finds("iframe isn't allowed", '<iframe src="index.html"></iframe>')

    def test_words(self):
        for text in ("Only $5", "Our pricing", "Hides all your passwords", "Hides what looks like a password", "It's 100% safe", "A seamless flow", "Copy — paste"):
            self.write("<p>%s</p>" % text)
            self.assertEqual(len(site_tool.check_site(self.site)), 1, text)
        self.write("<p>Hides keys and long random passwords. Keeps 5 to 5,000 items. Hands-free.</p>")
        self.assertEqual(site_tool.check_site(self.site), [])

    def test_pictures_and_films(self):
        (self.site / "a.webp").write_bytes(b"1" * 10)
        (self.site / "opening").mkdir()
        for name, size in (("opening/find.mp4", 1_300_000), ("opening/find-small.mp4", 390_000), ("opening/find-tall.mp4", 470_000), ("tour-short.mp4", 9_000_000),
                           ("a.mp4", 14_000_000), ("b.mp4", 16_000_000)):
            (self.site / name).write_bytes(b"1" * size)
        self.finds("img without alt", '<img src="a.webp" width="1" height="1">')
        self.finds("without width", '<img src="a.webp" alt="">')
        self.finds("autoplay needs", '<video autoplay poster="a.webp" aria-label="A"></video>')
        self.finds("without a description", '<video poster="a.webp"></video>')
        self.write('<video poster="a.webp" aria-hidden="true"></video>')
        self.assertEqual(site_tool.check_site(self.site), [])
        video = '<video poster="a.webp" aria-label="A"><source src="%s"></video>'
        for name, text in (("opening/find.mp4", "find.mp4 has 1300 KB, the limit is 1250"), ("opening/find-small.mp4", "find-small.mp4 has 390 KB, the limit is 380"),
                           ("tour-short.mp4", "tour-short.mp4 has 9000 KB, the limit is 8000"), ("b.mp4", "b.mp4 has 16000 KB, the limit is 15000")):
            self.finds(text, video % name)
        # The page names the three films of a part in data-large, data-small and data-tall.
        self.finds("find.mp4 has 1300 KB", '<i data-large="opening/find.mp4"></i>')
        self.finds("opening/gone-tall.mp4", '<i data-tall="opening/gone-tall.mp4"></i>')
        self.write(video % "a.mp4" + video % "opening/find-tall.mp4")
        self.assertEqual(site_tool.check_site(self.site), [])

    def test_only_the_films_of_the_motion_are_fetched(self):
        page, films = '<script src="%s"></script>', "const answer = await fetch(address, { signal: stop.signal });"
        for name, text, found in (("a.js", films, True), ("opening.js", films, False), ("opening.js", films + "fetch('b')", True), ("opening.js", films * 2, True)):
            (self.site / name).write_text(text)
            self.write(page % name)
            self.assertEqual(site_tool.check_site(self.site), [name + " uses fetch"] if found else [], text)

    def test_only_the_seasons_are_kept_in_the_browser(self):
        page, stored = '<script src="%s"></script>', "localStorage.setItem('copyfrost-seasons', past);"
        for name, text, found in (("a.js", stored, "localStorage"), ("seasons.js", stored, "localStorage"), ("events.js", stored, None),
                                  ("events.js", "sessionStorage.setItem('a', 1);", "sessionStorage"), ("events.js", "document.cookie = 'a=1';", "document.cookie")):
            (self.site / name).write_text(text)
            self.write(page % name)
            self.assertEqual(site_tool.check_site(self.site), ["%s uses %s" % (name, found)] if found else [], (name, text))

    def test_the_privacy_page_says_what_the_website_keeps(self):
        pages = (("PRIVACY.md", (ROOT / "PRIVACY.md").read_text("utf-8"), r"^## The website\n(.*?)^## "),
                 ("privacy.html", (PAGE / "privacy.html").read_text("utf-8"), r'<h2 id="the-website">.*?</h2>(.*?)<h2 '))
        for name, text, section in pages:
            with self.subTest(name):
                part = re.sub("<[^>]+>", "", re.search(section, text, re.M | re.S)[1]).lower()
                self.assertIn("season", part)
                self.assertRegex(part, r"\bbrowser\b")
                self.assertRegex(part, r"stor|kept|keeps|remember|saved")
                self.assertIn("no cookies", part)

    def test_missing_parts_and_motion(self):
        (self.site / "index.html").write_text(HEAD % "" + "<body><h1>A</h1></body></html>")
        self.assertIn('index.html has no data-part="faq"', site_tool.check_site(self.site))
        (self.site / "a.css").write_text("a{transition:color 1s}")
        self.finds("prefers-reduced-motion", head='<link rel="stylesheet" href="a.css">')
        (self.site / "a.css").write_text("@import 'b.css';@media (prefers-reduced-motion:reduce){a{transition:none}}")
        self.finds("from another place", head='<link rel="stylesheet" href="a.css">')

    def test_the_documents_become_pages(self):
        (self.site / "help.template.html").write_text(TEMPLATE)
        site_tool.write_pages(self.site)
        self.assertEqual(site_tool.check_site(self.site), [])
        for name, (source, _, title) in site_tool.PAGES.items():
            page, text = (self.site / name).read_text("utf-8"), (ROOT / source).read_text("utf-8")
            self.assertEqual(page.count("<h2 "), len(re.findall("^## ", text, re.M)), name)
            self.assertIn("<title>%s - CopyFrost</title>" % title, page)
            # Code may show Markdown on purpose.
            words = re.sub("<[^>]+>", "", re.sub("<code>.*?</code>", "", page))
            left = re.search(r"\*\*|\]\(|^\||\{\{", words)
            self.assertIsNone(left, name + ": " + words[max(0, left.start() - 60):left.end() + 60] if left else "")
        questions = len(re.findall(r"^\*\*.+\*\*$", (ROOT / site_tool.PAGES["faq.html"][0]).read_text("utf-8"), re.M))
        answers = (self.site / "faq.html").read_text("utf-8")
        self.assertEqual(answers.count("<h3 "), questions)
        # The tab says what a stranger searches for, the head of the page stays short.
        self.assertIn("<title>Clipboard manager for Mac: questions and answers - CopyFrost</title>", answers)
        self.assertIn("<h1>Questions and answers</h1>", answers)

    def test_a_picture_becomes_a_figure(self):
        images = self.site / "images/tutorial"
        images.mkdir(parents=True)
        (images / "a.webp").write_bytes(b"RIFF\0\0\0\0WEBPVP8X" + bytes(8) + (1439).to_bytes(3, "little") + (1119).to_bytes(3, "little"))
        text = '# A\n\n## B\nLook.\n\n![The "list"](images/tutorial/%s.webp "Press ⌘V")\n\nMore.'
        _, body, _ = site_tool.convert(text % "a", self.site)
        self.assertIn('<figure><img src="img/tutorial/a.webp" alt="The &quot;list&quot;" width="1440" height="1120" loading="lazy">'
                      "<figcaption>Press <kbd>⌘V</kbd></figcaption></figure>\n<p>More.</p>", body)
        self.assertNotIn("figure", site_tool.convert(text % "missing", self.site)[1])

    def test_single_keys_are_key_caps(self):
        self.assertEqual(site_tool.inline("↑ ↓"), "<kbd>↑</kbd> <kbd>↓</kbd>")
        self.assertEqual(site_tool.inline("press **⌫**."), "press <strong><kbd>⌫</kbd></strong>.")
        self.assertEqual(site_tool.inline("press ⌘Space, then ⌘4"), "press <kbd>⌘Space</kbd>, then <kbd>⌘4</kbd>")

    def test_the_code_of_a_page_counts_zipped(self):
        (self.site / "a.js").write_bytes(b"a" * 900_000)
        self.write(head='<script defer src="a.js"></script>')
        self.assertEqual(site_tool.check_site(self.site), [])
        (self.site / "a.js").write_text("".join(hashlib.sha256(b"%d" % number).hexdigest() for number in range(5000)))
        self.finds("zipped code", head='<script defer src="a.js"></script>')

    def test_a_visitor_loads_the_code_of_one_style(self):
        for name in ("snow.js", "ice.js"):  # each has more than half of what a page may load
            (self.site / name).write_text("".join(hashlib.sha256(b"%s %d" % (name.encode(), number)).hexdigest() for number in range(2700)))
        page = '<script type="text/plain" data-for="a" %s data-src="snow.js"></script><script type="text/plain" data-for="a" data-only="ice" data-src="ice.js"></script>'
        for both in ("", 'data-only="ice"'):
            self.finds("zipped code", page % both)
        self.finds("in the style wet", page.replace('data-only="ice"', 'data-only="ice wet"') % 'data-only="snow wet"')
        self.write(page % 'data-only="snow"')
        self.assertEqual(site_tool.check_site(self.site), [])

    def test_notes_in_the_code_stay_here(self):
        # A visitor on a slow line doesn't load the notes, but the owner and the license go along.
        head = "// Copyright (C) 2026 A.\n// SPDX-License-Identifier: GPL-3.0-or-later\n"
        self.assertEqual(site_tool.travels("a.js", head + "// Why.\n  // More.\nrun('//a'); // short\n"), head + "run('//a'); // short\n")
        head = "/* Copyright (C) 2026 A. SPDX-License-Identifier: GPL-3.0-or-later */\n"
        self.assertEqual(site_tool.travels("a.css", head + "/* Why.\n   More. */\na{b:c} /* short */\n  /* One. */ d{e:f}\n"), head + "a{b:c} /* short */\n  /* One. */ d{e:f}\n")
        self.assertEqual(site_tool.travels("a.html", "// Why.\n"), "// Why.\n")
        (self.site / "a.js").write_text("\n".join("// " + hashlib.sha256(b"%d" % number).hexdigest() for number in range(5000)))
        self.write(head='<script defer src="a.js"></script>')
        self.assertEqual(site_tool.check_site(self.site), [])

    def test_a_dead_address_in_a_style(self):
        (self.site / "a.css").write_text("a{background:url(b.webp)}b{mask:url(data:image/svg+xml,a)}")
        self.finds("a.css leads nowhere: b.webp", head='<link rel="stylesheet" href="a.css">')

    def test_the_public_folder(self):
        draft, out = self.site / "draft", self.site / "out"
        for name in ("shared/app/menu-dark.webp", "shared/app/menu-light.webp", "shared/app/other-dark.webp", "shared/app/setup-3-dark.webp", "shared/video/tour.mp4",
                     "shared/art/ice.webp", "shared/old/ice.webp", "draft/img/icon.webp", "draft/img/.DS_Store", "draft/fonts/a.txt"):
            (self.site / name).parent.mkdir(parents=True, exist_ok=True)
            (self.site / name).write_bytes(b"1")
        self.write('<p>Take the tour</p><img alt="" width="1" height="1" src="../shared/art/ice.webp"><script src="a.js"></script>', name="draft/index.html")
        (draft / "a.js").write_text("// Why\nshow('menu'); show('setup-' + 3); // ../shared/app/${name}-dark.webp")
        (draft / "help.template.html").write_text(TEMPLATE)
        (draft / "README.template.md").write_text("# Published\n")
        (draft / "404.template.html").write_text(HEAD % "" + '<body><h1>A</h1><a href="{{address}}">b</a><img alt="" width="1" height="1" src="{{address}}img/icon.webp"></body></html>')
        site_tool.publish(draft, out)
        # The page for a wrong address names its own files in full, but another place stays another place.
        page, own = draft / "404.template.html", (draft / "404.template.html").read_text("utf-8")
        page.write_text(own.replace("{{address}}img/icon", "https://example.org/a"))
        with self.assertRaisesRegex(SystemExit, "404.html:1 loads https://example.org/a.webp"):
            site_tool.publish(draft, self.site / "wrong")
        page.write_text(own)
        names = lambda: {path.relative_to(out).as_posix() for path in out.rglob("*") if path.is_file()}
        expected = {".nojekyll", "LICENSE", "README.md", "index.html", "404.html", "sitemap.xml", "a.js", "img/icon.webp", "fonts/a.txt", "media/app/menu-dark.webp", "media/app/setup-3-dark.webp", "media/art/ice.webp"}
        self.assertEqual(names(), expected)
        page = (out / "index.html").read_text("utf-8")
        self.assertIn('src="media/art/ice.webp"', page)
        self.assertIn('<link rel="canonical" href="%s">' % site_tool.ADDRESS, page)
        self.assertIn('href="%s"' % site_tool.ADDRESS, (out / "404.html").read_text("utf-8"))
        self.assertIn("media/app/${name}", (out / "a.js").read_text("utf-8"))
        self.assertNotIn("// Why", (out / "a.js").read_text("utf-8"))
        addresses = lambda: re.findall("<loc>(.*?)</loc>", (out / "sitemap.xml").read_text("utf-8"))
        self.assertEqual(addresses(), [site_tool.ADDRESS])  # without the page for a wrong address
        with self.assertRaises(SystemExit):
            site_tool.publish(draft, out)  # a folder with files that isn't a worktree
        # The next time, old files go and the domain stays.
        (out / ".git").write_text("gitdir: x")
        (out / "old.css").write_text("a{}")
        (out / "CNAME").write_text("example.org\n")
        with self.assertRaises(SystemExit):
            site_tool.publish(draft, out)  # example.org is no host of ours
        self.assertEqual(names(), expected | {".git", "CNAME"})
        (out / "CNAME").write_text("copyfrost.app\n")
        site_tool.publish(draft, out)
        self.assertIn('content="https://copyfrost.app/"', (out / "index.html").read_text("utf-8"))
        self.assertEqual(addresses(), ["https://copyfrost.app/"])

    def test_a_page_keeps_its_date(self):
        files = {name: name.encode() for name in ("index.html", "404.html", "a.js", *site_tool.PAGES)}
        dates = lambda text: dict(re.findall("<loc>https://a.b/(.*?)</loc><lastmod>(.*?)</lastmod>", text.decode()))
        first = site_tool.sitemap(files, self.site / "new", "https://a.b/", "2026-12-30")
        ElementTree.fromstring(first)
        self.assertEqual(dates(first), dict.fromkeys(("", *site_tool.PAGES), "2026-12-30"))
        out = self.site / "out"
        out.mkdir()
        for name, data in {**files, "sitemap.xml": first}.items():
            (out / name).write_bytes(data)
        files["faq.html"] = b"another answer"
        second = dates(site_tool.sitemap(files, out, "https://a.b/", "2027-01-05"))
        self.assertEqual(second, {**dates(first), "faq.html": "2027-01-05"})
        # Under another address the pages are new.
        self.assertEqual(set(dates(site_tool.sitemap(files, out, "https://a.b/", "2027-01-05")).values()), {"2026-12-30", "2027-01-05"})
        self.assertNotIn("2026-12-30", site_tool.sitemap(files, out, "https://c.d/", "2027-01-05").decode())

    def test_the_real_page(self):
        """The page on dev is clean, and the pages from the documents are up to date."""
        # A fresh clone has no fonts: python3 -B scripts/site.py fonts website/page
        found = [text for text in site_tool.check_site(PAGE) if "leads nowhere: fonts/" not in text]
        self.assertEqual(found, [])
        (self.site / "help.template.html").write_bytes((PAGE / "help.template.html").read_bytes())
        site_tool.write_pages(self.site)
        for name in [*site_tool.PAGES, *(path.relative_to(self.site).as_posix() for path in (self.site / "img").rglob("*.webp"))]:
            self.assertEqual((self.site / name).read_bytes(), (PAGE / name).read_bytes(), name + ": run python3 -B scripts/site.py pages website/page")

    def test_the_list_of_the_branch_site_has_every_published_file(self):
        # Without this, a new file that nobody added to the list is found only when the branch site is committed.
        listed = json.loads((ROOT / "scripts/branch-files.json").read_text("utf-8"))["site"]
        out = self.site / "out"
        # A fresh clone has no fonts, and test_the_real_page checks the page.
        with mock.patch.object(site_tool, "check_site", return_value=[]):
            site_tool.publish(PAGE, out)
        written = sorted(path.relative_to(out).as_posix() for path in out.rglob("*") if path.is_file())
        self.assertIn("index.html", written)
        self.assertEqual([name for name in written if not commit_hook.matches(name, listed)], [], 'add them to "site" in scripts/branch-files.json')

    def test_the_fonts_come_from_the_branch_site(self):
        branch = subprocess.run(["git", "-C", str(ROOT), "rev-parse", "-q", "--verify", "origin/site"], capture_output=True)
        if branch.returncode:
            with self.assertRaisesRegex(SystemExit, "git fetch origin site"):
                site_tool.fetch_fonts(self.site)
            return
        site_tool.fetch_fonts(self.site)
        fonts = sorted((self.site / "fonts").iterdir())
        self.assertEqual(len(fonts), 2)
        self.assertTrue(all(font.read_bytes().startswith(b"wOF2") for font in fonts))

    def test_a_file_name_is_no_name_for_a_page(self):
        self.assertEqual(site_tool.inline("see [SUPPORT.md](SUPPORT.md)"), 'see <a href="index.html#help">Support</a>')

    def test_a_wide_table_says_what_a_cell_is(self):
        self.assertIn('<td>A</td><td>B</td><td data-head="Required">No</td>', site_tool.table(["| What | Why | Required |", "|---|---|---|", "| A | B | No |"]))
        self.assertNotIn("data-head", site_tool.table(["| What | Why |", "|---|---|", "| A | B |"]))

    def test_an_unknown_link_stops(self):
        with self.assertRaises(SystemExit):
            site_tool.convert("# A\n\nText\n\n## B\n\n[plan](plan.md)")

    def test_the_server_sends_a_part_of_a_file(self):
        (self.site / "a.mp4").write_bytes(bytes(range(100)))
        handler = lambda *arguments: site_tool.Handler(*arguments, directory=str(self.site))
        server = site_tool.http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        address = "http://127.0.0.1:%d/a.mp4" % server.server_port
        for ask, status, body in (("bytes=10-19", 206, bytes(range(10, 20))), ("bytes=-5", 206, bytes(range(95, 100))), (None, 200, bytes(range(100)))):
            with urllib.request.urlopen(urllib.request.Request(address, headers={"Range": ask} if ask else {})) as reply:
                self.assertEqual((reply.status, reply.read()), (status, body))

    def test_the_server_zips_text(self):
        (self.site / "a.js").write_bytes(b"word " * 1000)
        handler = lambda *arguments: site_tool.Handler(*arguments, directory=str(self.site))
        server = site_tool.http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        ask = lambda **headers: urllib.request.urlopen(urllib.request.Request("http://127.0.0.1:%d/a.js" % server.server_port, headers=headers))
        with ask(**{"Accept-Encoding": "gzip"}) as reply:
            data = reply.read()
            self.assertEqual((reply.headers["Content-Encoding"], int(reply.headers["Content-Length"])), ("gzip", len(data)))
            self.assertEqual(gzip.decompress(data), b"word " * 1000)
        with ask() as reply:
            self.assertEqual((reply.headers["Content-Encoding"], reply.read()), (None, b"word " * 1000))

    def test_what_loads_later_is_checked_too(self):
        self.finds("leads nowhere: gone.js", '<script type="text/plain" data-src="gone.js"></script>')
        self.finds("leads nowhere: gone.webp", '<picture><source data-srcset="gone.webp"><img data-src="here.webp" alt="" width="1" height="1"></picture>')

    def test_pictures_show_the_usual_style(self):
        class Browser:
            asked = []
            def call(self, name, **options):
                self.asked += [options["url"]] if name == "Page.navigate" else []
                return {"data": ""}
            def run(self, code):
                return [] if "__errors" in code else 0
            def close(self):
                pass
        site_tool.shoot_size(Browser(), "phone", self.site, self.site, "index.html")
        self.assertEqual([url.split("?")[1:] for url in Browser.asked], [["style=" + site_tool.USUAL_STYLE]])


if __name__ == "__main__":
    unittest.main()
