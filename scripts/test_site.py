# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later
"""python3 -B scripts/test_site.py tests the tool of the web site."""

import importlib.util
from pathlib import Path
import re
import tempfile
import threading
import unittest
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("site_tool", ROOT / "scripts/site.py")
site_tool = importlib.util.module_from_spec(spec)
spec.loader.exec_module(site_tool)

PARTS = "".join('<section data-part="%s" id="%s"></section>' % (part, part) for part in site_tool.PARTS)
HEAD = '<html lang="en"><head><title>A</title><meta name="description" content="A"><meta name="viewport" content="width=device-width">%s</head>'
TEMPLATE = HEAD % "" + "<body><h1>{{title}}</h1>{{contents}}{{body}}</body></html>"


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
        for name, size in (("a-loop.mp4", 9_000_000), ("a.mp4", 5_000_000), ("b.mp4", 16_000_000)):
            (self.site / name).write_bytes(b"1" * size)
        self.finds("img without alt", '<img src="a.webp" width="1" height="1">')
        self.finds("without width", '<img src="a.webp" alt="">')
        self.finds("autoplay needs", '<video autoplay poster="a.webp" aria-label="A"></video>')
        video = '<video poster="a.webp" aria-label="A"><source src="%s"></video>'
        self.finds("a-loop.mp4 has 9000 KB", video % "a-loop.mp4")
        self.finds("b.mp4 has 16000 KB", video % "b.mp4")
        self.write(video % "a.mp4")
        self.assertEqual(site_tool.check_site(self.site), [])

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
        for name, (source, _) in site_tool.PAGES.items():
            page, text = (self.site / name).read_text("utf-8"), (ROOT / source).read_text("utf-8")
            self.assertEqual(page.count("<h2 "), len(re.findall("^## ", text, re.M)), name)
            # Code may show Markdown on purpose.
            words = re.sub("<[^>]+>", "", re.sub("<code>.*?</code>", "", page))
            left = re.search(r"\*\*|\]\(|^\||\{\{", words)
            self.assertIsNone(left, name + ": " + words[max(0, left.start() - 60):left.end() + 60] if left else "")
        questions = len(re.findall(r"^\*\*.+\*\*$", (ROOT / site_tool.PAGES["faq.html"][0]).read_text("utf-8"), re.M))
        self.assertEqual((self.site / "faq.html").read_text("utf-8").count("<h3 "), questions)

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


if __name__ == "__main__":
    unittest.main()
