# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Keep the original Swift examples available under their dated gallery section."""
import json
from pathlib import Path
import re


def build(ui: Path):
    original = (ui / "gallery-2026-12-23.html").read_text(encoding="utf-8")
    page = original
    def change(a, b):
        nonlocal page
        if page.count(a) != 1:
            raise ValueError(f"Check the original gallery section for {a[:60]!r}.")
        page = page.replace(a, b)
    def data(name):
        html = (ui / name).read_text(encoding="utf-8")
        return json.JSONDecoder().raw_decode(html.split('<script id="index" type="application/json">')[1])[0]
    app = data("compare.html")
    design = data("design-compare.html")
    screens, states = app["paired"], app["parts"]
    themes = len(design["sets"]["colors"])
    changes = len(design["sets"]["frost"])
    without_pair = len(app["entries"]) - screens
    change("<title>CopyFrost — UI Gallery</title>", "<title>CopyFrost · Design gallery</title>")
    change("CopyFrost · macOS 15 Sequoia · Dark</div>", "CopyFrost · macOS 15 and later</div>")
    change("<h1>UI Design Gallery</h1>", "<h1>CopyFrost design gallery</h1>")
    change('href="design-refresh.md">Latest corrections and cleanup notes',
           'href="copyfrost-notes.md">Design and implementation notes')
    change("Review the original and proposed screens, then open the", "Explore the current design or revisit the original")
    change("if(!location.hash||location.hash==='#swift-review'||", "if(location.hash==='#swift-review'||")
    change("document.title='CopyFrost · UI gallery'", "document.title='CopyFrost · Design gallery'")
    change("document.title='CopyFrost · Complete design'", "document.title='CopyFrost · Swift archive · December 2026'")
    change("<h1>CopyFrost</h1><p>Swift design review</p>", "<h1>CopyFrost</h1><p>Swift archive · 20 Dec 2026</p>")
    change("<h3>CopyFrost · Corrected Swift design</h3>", "<h3>CopyFrost · Original Swift design</h3>")
    change('id="cr-compare-link" href="compare.html">Compare <span>158</span>',
           f'id="cr-compare-link" href="compare.html">Compare <span>{screens}</span>')
    # Put current work first. The accepted reference remains available, including alternative artwork.
    cards = {}
    for key in ["copyfrost", "activities", "design-compare", "compare"]:
        pattern = r'    <a class="card-link" id="cr-home-' + key + r'".*?</a>\n'
        match = re.search(pattern, page, re.S)
        if not match:
            raise ValueError("Missing card " + key)
        cards[key] = match[0]
        page = page.replace(match[0], "", 1)

    def revise(key, title, copy, caption):
        for tag, text in [("h3", title), ("p", copy), ("span", caption)]:
            pattern = f"(<{tag}[^>]*>).*?(</{tag}>)"
            cards[key], count = re.subn(pattern, lambda m:m[1] + text + m[2], cards[key], count=1)
            assert count == 1

    revise("copyfrost", "Artwork and animation studies",
           "Browse the Ice Fox studies and compare the three backgrounds. The app uses Ice Fold and Paper Fox.",
           "Concept gallery · Includes earlier alternatives")
    revise("activities", "Try CopyFrost",
           "Explore History and the seven-step setup. Choose Fox, Paws or Clipboard in Layout or Settings. Replay any of eleven actions.",
           "Interactive · Sample data only")
    revise("design-compare", "Design changes",
           "Compare the preceding Paper Nest design with CopyFrost. Follow the links to the original Swift examples or open a new feature on its own.",
           f"{changes} design entries · {themes} appearance comparisons")
    revise("compare", "Design vs. native app",
           "Compare the design with Swift views in the macOS test host. Check all 27 Settings panes, preview actions, Quick strip and menu symbols.",
           f"{screens} screens · {states} matched states · {without_pair} design only")
    hero = cards["activities"]
    hero = re.sub(r'<div class="ci"[^>]*>.*?</div>', '<img class="ci" src="copyfrost/ice-fold-dark.png" alt="">', hero, count=1)
    links = """    <nav class="frost-shortcuts" aria-label="CopyFrost examples">
      <a href="activities.html#cf-history" data-frost="cf-history">History</a>
      <a href="activities.html#cf-history-empty" data-frost="cf-history-empty">Empty History</a>
      <a href="activities.html#cf-general-fox" data-frost="cf-general-fox">Menu bar symbol</a>
      <a href="activities.html#cf-setup-fox" data-frost="cf-setup-fox">Setup</a>
      <a href="activities.html#cf-motion-fox" data-frost="cf-motion-fox">Fox</a>
      <a href="activities.html#cf-motion-paws" data-frost="cf-motion-paws">Paws</a>
      <a href="activities.html#cf-motion-clipboard" data-frost="cf-motion-clipboard">Clipboard</a>
      <a href="activities.html#cf-about" data-frost="cf-about">About</a>
      <a id="cr-home-photo" href="compare.html#compare/dark-history-after">Pin a photo · Compare</a>
      <a href="../engineering/copyfrost-verification.md">Verification</a>
    </nav>
"""
    corrections = """    <nav class="frost-shortcuts" aria-label="Review updated controls">
      <strong>Review the changes</strong>
      <a href="compare.html#compare/dark-settings-general-before" data-board="settings-general-before">Settings</a>
      <a href="compare.html#compare/dark-history-layout" data-board="history-layout">View options</a>
      <a href="compare.html#compare/dark-peek-keyboard" data-board="peek-keyboard">Space peek</a>
      <a href="compare.html#compare/dark-media-menu-before" data-board="media-menu-before">Status menu</a>
      <a href="compare.html#compare/dark-strip-options" data-board="strip-options">Row options</a>
      <a href="compare.html#compare/dark-strip-peek" data-board="strip-peek">Photo in Quick strip</a>
      <a href="compare.html#compare/dark-image-info" data-board="image-info">Image details</a>
      <a href="compare.html#compare/dark-proxy-history-bin" data-board="proxy-history-bin">Missing original</a>
      <a href="copyfrost-corrections.md">All corrections</a>
    </nav>
"""
    earlier = """    <nav class="frost-shortcuts" aria-label="Earlier Paper Nest evidence">
      <strong>Paper Nest · 23 Dec 2026</strong>
      <a href="activities-2026-12-23.html">Prototype</a>
      <a href="design-compare-2026-12-23.html">Design changes</a>
      <a href="compare-2026-12-23.html">Desktop captures</a>
    </nav>
"""
    marker = '    <a class="card-link" id="cr-home-cleanup"'
    change(marker, hero + links + cards["design-compare"] + cards["compare"] + corrections + cards["copyfrost"] + earlier + marker)
    change("Paper Nest is the selected concept. Browse the original proposals, star favorites across all three sets and compare them at Dock size.",
           "Browse the original CopyFrost icon proposals and compare favorites at Dock size. The current app uses Ice Fold.")
    change("document.getElementById('cr-home-design-compare').href='design-compare.html#diff/'+theme+'/swift/history';",
           """document.getElementById('cr-home-design-compare').href='design-compare.html#diff/'+theme+'/frost/cf-history';
    document.getElementById('cr-home-photo').href='compare.html#compare/'+theme+'-history-after';
    document.querySelectorAll('a[data-board]').forEach(n=>n.href='compare.html#compare/'+theme+'-'+n.dataset.board);
    document.querySelectorAll('a[data-frost]').forEach(n=>n.href=preview+'#'+n.dataset.frost);""")
    change("</head>", """<style>
.frost-shortcuts{grid-column:1/-1;display:flex;flex-wrap:wrap;gap:8px 14px;align-items:center;font-size:13px;padding:2px 6px}
.frost-shortcuts a{color:var(--blue,#58afff);text-underline-offset:3px}
.frost-shortcuts a:focus-visible{outline:2px solid currentColor;outline-offset:3px}
#home .frost-shortcuts strong{font-weight:550;color:var(--label-2)}
#home #cr-home-activities{background:linear-gradient(112deg,#18375ad9,#0d213da8),url('copyfrost/folded-tail-dark.png') center right/cover!important}
#home .card-link img.ci{object-fit:cover;border-radius:22.5%}
</style>
</head>""")
    return page.encode("utf-8")
