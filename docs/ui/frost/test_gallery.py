# CopyFrost: secure clipboard manager for macOS.
# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later
"""The gallery shows five dated blocks, and every page behind them leads back to it. The page behind the block about the webpage shows
what is really there, and works from the disk."""
from html.parser import HTMLParser
from pathlib import Path
import importlib.util
import json
import re
import sys
import unittest

sys.dont_write_bytecode = True
UI = Path(__file__).resolve().parent.parent
# Built locally and kept out of git, so a fresh checkout doesn't have them.
BUILT = {"compare.html"}
BLOCKS = ["studio", "compare", "artwork", "initial", "webpage"]
WEBSITE = UI / "website"
PAGE = UI.parents[1] / "website/page"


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
            self.cards[a["data-card"]] = {"tag": tag, "times": [], "text": "", "tags": [], "links": [], "pictures": []}
            self.open.append(a["data-card"])
        elif self.open:
            self.cards[self.open[-1]]["tags"].append(tag)
            if tag == "time":
                self.cards[self.open[-1]]["times"].append(a.get("datetime", ""))
            elif tag == "a":
                self.cards[self.open[-1]]["links"].append(a.get("href", ""))
            elif tag == "img":
                self.cards[self.open[-1]]["pictures"].append(a.get("src", ""))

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

    def test_blocks_in_order(self):
        self.assertEqual(list(self.gallery.cards), BLOCKS)

    def test_blocks_look_the_same(self):
        # The owner wants one block for the webpage, in the same form as the blocks about the app.
        shapes = {name: [t for t in card["tags"] if t not in ("a", "span", "time")] for name, card in self.gallery.cards.items()}
        for name, shape in shapes.items():
            with self.subTest(name):
                self.assertEqual(shape, shapes["studio"])
                self.assertEqual(self.gallery.cards[name]["pictures"], [f"assets/gallery/{name}.webp"])
        self.assertEqual(sorted(p.stem for p in (UI / "assets/gallery").glob("*.webp")), sorted(BLOCKS))

    def test_the_webpage_block_leads_to_every_part(self):
        parts = re.findall(r'<section id="([a-z]+)">', read("website.html"))
        self.assertEqual(len(parts), 6)
        self.assertEqual(self.gallery.cards["webpage"]["links"], ["website.html", *(f"website.html#{p}" for p in parts)])

    def test_the_clock_window_is_the_one_of_the_webpage(self):
        self.assertIn('src="website/stage.html?show=clock"', read("website.html"))
        stage = (WEBSITE / "stage.js").read_text(encoding="utf-8")
        self.assertIn("if (show === 'clock') await clock()", stage)
        clock = re.search(r"async function clock\(\) \{(.*?)\n  \}", stage, re.S)
        self.assertTrue(clock, "the stage does not know clock")
        # load() takes a name from the folder of the webpage.
        self.assertIn("new URL('../../../website/page/', location.href)", stage)
        self.assertIn("new URL(name + '.js', page)", stage)
        for name in ("events", "seasons"):
            self.assertIn("await load('%s')" % name, clock[1])
            self.assertFalse((WEBSITE / (name + ".js")).exists(), "the gallery has a %s.js of its own" % name)

    def test_every_block_has_a_date_and_a_description(self):
        for page in (self.gallery, self.initial):
            self.assertTrue(page.cards)
            for name, card in page.cards.items():
                with self.subTest(name):
                    self.assertTrue(card["times"])
                    for day in card["times"]:
                        self.assertRegex(day, r"^202[67]-\d\d-\d\d$")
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
                    if name == "website.html" and part:
                        self.assertIn(part, Outline(read(name)).ids)

    def test_every_page_leads_back_to_the_gallery(self):
        names = {l.partition("#")[0].partition("?")[0]
                 for page in (self.gallery, self.initial) for l in self.local(page.links)}
        pages = {n for n in names if n.endswith(".html")} - {"gallery.html"}
        self.assertLessEqual({"studio.html", "copyfrost.html", "icons.html", "initial-design.html", "website.html"}, pages)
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


class WebsiteTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.controls = (WEBSITE / "gallery.js").read_text(encoding="utf-8")
        cls.stage = (WEBSITE / "stage.js").read_text(encoding="utf-8")
        cls.outline = Outline(read("website.html"))

    def test_links_and_parts_open(self):
        for link in self.outline.links:
            name, _, part = link.partition("#")
            name = name.partition("?")[0]
            with self.subTest(link):
                target = UI / name if name else UI / "website.html"
                self.assertTrue(target.exists())
                if part:
                    self.assertIn(part, Outline(target.read_text(encoding="utf-8")).ids)

    def test_every_style_is_there(self):
        styles = re.search(r"const STYLES = \{(.*?)\};", (PAGE / "events.js").read_text(encoding="utf-8"), re.S)[1]
        names = re.findall(r"'?([a-z-]+)'?: \{", styles)
        self.assertLessEqual({"ice", "light-snow", "wet", "snow"}, set(names))
        page = read("website.html")
        for name in names:
            with self.subTest(name):
                for show, part in (("line", f"tour-{name}"), ("rows", f"rows-{name}"), ("buttons", "buttons")):
                    self.assertIn(part, self.outline.ids)
                    self.assertIn(f"stage.html?show={show}&amp;style={name}", page)
                self.assertIn(f'data-style="{name}"', page)

    def test_the_fox_can_do_all_she_can(self):
        # The names of her acts, in pup.js and in what a style adds at the end of its file
        acts = set(re.findall(r"(?:^    |\], )([a-z]+): \[\[", re.search(r"const (?:ACTS|OWN) = \{(.*?)\n  \};", (PAGE / "pup.js").read_text(encoding="utf-8"), re.S)[1], re.M))
        for name, coat in (("dust.js", "snow"), ("water.js", "water")):
            code = (PAGE / name).read_text(encoding="utf-8").split("(CFPup.more ||= {}).%s = poses => {" % coat)
            self.assertEqual(len(code), 2, "%s adds nothing to CFPup.more.%s" % (name, coat))
            acts |= set(re.findall(r"(?:^    |\], )([a-z]+): \[\[", code[1], re.M))
        self.assertGreater(len(acts), 35)
        shown = set(re.findall(r"([a-z]+): '", re.search(r"const ACTS = \{(.*?)\n  \};", self.controls, re.S)[1]))
        # Parts of other acts: the end of a fall, of the dive, and how she comes out of the snow again
        self.assertEqual(acts - shown - {"drop", "caught"}, set())

    def test_her_ways_along_a_button_are_shown_on_the_wide_one(self):
        ways = re.findall(r"(\w+): \(\) =>", re.search(r"const WAYS = \{(.*?)\};", (PAGE / "perch.js").read_text(encoding="utf-8"))[1])
        self.assertGreater(len(ways), 2)
        stage = read("website/stage.js")
        self.assertEqual(re.findall(r"'(\w+)'", re.search(r"const WAYS = \[(.*?)\]", stage)[1]), ways)
        for way in ways:
            self.assertRegex(self.controls, r"\b%s: '" % way)
        self.assertIn('data-show="motion"', read("website.html"))

    def test_every_kind_of_ice_has_its_file_and_its_picture(self):
        kinds = re.search(r"const ICE = \[(.*?)\n  \];", self.controls, re.S)[1]
        names = []
        for row in re.findall(r"^    \['[^']+', '([a-z]+)', \[(.*)\]\],$", kinds, re.M):
            for kind, other in re.findall(r"\['([a-z-]+)', '[^']+', '[^']+'(?:, '([a-z]+)')?\]", row[1]):
                names.append((other or row[0], kind))
        self.assertGreater(len(names), 25)
        for where, kind in names:
            with self.subTest(f"{where}-{kind}"):
                self.assertTrue((WEBSITE / f"ice/{where}-{kind}.webp").exists())
                source = {"now": PAGE / "ice-looks.js", "pale": WEBSITE / "pale.js"}.get(where, WEBSITE / f"old/{where}.js").read_text(encoding="utf-8")
                if where not in ("now", "fine"):  # one kind, one file
                    self.assertRegex(source, rf"\n    {kind}[:(]|KINDS\.{kind} =")
        self.assertEqual(sorted(f"{where}-{kind}" for where, kind in names), sorted(p.stem for p in (WEBSITE / "ice").iterdir()))
        # Only the ice itself is kept. The line, the rows and the fox are the ones of today, so each kind can wear each style.
        self.assertEqual({p.stem for p in (WEBSITE / "old").rglob("*") if p.is_file()}, {where for where, _ in names} - {"now", "pale"} | {"dark"})

    def test_every_kind_of_ice_melts_with_its_age(self):
        # As on the webpage: the first row has melted most, and the last one not at all.
        for file in (PAGE / "ice-looks.js", WEBSITE / "pale.js", *(f for f in (WEBSITE / "old").iterdir() if f.name != "dark.js")):
            with self.subTest(file.name):
                source = file.read_text(encoding="utf-8")
                self.assertRegex(source, r"age = \.5,( years = age,)? words = \[\](, pools)? \}")
                self.assertRegex(source, r"clamp\(1 - age \* 2\)")

    def test_every_kind_of_ice_can_wear_every_style(self):
        ice = re.search(r'<section id="ice">.*?</section>', read("website.html"), re.S)[0]
        styles = re.findall(r'data-style="([a-z-]+)"', ice)
        self.assertEqual(styles, ["ice", "light-snow", "wet", "snow"])
        self.assertIn("stage.html?show=both&amp;style=ice&amp;ice=now-ice", ice)

    def test_only_the_parts_are_there(self):
        # The owner wants the design and the animations here, not the webpage or a copy of it.
        for link in self.outline.links:
            self.assertNotIn("website/page", link)
        self.assertEqual(list(WEBSITE.rglob("index.html")), [])

    def test_the_rows_are_the_ones_of_the_page(self):
        rows = re.search(r'<dl class="ice">.*?</dl>', (PAGE / "index.html").read_text(encoding="utf-8"), re.S)[0]
        self.assertIn("'" + re.sub(r">\s+<", "><", rows) + "'", self.stage)

    def test_the_guide_is_true(self):
        guide = read("gallery-guide.md")
        # The files it names are there, and its example is a block like the ones of the gallery.
        for name in set(re.findall(r"`((?:website|assets)/[\w./-]*)`", guide)):
            with self.subTest(name):
                self.assertTrue((UI / name).exists() or (UI.parents[1] / name).exists())
        block = Outline(re.search(r"```html\n(.*?)```", guide, re.S)[1]).cards["NAME"]
        first = Outline(read("gallery.html")).cards["studio"]
        plain = lambda card: [t for t in card["tags"] if t not in ("a", "span", "time")]
        self.assertEqual(plain(block), plain(first))
        for style in ("Ice", "Light snow", "Thaw", "Snow"):
            self.assertRegex(read("website.html"), rf'data-style="[a-z-]+">{style}</button>')

    def test_it_works_from_the_disk(self):
        for source in (self.controls, self.stage):
            self.assertNotIn("fetch(", source)
        spec = importlib.util.spec_from_file_location("art", WEBSITE / "art.py")
        art = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(art)
        self.assertEqual((WEBSITE / "art.js").read_text(encoding="utf-8"), art.art(), "run python3 -B docs/ui/website/art.py")


if __name__ == "__main__":
    unittest.main()
