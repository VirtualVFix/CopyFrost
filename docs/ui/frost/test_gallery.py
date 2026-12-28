# CopyFrost: secure clipboard manager for macOS.
# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later
"""The gallery shows four dated blocks, and every page behind them leads back to it."""
from html.parser import HTMLParser
from pathlib import Path
import json
import re
import sys
import unittest

sys.dont_write_bytecode = True
UI = Path(__file__).resolve().parent.parent
# Built locally and kept out of git, so a fresh checkout doesn't have them.
BUILT = {"compare.html"}
BLOCKS = ["studio", "compare", "artwork", "initial"]


class Outline(HTMLParser):
    """Links, ids and the text of each card."""
    def __init__(self, source):
        super().__init__()
        self.links, self.ids, self.cards, self.pages, self.open = [], set(), {}, [], []
        self.feed(re.sub(r"<script\b.*?</script>", "", source, flags=re.S))

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if a.get("id"):
            self.ids.add(a["id"])
        if tag == "section" and "page" in (a.get("class") or "").split():
            self.pages.append(a["id"])
        if tag == "a" and a.get("href"):
            self.links.append(a["href"])
        if "data-card" in a:
            self.cards[a["data-card"]] = {"tag": tag, "times": [], "text": "", "tags": []}
            self.open.append(a["data-card"])
        elif self.open:
            self.cards[self.open[-1]]["tags"].append(tag)
            if tag == "time":
                self.cards[self.open[-1]]["times"].append(a.get("datetime", ""))

    def handle_endtag(self, tag):
        if self.open and tag == self.cards[self.open[-1]]["tag"]:
            self.open.pop()

    def handle_data(self, data):
        if self.open:
            self.cards[self.open[-1]]["text"] += data


def read(name):
    return (UI / name).read_text(encoding="utf-8")


class GalleryTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source = read("gallery.html")
        cls.gallery = Outline(cls.source)
        cls.initial = Outline(read("initial-design.html"))

    def local(self, links):
        return [l for l in links if not re.match(r"[a-z]+:", l)]

    def test_four_blocks_in_order(self):
        self.assertEqual(list(self.gallery.cards), BLOCKS)

    def test_every_block_has_a_date_and_a_description(self):
        for page in (self.gallery, self.initial):
            self.assertTrue(page.cards)
            for name, card in page.cards.items():
                with self.subTest(name):
                    self.assertTrue(card["times"])
                    for day in card["times"]:
                        self.assertRegex(day, r"^2026-\d\d-\d\d$")
                    self.assertIn("p", card["tags"])

    def test_links_open(self):
        for page in (self.gallery, self.initial):
            for link in self.local(page.links):
                name, _, part = link.partition("#")
                name = name.partition("?")[0]
                with self.subTest(link):
                    if name and name not in BUILT:
                        self.assertTrue((UI / name).exists())
                    if not name:
                        self.assertIn(part.partition("/")[0], page.ids)

    def test_every_page_leads_back_to_the_gallery(self):
        names = {l.partition("#")[0].partition("?")[0]
                 for page in (self.gallery, self.initial) for l in self.local(page.links)}
        pages = {n for n in names if n.endswith(".html")} - {"gallery.html"}
        self.assertLessEqual({"studio.html", "copyfrost.html", "icons.html", "initial-design.html"}, pages)
        for name in pages:
            if name in BUILT and not (UI / name).exists():
                continue
            with self.subTest(name):
                self.assertTrue([l for l in Outline(read(name)).links if l.startswith("gallery.html")])

    def test_every_original_screen_leads_back_to_the_gallery(self):
        parts = re.split(r'<section class="page" id="', read("initial-design.html"))[1:]
        self.assertEqual(len(parts), len(self.initial.pages))
        for part in parts:
            with self.subTest(part[:20]):
                self.assertIn('href="gallery.html"', part)

    def test_old_gallery_addresses_are_forwarded(self):
        moved = re.search(r"const moved = \[(.*?)\]", self.source, re.S)
        self.assertEqual(set(re.findall(r"'([a-z-]+)'", moved[1])), set(self.initial.pages) - {"home"})

    def test_the_comparison_count_is_current(self):
        if not (UI / "compare.html").exists():
            self.skipTest("No comparison page: run refresh.py page first")
        index = json.JSONDecoder().raw_decode(
            read("compare.html").split('<script id="index" type="application/json">')[1])[0]
        card = self.gallery.cards["compare"]
        english = [e for e in index["entries"] if not e["language"]]
        self.assertIn(f"{sum(e['status'] == 'pair' for e in english)} screens", card["text"])
        self.assertIn(f"in {len({e['language'] for e in index['entries']} - {''})} languages", card["text"])
        self.assertEqual(card["times"], [index["date"]])


if __name__ == "__main__":
    unittest.main()
