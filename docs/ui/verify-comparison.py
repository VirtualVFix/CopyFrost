#!/usr/bin/env python3
# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check the local design, app comparison and icon review without launching an app or a browser."""

import argparse
import base64
import csv
import hashlib
import json
from pathlib import Path
import re
import runpy
import struct
import sys


def require(condition, message):
    if not condition:
        raise ValueError(message)


def size(data):
    require(data[:4] == b"RIFF" and data[8:12] == b"WEBP", "Expected WebP")
    require(struct.unpack_from("<I", data, 4)[0] + 8 == len(data), "Truncated WebP")
    chunk = data[12:16]
    if chunk == b"VP8X":
        return tuple(1 + int.from_bytes(data[i:i + 3], "little") for i in (24, 27))
    if chunk == b"VP8L":
        require(data[20] == 0x2F, "Invalid VP8L")
        bits = int.from_bytes(data[21:25], "little")
        return (bits & 0x3FFF) + 1, ((bits >> 14) & 0x3FFF) + 1
    require(chunk == b"VP8 " and data[23:26] == b"\x9d\x01\x2a", "Invalid VP8")
    return tuple(value & 0x3FFF for value in struct.unpack_from("<HH", data, 26))


def views(pairs):
    """Expand whole Settings windows while keeping one stable screen link."""
    for screen in pairs:
        for index, view in enumerate([screen, *screen.get("additional", [])], start=1):
            yield screen, index, view


def scroll_coverage(pairs, images):
    for screen in pairs:
        if not screen.get("additional"):
            continue
        for theme in ("light", "dark"):
            pages = [images[theme + "-" + view["slug"]] for view in (screen, *screen["additional"])]
            for side in ("design", "native"):
                label = f"{theme} {screen['slug']} {side}"
                previous = -1
                edge = 0
                seen = set()
                for item in pages:
                    start, height, total = item[side]["scroll"]
                    require(height > 0 and 0 <= start <= edge and previous < start, "Scroll gap in " + label)
                    require(start + height <= total + 1 and height <= item[side]["points"][1],
                            "Invalid window bounds in " + label)
                    require(item[side]["png"] not in seen, "Duplicate viewport in " + label)
                    seen.add(item[side]["png"])
                    edge = start + height
                    previous = start
                require(abs(edge - total) <= 1, "Missing end of pane in " + label)


def originals(folder, pairs, assets, comparison):
    inventory = json.loads((folder / "images.json").read_text(encoding="utf-8"))
    receipts = json.loads((folder / "verification.json").read_text(encoding="utf-8"))
    require(re.fullmatch(r"[a-f0-9]{64}", inventory["manifest"]), "Missing build digest")
    require(inventory["manifest"] == receipts["manifest"] and
            "Swift inputs " + receipts["manifest"][:12] in comparison, "Mismatched test and image builds")
    images = {c["name"]: c for c in inventory["shots"]}
    require(len(images) == len(inventory["shots"]) == len(list(views(pairs))) * 2, "Incorrect original count")
    for parent, index, p in views(pairs):
        for theme, variant in p["appearances"].items():
            key = theme + "-" + p["slug"]
            row = images[key]
            require(row["screen"] == parent["title"] and row["theme"] == theme and
                    row["slug"] == parent["slug"] and row["part"] == index, "Incorrect label " + key)
            for side in ("design", "native"):
                image = (folder / side / (key + ".png")).read_bytes()
                require(image[:8] == b"\x89PNG\r\n\x1a\n" and
                        hashlib.sha256(image).hexdigest() == row[side]["png"], "Wrong source " + key)
                identity = variant[side]["asset"]
                dimensions, digest = assets[identity]
                require(struct.unpack(">II", image[16:24]) == dimensions and
                        digest.hex() == row[side]["webp"], "Wrong display copy " + identity)
    scroll_coverage(pairs, images)
    print(f"Matched {len(images) * 2} PNGs, their display copies and the verified build manifest.")


def icon_proposals(directory, gallery):
    """Check that the offline size comparison uses the original artwork for every sample."""
    page = (directory / "icons.html").read_text(encoding="utf-8")
    notes = (directory / "icon-options/prompts.md").read_text(encoding="utf-8")
    require('id="cr-home-icons" href="icons.html"' in gallery, "Missing app icon link")
    for marker in ('href="gallery.html"', 'href="compare.html"', 'id="scale"', 'data-theme="light"',
                   'data-theme="dark"', 'href="icon-options/prompts.md"'):
        require(marker in page, "Missing icon comparison control or link " + marker)
    expected = {"paper-nest", "double-c", "bluebird", "secure-stack", "carbon-copy", "prism-stack",
                "paper-wing", "pixel-buffer", "field-notes", "brass-clip", "copy-finch", "clip-chick",
                "nest-loop", "echo-swifts", "owl-board", "magpie-post"}
    sources = re.findall(r'<img\b[^>]*\bsrc="([^"]+)"', page)
    require(set(sources) == {"icon-options/" + name + ".png" for name in expected}, "Unexpected icon source")
    hashes = set()
    for path in set(sources):
        require(sources.count(path) == 6 and f'href="{path}" download' in page,
                "Missing large, small, Dock or download view for " + path)
        require(Path(path).name in notes, "Missing prompt for " + path)
        asset = directory / path
        require(not asset.is_symlink() and asset.resolve().parent == (directory / "icon-options").resolve(),
                "Linked icon artwork")
        png = asset.read_bytes()
        require(png[:8] == b"\x89PNG\r\n\x1a\n" and png[12:16] == b"IHDR" and png[25] == 6, "Expected RGBA " + path)
        width, height = struct.unpack_from(">II", png, 16)
        require(width == height and width >= 1024, "Expected a square icon master " + path)
        hashes.add(hashlib.sha256(png).digest())
    require(len(hashes) == len(expected), "Repeated icon artwork")
    print(f"Verified {len(expected)} local icon originals, their previews and generation notes.")


CLEANUP_VIEWS = set(("history-full menu-full cleanup cleanup-range cleanup-wildcards cleanup-confirm "
                     "cleanup-all cleanup-empty cleanup-done filter-wildcards settings-wildcards").split())


def activity_proposal(directory, gallery, pairs, assets):
    """Keep simulated views separate from the desktop captures used for comparison."""
    require('id="cr-home-activities" href="activities.html"' in gallery, "Missing setup review link")
    require('href="activities.html#icon"' in (directory / "icons.html").read_text(encoding="utf-8"),
            "Missing selected artwork link")
    page = (directory / "activities-2026-12-23.html").read_text(encoding="utf-8")
    begin = '<script id="assets" type="application/json">'
    require(page.count(begin) == 1, "Missing or duplicate proposal manifest")
    header, data = page.split(begin)
    data, body = data.split("</script>", 1)
    media = json.loads(data)
    for guard in ("default-src 'none'", "connect-src 'none'", "img-src data:", 'href="activity-design.md"'):
        require(guard in header, "Missing proposal guard or notes link " + guard)
    # Website and Source are explicit user actions. No network resources load with the page.
    source = "https://github.com/VirtualVFix/CopyFrost"
    external = re.findall(r'(?:src|href)\s*=\s*["\']((?:https?:|//|file:)[^"\']*)', header + body, re.I)
    require(sorted(external) == [source, source + "#readme"], "Unexpected external navigation")
    require(all(f'<a class="btn" href="{link}"' in body for link in external), "Only About links may leave the page")
    require("const notices=" in body, "Missing license reader")
    notices = json.JSONDecoder().raw_decode(body.split("const notices=", 1)[1])[0]
    resources = directory.parent.parent / "Sources/CopyFrostCore/Resources"
    for key, file in (("copy", "copyfrost-gpl"), ("grdb", "grdb-license"), ("shortcuts", "keyboardshortcuts-license")):
        require(notices[key] == (resources / (file + ".txt")).read_text(encoding="utf-8"), "Changed notice " + key)
    scenes = gallery.split("  const scenes = [", 1)[1].split("  const changeGroups =", 1)[0].strip()
    require(scenes in body, "Approved examples differ from the gallery")
    for marker in ('id="interactive-surfaces"', 'id="cr-movie-data"', 'id="cr-stage"'):
        require(marker in header, "Missing interactive surface " + marker)
    for marker in ("function wizScene(", "function wizardCapture(", "function wizardPrivacy(",
                   "'Skip setup'", "function activateSaved(", "macPreference.addEventListener('change'",
                   "function viewSettings(", "function settingsLogs(", "function settingsKeyboard("):
        require(marker in body, "Missing review behavior " + marker)
    require(not any(marker in header + body for marker in ("/Users/", "/private/", "navigator.clipboard",
                "localStorage", "sessionStorage", "eval(", "new Function(", "fetch(", "showSaveFilePicker")),
            "The proposal must be a local simulation")
    require('id="cr-home-cleanup"' in gallery and 'href="design-refresh.md"' in gallery
            and (directory / "design-refresh.md").is_file(), "Missing cleanup entry or notes")
    for marker in ("function refreshCompareLinks(", "function prepareSceneRecords(",
                   "function wildcardTest(", "function searchField(", "function cleanupAlert(",
                   "function cleanBounds(", "function cleanMatches(", "function cleanupReview(",
                   "function cleanupSnapshot(", "current.check!==original.check", "new Set(original.ids)",
                   "cleanRestricted()", "pins:false,sensitive:false", "cleanSensitive(r))continue",
                   "function restoredMenu(", "function toggleMediaCapture(", "function colorPanel(",
                   "cardWidth=100,cardHeight=114", "function linkedReading(", "function detailDialog("):
        require(marker in body, "Missing selection, protection or restored view " + marker)
    require("text-decoration:underline" in header.split(".preview-link{")[1].split("}", 1)[0],
            "URL in the selection must look interactive")
    require("Save to File…" in body.split("function detailDialog(){", 1)[1].split("function colorPanel(", 1)[0],
            "Item details has no Save action")
    toggles = body.split("function menuSections(){", 1)[1].split("function toggleMediaCapture(", 1)[0]
    require(toggles.count("toggle('Capture media'") == 1 and "'capture|media'" in toggles
            and all("toggle('" + name not in toggles for name in ("Audio", "Images", "Video")),
            "The status menu needs one media switch and a link to source choices")
    # Check the setup entry points and the matching controls in both libraries.
    for marker in ("multiMatch:true", "matchOption(w.config,'wiz-toggle')", "matchOption(c,'pref-toggle')",
                   "function preferredFilter(", "function filterHit(", "function rememberCustom(",
                   "function stepHelpSheet(", "function progressLine(", "function historyLayout(",
                   "function guideSample(", "function applyWindowFrame(", "function historyStatus(",
                   "function navigateRecords(", "function togglePeek(", "function customSelection(",
                   "'step-help'", "'guide-example'", "'strip-options'", "'lock-example'",
                   "'strip-rows'", "'strip-icons'", "'story-choice'", "'default-folder'",
                   "'grant-desktop'", "'ask-permission'", "'apply-mb'", "'enabled-recipe'"):
        require(marker in body, "Missing design interaction " + marker)
    capture, after_capture = body.split("function wizardCapture(", 1)[1].split("function wizardPrivacy(", 1)
    privacy = after_capture.split("function summaryVisual(", 1)[0]
    require("Save new copies to History" in capture and "'wiz-delivery'" in capture and "capture:false" in body,
            "Missing saving preference or delivery choice in Capture")
    require("lockOnScreenLock" in privacy and "'wiz-delivery'" not in privacy,
            "Privacy should contain the lock preference and no delivery selector")
    require(not any(marker in body for marker in ("My mix", "'save-list'", "'mix-name'", "function newCustomSet(")),
            "Only one Custom list per library is supported")
    # The chosen appearance and the simulated desktop are independent.
    def palette(text, selector):
        require(selector in text, "Missing app palette " + selector)
        block = text.split(selector, 1)[1].split("}", 1)[0]
        return {key: value.strip() for key, value in re.findall(r"--([\w-]+):\s*([^;]+)", block)}
    original = palette(gallery, "#swift-review {")
    fixed = palette(header, ".app-surface[data-appearance=dark]{")
    for old, new in (("plate", "paper"), ("chrome", "chrome"), ("tint", "link"),
                     ("selected", "sele"), ("glass", "glass"), ("popup", "glass2"),
                     ("underlay", "underlay"), ("line", "edge"), ("amber", "warn")):
        require(original[old] == fixed[new], "Wrong original Dark color for " + old)
    dark = palette(header, ":root[data-tone=dark],.app-surface[data-tone=dark]{")
    light = palette(header, ":root,.app-surface[data-tone=light]{")
    require(dark["paper"] == "#28292e" and dark["glass"] == "rgba(41,42,49,.97)"
            and light["paper"] == "#f5f5f8" and light["glass"] == "rgba(248,249,253,.954)",
            "System dark or the shared light palette changed")
    require("area.dataset.appearance=appearance.appearance" in body
            and "c.appearance==='system'?macTone():c.appearance" in body
            and "get('app')" in body and "colors/layout-side" in body,
            "Missing independent app setting or app color comparison")
    peek = body.split("function peekShortcut(", 1)[1].split("function historyStatus(", 1)[0]
    require(all(marker in peek for marker in ("S.mode==='side'", "bindings?.peek", "'Space'", "' Peek'",
                                              "aria-expanded", "peek-shortcut")) and
            "case 'toggle-peek'" in body and "peekShortcut(c,selected)" in body,
            "Expected an actionable Peek key in History and Quick strip")
    footer = body.split("function historyStatus(", 1)[1].split("function historyWindow(", 1)[0]
    require("peekShortcut(c,r)" in footer, "History must show the current Peek key")
    require("keys.actions||'⌘.'" in footer and 'status-end' in footer and 'actions-shortcut' in footer
            and "case 'row-shortcut':case 'more':" in body, "Missing lower-right row actions shortcut")
    empty = body.split("function emptyHistory(){", 1)[1].split("function historyStatus(", 1)[0]
    require(all(word in empty for word in ("No history yet", "No matching items", "S.query",
                                           "primary('Clear search and filters','clear-all-filters')")),
            "Missing distinction between an empty History and a failed search")
    for selector, rule in (("h3", "font-size:17px"), ("p", "font-size:12px"), (">svg", "width:42px")):
        tag = ".history .empty" + ("" if selector.startswith(">") else " ") + selector + "{"
        require(tag in header and rule in header.split(tag, 1)[1].split("}", 1)[0],
                "Wrong empty state metrics for " + selector)
    menu = body.split("function recordMenu(r){", 1)[1].split("function mediaPdf(", 1)[0]
    sequence = ["'paste'", "'paste-plain'", "'copy-item'", "'save-item'", "'pin-row'",
                "'edit-example'", "'item-life'", "'ask-protect'", "'transform'", "'ignore-source'",
                "'info'", "'ask-delete'"]
    positions = [menu.find(command) for command in sequence]
    require(-1 not in positions and positions == sorted(positions) and
            "[use,organize,convert,source,remove].filter(Boolean).join('<hr>')" in menu,
            "Incorrect row action order or groups")
    require("function showLifetime(" in body and "'choose-life'" in body and "'custom-life'" in body
            and "case 'item-life':showLifetime(" in body and "case 'custom-life':" in body
            and "data-change=\"item-ttl\"" not in body, "Only Custom should open an expiration form")
    require("function expirationLimit(unit)" in body and "amount>expirationLimit(unit)" in body
            and "approved.expirationLimit(m.unit)" in body and "max=\"5000\" aria-label=\"Duration\"" not in body,
            "Item expiration uses the app's one-year limit, independently of History size")
    require(all(marker in footer for marker in ("↑", "↓", "↩", "deliveryLabel(", "Numbered paste shortcuts", "'pin-row'", "'ask-delete'")) and "'more'" not in footer,
            "History needs navigation and delivery hints without a duplicate More button")
    for start, end in (("historyMenu", "command"), ("barMenu", "historyLayout")):
        menu = body.split("function " + start + "(", 1)[1].split("function " + end + "(", 1)[0]
        require("'logs'" not in menu and "'view-options'" not in menu, "Obsolete menu item in " + start)
    tour = body.split("function news(){", 1)[1].split("function aboutWindow(", 1)[0]
    require("activityTile(" in tour and "slide-choice" not in tour, "The release tour needs choice cards")
    packs = "basic code ai docs writing data design video audio media".split()
    shots = {f"{kind}-{key}" for kind in ("preset", "tools") for key in packs}
    shots.update(f"setup-{i}" for i in range(7))
    shots.update(f"slide-{i}" for i in range(6))
    shots.update("setup-mix setup-steps setup-custom setup-recording acknowledgements history-custom features logs".split())
    shots.update("multi-match only-best strip-two updates-mix setup-locked setup-delivery".split())
    shots.update("strip-narrow strip-options strip-peek list-peek peek-click-copy setup-custom-transforms".split())
    shots.update(f"guide-{i}" for i in range(7))
    shots.update("folder-default folder-unavailable".split())
    shots.update("view-layout view-rows view-content view-strip view-font".split())
    shots.update("record-" + page for page in "menu pdf movie sound editor detail ttl more options color terminal".split())
    parts = {
        "settings": "startup delivery reset",
        "capture": "limits media proxies excluded",
        "security": "recording lock expiration history",
        "transforms": "recipes format rules builtins",
        "keyboard": "keys panel",
        "permissions": "macos app protection",
    }
    shots.update(f"preferences-{tab}-{key}" for tab, options in parts.items() for key in options.split())
    shots.update(("layout-side layout-peek layout-list layout-strip skipped reminder-menu general about "
                  "sets filters transforms all-filters all-transforms filter-editor filter-code filter-limit "
                  "transform-editor transform-code save-command save-proxy save-missing save-verify "
                  "save-mixed save-secret save-confirm save-collision save-success paper").split())

    shots.add("list-wrap")
    shots.update(CLEANUP_VIEWS)
    review_images = {key for key in media if key.startswith(("light-", "dark-"))
                     and "-base-" not in key and not key.endswith("-app-icon")}
    require(review_images == {f"{theme}-{id}" for theme in ("light", "dark") for id in shots},
            "Proposal catalog is missing images or includes obsolete screenshots")

    require("history:{transform:false,edit:false,moveToSecrets:true,reveal:true,paste:true,pin:true,delete:true,location:true,more:false}" in body
            and "menu:{transform:true,edit:false,moveToSecrets:true,reveal:true,paste:true,pin:true,delete:true,location:true,more:true}" in body,
            "The History and menu presets have different defaults for More")
    require("is-pin" in body and "pin-row',r.pinned?'Unpin':'Pin'" in body and
            "pin-row',r.id,r.pinned?'Unpin':'Pin',r.pinned?'is-pin'" not in body,
            "A record ID must not replace the Pin or Unpin label or disable the pin")
    require(".layout-cards .layout-card{min-height:68px" in header and
            ".strip .strip-bank.wrapped.has-overflow" in header and "wrapFilters:false" in body and
            "proxyMedia:'All media'" in body and "approved.markdownBody" in body,
            "Incorrect layout, overflow, proxy or rendered Markdown defaults")
    require("debug-flag" in header and "debugReview?" in body and "id==='settings-wildcards'" in body
            and "S.query='text*'" in body and "'Use wildcards','wild'" not in body,
            "Release, Debug or inline wildcard controls are missing")
    def read_image(key, mime="png"):
        prefix = f"data:image/{mime};base64,"
        require(media[key].startswith(prefix), "Unexpected format " + key)
        return base64.b64decode(media[key][len(prefix):], validate=True)

    notes = (directory / "activity-design-2026-12-23.md").read_text(encoding="utf-8")
    settings = [pair for pair in pairs if pair["category"] == "Settings"]
    references = re.findall(r"^\| \[.*?\]\(compare\.html#compare/light-([a-z0-9-]+)\) \| (\d+) \|",
                            notes, re.MULTILINE)
    expected = [(pair["slug"], str(1 + len(pair.get("additional", [])))) for pair in settings]
    require(references == expected, "Settings audit does not match the comparison or its page counts")
    require(f"{len(shots)} proposed screens" in notes, "Incorrect design gallery count")
    for pack in packs:
        require(f"activities.html#set-{pack}" in notes and f"activities.html#tools-{pack}" in notes,
                "Missing activity links " + pack)
    require(read_image("original-icon") == (directory / "icon-options/paper-nest.png").read_bytes(),
            "Changed Paper Nest reference")
    native = {p["slug"]: p for p in pairs}
    seen = set()
    for theme in ("light", "dark"):
        master = read_image(theme + "-app-icon")
        require(master == (directory / "paper-nest" / f"paper-nest-{theme}.png").read_bytes(),
                "Wrong artwork " + theme)
        require(master[25] == 6 and struct.unpack_from(">II", master, 16) == (1254, 1254),
                "Incorrect master size or color type")
        seen.add(hashlib.sha256(master).digest())
        for slug in shots:
            key = theme + "-" + slug
            png = read_image(key)
            require(png.startswith(b"\x89PNG\r\n\x1a\n") and png[-8:-4] == b"IEND", "Invalid capture " + key)
            seen.add(hashlib.sha256(png).digest())
        for key in media:
            prefix = theme + "-base-"
            if key.startswith(prefix):
                record = native[key[len(prefix):]]["appearances"][theme]["native"]
                require(hashlib.sha256(read_image(key, "webp")).digest() == assets[record["asset"]][1],
                        "Mismatched native reference " + key)
    require(len(seen) == 2 * len(shots) + 2, "Repeated artwork or proposal screen")
    print(f"Verified both Paper Nest masters and {len(shots)} proposed screens per appearance.")
    design_comparison(directory, gallery, pairs, assets, page)


def verify_subjects(samples, frames, proposal, available, pairs):
    """Match the selection and ordered parts on both sides, including unavailable files."""
    primary = {}
    for pair in pairs:
        # The second History screenshot shows the selected photo after pinning.
        # Both outstanding-alert counts belong to the same History example.
        key = "pinned" if pair["slug"] == "history-after" else pair["ref"]
        primary.setdefault(key, []).extend("swift-" + part["slug"]
                                           for part in (pair, *pair.get("additional", [])))
    targets = {
        "options": "record-options",
        "proxy-settings": "preferences-capture-proxies",
        "proxy-cleanup": "preferences-capture-proxies",
        "terminal-settings": "preferences-transforms-format",
        "program": "transform-code",
        "new-transform": "transform-editor",
        "lock-settings": "preferences-security-lock",
        "expiration": "preferences-security-expiration",
        "reveal-settings": "preferences-security-lock",
        "settings-general": ("preferences-settings-startup preferences-settings-delivery "
                             "preferences-settings-reset"),
        "settings-view": "view-layout view-rows view-strip view-font",
        "settings-capture": ("preferences-capture-limits preferences-capture-proxies "
                             "preferences-capture-media preferences-capture-excluded"),
        "settings-security": ("preferences-security-recording preferences-security-lock "
                              "preferences-security-expiration preferences-security-history"),
        "settings-transforms": ("preferences-transforms-recipes preferences-transforms-format "
                                "preferences-transforms-rules preferences-transforms-builtins"),
        "settings-keyboard": "preferences-keyboard-keys extra-numbered preferences-keyboard-panel",
        "settings-permissions": "preferences-permissions-macos preferences-permissions-app",
        "settings-logs": "logs extra-logs-older",
        "alerts-history": "extra-alerts-two extra-alerts-one",
        "updates": "slide-0",
        "about": "about",
        "license": "acknowledgements",
        "mac-menu": "extra-mac-menu",
        "mac-window": "extra-mac-window",
        "font-large": "extra-font-large",
        "row-buttons": "extra-row-buttons",
        "search-options": "extra-search-options",
        "reveal": "extra-reveal",
    }
    scenes, _ = json.JSONDecoder().raw_decode(proposal.split("const matchingViews=new Set(", 1)[1])
    require(len(scenes) == len(set(scenes)) == 96, "Unexpected number of live matched states")
    require("source=approved.reference(id)" in proposal and "source.items.map(matchedItem)" in proposal,
            "The live design lost the original sample records")
    require(sum(len(case["left"]) for case in samples) == 197, "Missing a Settings or alerts page")
    for case in samples:
        key = case["id"]
        require(key == case["example"] and case["left"] == primary.get(key, ["original-" + key]),
                "Wrong reference for " + key)
        if key in targets:
            right = [k if k.startswith("extra-") else "now-" + k for k in targets[key].split()]
        else:
            right = [("match-" if key in scenes else "example-") + key]
        require(case["right"] == right, "The panels show different tasks for " + key)
        if len(right) > 1:
            require(len(case["parts"]) == len(right) and all(case["parts"]), "Missing part labels for " + key)
    expected = {
        "proxy-history": ("ref-image", "image/proxy/available"),
        "proxy-filter": ("ref-image", "image/proxy/available"),
        "proxy-menu": ("ref-image", "image/proxy/available"),
        "proxy-strip": ("ref-image", "image/proxy/available"),
        "proxy-details": ("ref-image", "image/proxy/available"),
        "proxy-tracking": ("ref-file", "file/proxy/bin"),
        "proxy-state-menu": ("ref-file", "file/proxy/bin"),
        "proxy-state-strip": ("ref-file", "file/proxy/bin"),
        "proxy-deleted": ("ref-image", "image/proxy/deleted"),
        "proxy-missing": ("ref-file", "file/proxy/unavailable"),
        "actions": ("note", "text/stored"), "details": ("note", "text/stored"),
        "mask-buttons": ("note", "text/stored"), "color": ("color", "color/stored"),
        "mixed": ("mixed", "image/stored"), "pinned": ("photo", "image/stored"),
        "no-match": ("", "no-results"), "empty": ("", "empty"),
    }
    for key, selection in expected.items():
        state = frames["match-" + key]["state"]
        require((state["selected"], state["subtype"]) == selection, "Wrong selected record for " + key)
    require(frames["match-pinned"]["state"]["selectedNumber"] == "4", "Pinning renumbered the image")
    for key in CLEANUP_VIEWS:
        require("added-" + key in available["swift"] and key in available["paper"]
                and frames["now-" + key]["url"].endswith("#" + key), "Missing cleanup example " + key)


def design_comparison(directory, gallery, pairs, assets, proposal):
    """Check all design-to-design pages, local display copies and reachable controls."""
    page = (directory / "design-compare-2026-12-23.html").read_text(encoding="utf-8")
    require('id="cr-home-design-compare" href="design-compare.html"' in gallery, "Missing comparison card")
    require("design-compare.html#diff/" in gallery and "design-compare.html#diff/" in proposal,
            "The gallery and proposal must forward the appearance")
    require((directory / "design-comparison.md").is_file(), "Missing comparison coverage notes")
    report = (directory / "design-changes.html").read_text(encoding="utf-8")
    require('id="cr-home-changes" href="design-changes.html"' in gallery
            and 'id="changes" href="design-changes.html"' in page, "Missing change list links")
    inventory = json.JSONDecoder().raw_decode(report.split('<script id="data" type="application/json">')[1])[0]
    pictures = json.JSONDecoder().raw_decode(report.split('<script id="shots" type="application/json">')[1])[0]
    require([len(g["items"]) for g in inventory["summary"]] == [5, 6, 15, 13, 11, 11],
            "Unexpected change list at the review baseline")
    require(len(inventory["shots"]) == 11 and len(pictures) == 44, "Missing original review pairs")
    for pair in inventory["shots"].values():
        for tone in ("light", "dark"):
            require(len(pair[tone]) == 2, "Incomplete review pair")
            for key in pair[tone]:
                raw = base64.b64decode(pictures[key], validate=True)
                require(hashlib.sha256(raw).hexdigest()[:20] == key, "Changed review screenshot")
                size(raw)
    require(len(inventory["filters"]) == 43 and len(inventory["transforms"]) == 37
            and len(inventory["activities"]) == 10, "Incomplete review catalogs")
    for guard in ("default-src 'none'", "connect-src 'none'", "form-action 'none'", "base-uri 'none'"):
        require(guard in page, "Missing comparison guard " + guard)
    require(not any(s in page for s in ("navigator.clipboard", "fetch(", "localStorage", "/Users/", "/private/")),
            "The comparison must stay offline")
    data = json.loads(page.split('<script id="index" type="application/json">', 1)[1].split("</script>", 1)[0])
    frames = data["frames"]
    languages = ["en", "de", "ja", "fr", "es", "zh-Hans", "ko", "ru"]
    require([choice[0] for choice in data["languages"]] == languages, "Unexpected setup languages")
    require("setupLanguagePicker()" in proposal and "data-change=\"setup-language\"" in proposal,
            "Missing wizard language picker")
    require(all("['" + code + "'," in proposal for code in languages), "Missing wizard language")
    # Check only entries in this design's wizard glossary. New English UI needs no translation pass.
    marker = "const setupTranslations="
    require(proposal.count(marker) == 1, "Missing setup translations")
    terms, _ = json.JSONDecoder().raw_decode(proposal.split(marker, 1)[1].lstrip())
    required_titles = {"Set Up CopyFrost", "Language for setup", "What do you use CopyFrost for?",
                       "Choose your History filters", "Pin your favorite transforms", "How should History look?",
                       "Capture and delivery", "Privacy and locking", "Review your setup",
                       "Continue", "Skip setup", "Finish setup", "Step {0} of 7"}
    require(required_titles <= terms.keys(), "Missing core wizard text")
    resolver = proposal.split("function setupText(source){", 1)[1].split("function setupLanguagePicker()", 1)[0]
    for guard in ("if(langIndex<0)return source", "Array.isArray(translations)", "!value.trim()",
                  "slots.length!==args.length", "n!==String(i)", "fallback||!translated.trim()?source"):
        require(guard in resolver, "Missing per-message setup fallback " + guard)
    templates = {"matches": "{0}{1}", "startCounts": "{0}{1}", "storageGuide": "{0}",
                 "proxyThreshold": "{0}"}
    for source, values in terms.items():
        require(isinstance(values, list) and len(values) == len(languages) - 1,
                "Incomplete wizard translations for " + source)
        expected = sorted(re.findall(r"\{\d+\}", templates.get(source, source)))
        for language, value in zip(languages[1:], values):
            require(isinstance(value, str) and value.strip()
                    and sorted(re.findall(r"\{\d+\}", value)) == expected,
                    f"Empty translation or changed placeholders for {source} ({language})")
    swift, earlier, colors = (data["sets"][name] for name in ("swift", "paper", "colors"))
    require(data["schema"] == 2 and 'data-tone="system"' in page and "let preference='dark'" in page
            and "palette.addEventListener('change'" in page and "slide.disabled=single()" in page
            and "cursor=[+a.step,+a.step]" in page and "cursor=[part,part]" in page,
            "The review needs Dark, automatic System, synchronized pages and single-view navigation")
    require('id="colors"' in page and 'data-base="colors"' in page and len(colors) == 24,
            "Missing app colors comparisons")
    shown = {"setup-3", "record-options", "view-layout", "slide-5"}
    require(shown <= {c["id"] for c in colors}, "Missing appearance selectors")
    for case in colors:
        key = case["id"]
        require(case["left"] == ["now-" + key] and case["right"] == ["fixed-" + key],
                "Mismatched app color example " + key)
        a, b = frames[case["left"][0]], frames[case["right"][0]]
        require(b["url"] == a["url"] and b["kind"] == "fixed" and a["topic"] == b["topic"] == key,
                "Bad appearance link " + key)
        require(a["systemDark"] != b["dark"] and (a["systemLight"] != b["light"]) == (key in shown),
                "Only appearance controls should differ in light mode for " + key)
    samples = [case for case in swift if case.get("example")]
    require(len(samples) == len({case["example"] for case in samples}) == 178, "Incomplete Swift example inventory")
    # The change list is the dated review. Later additions must leave its routes intact.
    available = {name: {r["id"] for r in rows} for name, rows in data["sets"].items()}
    require({r[0] for r in inventory["swift"]} == {case["id"] for case in samples}
            and {r[0] for r in inventory["paper"]} <= available["paper"], "The earlier review lost a screen")
    for group in inventory["summary"]:
        for shot, title, _, _, refs in group["items"]:
            require(refs and all(key in available[collection] for collection, key, _ in refs),
                    "Broken comparison link for " + title)
            require(shot == "-" or shot in inventory["shots"], "Missing earlier picture for " + title)
    print("Verified 61 earlier change descriptions, 44 review images and the complete screen lists.")
    for cases in (swift, earlier, colors):
        require(len(cases) == len({case["id"] for case in cases}), "Duplicate review link")
        for case in cases:
            left, right = case["left"], case["right"]
            require(case["note"] and (left or right), "Empty comparison " + case["id"])
            require((not left) == (case["status"] == "new") and (not right) == (case["status"] == "retired"),
                    "A one-sided screen has an unrelated partner in " + case["id"])
            require(not (left and right) or len(left) == len(right), "Different part counts for " + case["id"])
            require(all(key in frames for key in left + right), "Unlinked comparison image")
    require({k for case in swift + earlier + colors for k in case["left"] + case["right"]} == set(frames),
            "An image cannot be reached from the comparison")
    current = {key for key, f in frames.items() if f["kind"] == "main" and key.startswith("now-")}
    require(len(current) == 138 and current <= {key for case in earlier for key in case["right"]},
            "Incomplete Paper Nest gallery")
    require(len({key for case in earlier for key in case["left"]}) == 113, "Incomplete earlier proposal")
    require({r["id"] for r in earlier if r["status"] == "retired"} == {"preset-filters", "preset-transforms"},
            "Named preset replacements must remain visible")
    for case in earlier:
        key = case["id"]
        if key == "earlier-custom-time":
            require(case["left"] == ["prior-record-ttl"] and case["right"] == ["extra-custom-expiration"],
                    "Compare custom expiration to the custom form")
        else:
            require((not case["left"] or case["left"] == ["prior-" + key]) and
                    (not case["right"] or case["right"] == ["now-" + key]), "Different screens in " + key)
    require({k[6:] for k in frames if k.startswith("swift-")} == {view["slug"] for _, _, view in views(pairs)},
            "Missing a Settings continuation or reference screen")
    verify_subjects(samples, frames, proposal, available, pairs)
    for k, frame in frames.items():
        dest = frame["url"]
        if frame["kind"] == "earlier":
            require(not dest, "The archived source is a snapshot")
        else:
            require(re.fullmatch(r"(gallery|activities)\.html[?=#a-zA-Z0-9/&{}-]*", dest) is not None,
                    "Unexpected launch address " + dest)
        if k.startswith("match-"):
            require(dest.endswith("#" + k), "Mismatched example link " + k)
        if k.startswith("example-"):
            require(dest.endswith("#feature-" + k[8:]), "Mismatched retained example " + k)
    # Keep the new review notes actionable as examples are moved or renamed.
    by_case = {name: {c["id"]: c for c in rows} for name, rows in data["sets"].items()}
    live_routes = {fr["url"].partition("#")[2] for fr in frames.values()
                   if fr["url"].startswith("activities.html")}
    live_routes.update({"history", "setup"})
    for filename in ("design-refresh-2026-12-23.md", "design-comparison-2026-12-23.md"):
        contents = (directory / filename).read_text(encoding="utf-8")
        for path in re.findall(r"\]\(([^)]+)\)", contents):
            base, _, anchor = path.partition("#")
            file = base.partition("?")[0]
            if file == "../engineering/paper-nest-verification.md":
                report = directory.parent / "engineering" / "paper-nest-verification.md"
                require(anchor == "language-coverage" and report.is_file() and not report.is_symlink()
                        and "## Language coverage" in report.read_text(encoding="utf-8"),
                        "Missing language coverage section")
                continue
            require(re.fullmatch(r"[a-z0-9-]+\.(?:html|md)", file) and (directory / file).is_file(),
                    "Unknown design file " + path)
            if file == "activities.html" and anchor:
                require(anchor in live_routes, "Unlisted example " + path)
            if file == "design-compare.html" and anchor:
                section, theme, group, screen, *rest = anchor.split("/")
                require(section == "diff" and theme in {"dark", "light", "system"}
                        and screen in by_case.get(group, {}), "Unknown comparison " + path)
                if rest:
                    case = by_case[group][screen]
                    require(len(rest) in {3, 4} and rest[0] == rest[1]
                            and 1 <= int(rest[0]) <= max(len(case["left"]), len(case["right"]))
                            and rest[2] in {"pair", "audit", "slider"}, "Unknown page in " + path)
    encoded, dimensions = {}, {}
    open_tag = '/* CopyFrost gallery. Bundled WebP screenshots. */\nwindow.copyFrostFrames('
    require(set(p.stem for p in (directory / "design-frames").glob("*.js")) == set(data["packs"]),
            "Unexpected or missing screenshot pack")
    for name, pack in data["packs"].items():
        require(re.fullmatch(r"(swift|paper|earlier|samples|examples|languages|colors)-(light|dark|system)", name)
                and pack["src"] == f"design-frames/{name}.js", "Nonlocal screenshot pack")
        raw = (directory / pack["src"]).read_bytes()
        require(hashlib.sha256(raw).hexdigest() == pack["sha256"] and len(raw) == pack["bytes"],
                "Incorrect screenshot pack " + name)
        text = raw.decode("ascii")
        prefix = open_tag + json.dumps(name) + ","
        require(text.startswith(prefix) and text.endswith(");\n"), "Unexpected code in screenshot pack")
        records = json.loads(text[len(prefix):-3])
        require(len(records) == pack["count"], "Incomplete screenshot pack " + name)
        for key, payload in records.items():
            value = base64.b64decode(payload, validate=True)
            digest = hashlib.sha256(value).digest()
            require(key == digest.hex()[:20] and min(size(value)) > 0, "Invalid WebP display copy " + key)
            encoded[name, key] = digest
            dimensions[name, key] = size(value)
    for case in samples:
        if case["id"] in {"empty", "no-match", "actions", "ttl"}:
            for tone in ("light", "dark"):
                sizes = [dimensions[tuple(frames[case[side][0]][tone])] for side in ("left", "right")]
                require(sizes == [(720, 560)] * 2, "Unmatched sample dimensions for " + case["id"])
    used = set()
    proposed = json.JSONDecoder().raw_decode(proposal.split('<script id="assets" type="application/json">', 1)[1])[0]
    appearances = {"dark": "dark", "light": "light", "systemDark": "dark", "systemLight": "light"}

    def verify_image(key, frame, mode):
        ref = tuple(frame[mode])
        require(ref in encoded, "Missing frame " + key + " in " + mode)
        used.add(ref)
        if mode + "Source" in frame:
            require(re.fullmatch("[a-f0-9]{64}", frame[mode + "Source"]), "Bad PNG digest " + key)
        if key in current and not mode.startswith("system"):
            name = "fixed-" + mode + "-" + key[4:]
            if name in proposed:
                payload = base64.b64decode(proposed[name].split(",", 1)[1], validate=True)
                require(hashlib.sha256(payload).digest() == encoded[ref], "Wrong fixed appearance " + name)
            else:
                require(mode == "light" and frame["light"] == frame["systemLight"], "Missing fixed color " + key)
        if key in current and mode.startswith("system"):
            png = base64.b64decode(proposed[appearances[mode] + "-" + key[4:]].split(",", 1)[1], validate=True)
            require(frame[mode + "Source"] == hashlib.sha256(png).hexdigest(), "Stale design " + key)

    for key, frame in frames.items():
        modes = ("dark", "light") if frame["kind"] in {"earlier", "swift"} else appearances
        for mode in modes:
            verify_image(key, frame, mode)
    translated = {key for key, frame in frames.items() if "localized" in frame}
    steps = {f"now-setup-{i}" for i in range(7)}
    require(translated == steps | {"fixed-setup-3"}, "Only setup screens and their color previews are translated")
    for key in translated:
        alts = frames[key]["localized"]
        require(set(alts) == set(languages[1:]), "Missing wizard variant " + key)
        for language, example in alts.items():
            require(example["url"] == frames[key]["url"].replace("#", f"&lang={language}#"),
                    "Wrong interactive language link")
            for mode in appearances:
                verify_image(key + "-" + language, example, mode)
        for mode in appearances:
            localized = [frames[key][mode], *(ex[mode] for ex in alts.values())]
            require(len({tuple(image) for image in localized}) == len(languages),
                    "Repeated setup language on " + key + " in " + mode)
    require(used == set(encoded), "Unreferenced screenshot data")
    for _, _, view in views(pairs):
        for tone in ("light", "dark"):
            original = view["appearances"][tone]["design"]["asset"]
            snapshot = frames["swift-" + view["slug"]]
            require(encoded[tuple(snapshot[tone])] == assets[original][1], "Wrong reference for " + view["slug"])
    print(f"Verified {len(colors)} appearance comparisons and the Peek shortcut in History and Quick strip.")
    print(f"Verified {len(terms)} wizard messages, {len(languages)} languages and {len(steps)} setup steps.")
    print(f"Verified {len(samples)} Swift cases, 113 earlier and {len(current)} updated views, {len(encoded)} comparison images.")


def native_receipts(directory, evidence, data, subjects):
    """Match the current gallery to its guest inputs, successful test cases and named images."""
    def read(name):
        return json.loads((evidence / name).read_bytes())

    manifest = data["manifest"]
    proof = read("verification.json")
    inputs = (evidence / "inputs.sha256").read_bytes()
    require(proof["manifest"] == hashlib.sha256(inputs).hexdigest() == manifest
            and len(inputs.splitlines()) == proof["inputs"], "The test run and screenshots differ")
    package = read("package.json")
    require(package["manifest"] == manifest and proof["package"] == package, "Inconsistent build summary")
    for mode in ("debug", "release"):
        detail = read(mode + "-cases.json")
        summary = detail["summary"]
        require(detail["manifest"] == manifest and summary == package[mode] and summary["passed"] > 0
                and summary["failures"] == summary["skipped"] == 0, "Invalid package results for " + mode)
        suites = detail["suites"]
        require(len(suites) == summary["suites"]
                and sum(len(names) for names in suites.values()) == summary["passed"]
                and all(len(names) == len(set(names)) for names in suites.values()),
                "Package case counts differ for " + mode)
    passed = {}
    for mode in ("paper", "extended", "system"):
        detail = read("desktop-" + mode + ".json")
        summary = detail["summary"]
        passed[mode] = set(detail["cases"])
        require(detail["manifest"] == manifest and summary == proof["desktop"][mode]
                and summary["passedTests"] == summary["totalTestCount"] == len(detail["cases"]) == len(passed[mode])
                and passed[mode] and summary["failedTests"] == summary["skippedTests"] == 0,
                "Invalid desktop results for " + mode)
    require(passed["paper"].isdisjoint(passed["extended"])
            and passed["system"] <= passed["paper"] | passed["extended"], "Unexpected desktop selection")
    comparison = proof["comparison"]
    require(comparison["fixtureBundle"] == data["fixtureBundle"]
            and comparison["fixtureExecutable"] == data["fixtureExecutable"]
            and comparison["matchedStates"] == data["parts"] and comparison["nativeSources"] == data["captures"]
            and comparison["matchedViews"] == data["paired"]
            and comparison["assets"]["compare.html"] == hashlib.sha256((directory / "compare-2026-12-23.html").read_bytes()).hexdigest(),
            "Evidence belongs to another comparison")
    batches = comparison["sourceBatches"].values()
    require(sum(batch["photos"] for batch in batches) == data["captures"]
            and all((v["fixtureBundle"], v["fixtureExecutable"]) ==
                    (data["fixtureBundle"], data["fixtureExecutable"]) for v in batches),
            "A screenshot batch used a different test application")
    reading = read("controls-reading.json")
    require(reading["manifest"] == manifest and len(reading["summary"]) == data["captures"],
            "Incomplete checks of the guest images")
    recognized = {item["image"]: item for item in reading["summary"]}
    by_mode = {"dark": "dk", "light": "lt", "systemDark": "sd", "systemLight": "sl"}
    references = 0
    for key, frame in data["frames"].items():
        if frame.get("matchedChoice"):
            for tone, short in by_mode.items():
                filename = "paired-live-" + short + "-" + key.removeprefix("now-") + ".png"
                raw = (evidence / "matching-design" / filename).read_bytes()
                require(hashlib.sha256(raw).hexdigest() == frame[tone + "Source"],
                        "Changed design with matched choices " + filename)
                references += 1
        if key in subjects:
            for tone, audit in frame["evidence"].items():
                result = recognized[audit["capture"] + ".png"]
                require(result["digest"] == frame[tone + "Source"] and not result["possibleLoading"]
                        and not result["unreadable"], "Image needs further inspection " + audit["capture"])
        if key in subjects and frame["surface"] == "attachment":
            for tone, audit in frame["evidence"].items():
                name = audit["case"].removesuffix("()")
                suite = "system" if tone.startswith("system") else (
                    "extended" if name.startswith("HistoryPanelSmokeTests/") else "paper")
                require(name in passed[suite], "No successful desktop case for " + audit["capture"])
    require(references == comparison["matchedDesignSources"], "Unexpected matched design references")
    languages = read("english-observations.json")
    locales = {"de", "ja", "fr", "es", "zh-Hans", "ko", "ru", "it", "zh-Hant", "pt", "nl"}
    observed = languages["observed"]
    require(languages["manifest"] == manifest and languages["host"] == data["fixtureBundle"]
            and set(observed) == locales | {"en", "pl"}, "Incomplete native language preference checks")
    with (evidence / "language-coverage.csv").open(newline="", encoding="utf-8") as file:
        coverage_rows = list(csv.DictReader(file))
    require(coverage_rows and all(row["Source"] == "en" and row["Location"] and
            all(row[lang] == "deferred · English" for lang in locales) for row in coverage_rows),
            "Missing per-element translation deferrals")
    terms = sorted({row["English source candidate"] for row in coverage_rows})
    digest = hashlib.sha256(json.dumps(terms, ensure_ascii=False).encode()).hexdigest()
    for lang, observation in observed.items():
        labels = observation["compiled"]
        require(observation["reportedLanguage"] == observation["preference"] == lang
                and labels == observed["en"]["compiled"] and len(labels["guideHeadings"]) == 7
                and labels["guideHeadings"][1] == "Choose your History filters"
                and labels["updateTitles"][3] == "Save to File" and "Activity sets" in labels["settings"]
                and labels["customExpiry"][-1] == "Never" and labels["filters"][1] == "Proxies",
                "Changed native fallback sample " + lang)
        require(observation["englishSHA"] == digest and observation["fallbackChecks"] == 4 * len(terms)
                and len(observation["bundles"]) == 4
                and all(v == ["en"] for v in observation["bundles"].values()), "Resource scope differs " + lang)
        words = observation["screenWords"]
        require({"row buttons", "move to secrets", "go to folder", "paste on click"} <= set(words["view"])
                and {"set up copyfrost", "skip setup", "continue", "what do you use copyfrost for"} <= set(words["guide"]),
                "Missing visible English controls " + lang)
        for surface in ("view", "guide"):
            filename = "language-" + lang.lower() + "-" + surface + ".png"
            photo = evidence / "english-native" / filename
            require(hashlib.sha256(photo.read_bytes()).hexdigest() == observation["images"][filename]["sha256"],
                    "Changed English fallback window " + filename)
    wizard = read("wizard-fallback.json")
    require(wizard["source"] == hashlib.sha256((directory / "activities-2026-12-23.html").read_bytes()).hexdigest()
            and wizard["current"] and all(wizard["current"].values()) and not wizard["prior"]["blank"]
            and wizard["prior"]["neighbor-after"], "Unverified per-message wizard fallback")
    guide = read("prototype-fallback.json")
    expected = {"step-" + tag + "-" + str(i) for tag in
                ("en", "de", "ja", "fr", "es", "zh-hans", "ko", "ru") for i in range(7)}
    require(expected <= {row["step"] for row in guide if not row["errors"]}, "Missing wizard language step")
    print(f"Verified {len(coverage_rows)} source occurrences and {len(observed)} language preferences.")
    timing = read("video-readiness.json")
    require(timing["manifest"] == manifest, "Movie test results came from a different build")
    starts = timing["measurements"]["player-probe"]
    require(all(v["manifest"] == manifest and any(step.startswith("Reader closed")
                for step in v["results"]["muted"]) for v in starts.values())
            and set(starts) == {"slow-current", "refreshed-guest"},
            "Missing player cleanup evidence")
    media = read("media-regions.json")
    require(media["manifest"] == manifest and len(media["checks"]) == 4 * 24,
            "Incomplete checks of the media previews")
    for filename, result in media["checks"].items():
        require(result["complete"] and recognized[filename]["digest"] == result["sha256"],
                "Media preview has not finished rendering " + filename)
    buttons = read("popover-buttons.json")
    require(buttons["manifest"] == manifest, "Popover geometry came from a different build")
    for tone in by_mode:
        for subject in ("note-info", "audio-info", "reference-info"):
            filename = tone.lower() + "-" + subject + ".png"
            dimensions = buttons["checks"][filename]
            x, y, w, h = dimensions["buttonPixels"]
            width, height = dimensions["windowPixels"]
            require([width, height] == data["frames"]["native-" + subject]["evidence"][tone]["size"]
                    and abs(w - 144) <= 6 and abs(h - 56) <= 6
                    and x >= 0 and y >= 0 and width - x - w >= 28 and height - y - h >= 28,
                    "Clipped or resized Done button " + filename)
    checks = {c["name"]: c for c in comparison["webKitChecks"]}
    for group, receipt in checks.items():
        require(re.fullmatch(r"[a-z0-9-]+", group) and receipt["page"] in
                {"compare.html", "activities.html", "design-compare.html", "gallery.html"},
                "Invalid WebKit check name")
        checked = evidence / (group + ".json")
        require(comparison["assets"][receipt["page"]] == receipt["sourceDigest"]
                and hashlib.sha256(checked.read_bytes()).hexdigest() == receipt["resultDigest"]
                and len(read(group + ".json")) == receipt["states"], "Changed WebKit result " + group)
        if receipt["screenshots"]:
            album = evidence / ("matching-design" if group.startswith("paired-live-") else "web-checks")
            inventory = (album / (group + ".images")).read_bytes()
            require(hashlib.sha256(inventory).hexdigest() == receipt["imageIndexDigest"],
                    "Changed WebKit image index " + group)
            photos = json.loads(inventory)
            require(len(photos) == receipt["screenshots"], "Missing WebKit snapshot " + group)
            for name, digest in photos.items():
                require(re.fullmatch(r"[a-z0-9-]+[.]png", name) and name.startswith(group + "-")
                        and hashlib.sha256((album / name).read_bytes()).hexdigest() == digest,
                        "Changed WebKit image " + name)
    coverage = {"native-check-": data["parts"], "native-design-": comparison["additionalDesignOnlyStates"]}
    for prefix, total in coverage.items():
        for tone in by_mode:
            name = prefix + tone.lower()
            samples = read(name + ".json")
            require(checks[name]["sourceDigest"] == comparison["assets"]["compare.html"]
                    and checks[name]["states"] == len(samples) == total
                    and all(not row["errors"] for row in samples), "Incomplete WebKit coverage " + name)
    require(checks["native-navigation"]["states"] > 0
            and all(not row["errors"] for row in read("native-navigation.json")), "Unverified desktop navigation")
    print("Verified guest inputs, package and desktop cases, popover bounds and offline WebKit coverage.")


def current_native(directory, gallery, earlier, evidence=None):
    """Check all independent screen subjects, appearances, captures and Settings positions."""
    page = (directory / "compare-2026-12-23.html").read_text(encoding="utf-8")
    for marker in ('id="screenList"', 'id="reference"', 'id="partbar"', 'id="archive"',
                   'data-tone="dark"', 'data-tone="light"', 'data-tone="system"',
                   'data-mode="slider"', 'data-mode="audit"', "connect-src 'none'", "default-src 'none'"):
        require(marker in page, "Missing comparison control " + marker)
    require(not re.search(r'(?:src|href)\s*=\s*["\'](?:https?:|//|file:)', page, re.I)
            and all(pattern not in page for pattern in ("/Users/", "/private/tmp/", "navigator.clipboard", "fetch(")),
            "Comparison must stay local and use synthetic data")
    tag = '<script id="index" type="application/json">'
    require(page.count(tag) == 1, "Missing comparison index")
    data = json.loads(page.split(tag, 1)[1].split("</script>", 1)[0])
    reference = json.loads((directory / "design-compare-2026-12-23.html").read_text(encoding="utf-8")
                           .split(tag, 1)[1].split("</script>", 1)[0])
    manifest = data["manifest"]
    require(data["schema"] == 2 and re.fullmatch("[0-9a-f]{64}", manifest), "Invalid Swift manifest")
    entries, frames = data["entries"], data["frames"]
    cases = {e["id"]: e for e in entries}
    require(len(entries) == len(cases), "Duplicate desktop case")
    # Keep the reviewed task and record mapping separate from the rendered
    # index. Exchanging two intact screenshots must fail even if their hashes,
    # sizes, test identifiers and corresponding appearance labels are valid.
    with (directory / "native-pairs-2026-12-23.csv").open(newline="", encoding="utf-8") as file:
        specifications = list(csv.DictReader(file))
    approved = {(row["Screen ID"], row["Part"]): row for row in specifications}
    require(len(approved) == len(specifications), "Duplicate reviewed comparison")
    for item in entries:
        for i, subject in enumerate(item["right"]):
            address = (item["id"], str(i + 1))
            row = approved.pop(address, None)
            require(row and i < len(item["left"]) and item["left"][i] == row["Design"]
                    and subject == "native-" + row["Swift capture"]
                    and item["title"] == row["Screen"] and (item["parts"] or [""])[i] == row["Section"],
                    "Changed design or native subject for " + item["id"] + " part " + address[1])
    require(not approved, "A reviewed desktop comparison is missing")
    require("history-before" in cases and entries[0]["id"] == "history-before", "Missing default History")
    require(all(x["slug"] in cases or x["slug"] in data["aliases"] for x in earlier),
            "An archived link has no destination")
    for alias, (target, page_number) in data["aliases"].items():
        require(re.fullmatch(r"[a-z0-9-]+", alias) and alias not in cases and target in cases and
                1 <= page_number <= len(cases[target]["left"]), "Invalid comparison alias " + alias)
    images, source_files = {}, set()
    new_packs = set()
    for name, pack in data["packs"].items():
        require(re.fullmatch(r"[a-z0-9-]+", name), "Invalid asset name")
        src = pack["src"]
        if src == f"native-frames/{name}.js":
            new_packs.add(name)
        else:
            require(src == f"design-frames/{name}.js" and reference["packs"].get(name) == pack,
                    "Unknown design resource " + src)
        path = directory / src
        require(not path.is_symlink() and path.resolve().parent.parent == directory.resolve(), "Unexpected resource")
        raw = path.read_bytes()
        require(hashlib.sha256(raw).hexdigest() == pack["sha256"] and len(raw) == pack["bytes"],
                "Changed asset " + name)
        prefix = '/* CopyFrost gallery. Bundled WebP screenshots. */\nwindow.copyFrostFrames(' + json.dumps(name) + ','
        text = raw.decode("ascii")
        require(text.startswith(prefix) and text.endswith(");\n"), "Unsafe screenshot pack " + name)
        assets = json.loads(text[len(prefix):-3])
        require(len(assets) == pack["count"], "Image count mismatch")
        for key, encoded in assets.items():
            body = base64.b64decode(encoded, validate=True)
            require(hashlib.sha256(body).hexdigest()[:20] == key, "Changed image " + key)
            images[name, key] = size(body)
    require(new_packs == {p.stem for p in (directory / "native-frames").glob("*.js")},
            "Unreferenced native screenshot bundle")
    tones = ("light", "dark", "systemLight", "systemDark")
    touched, subjects, linked = set(), set(), set()
    pair_count = parts = 0
    for case in entries:
        slug = case["id"]
        left, right = case["left"], case["right"]
        require(left and len(left) == len(set(left)), "Repeated design " + slug)
        require(bool(right) == (case["status"] != "unpaired") and
                (not right or len(left) == len(right)), "Missing matched subject " + slug)
        require(len(left) == 1 or len(case["parts"]) == len(left), "Incomplete control labels " + slug)
        require(case["title"] and case["group"] and case["note"] and re.fullmatch("[a-z0-9-]+", slug),
                "Missing comparison description " + slug)
        if not right:
            require(case.get("context"), "A design-only state must explain the difference " + slug)
            if case.get("related"):
                require(cases.get(case["related"], {}).get("right"), "Invalid related comparison " + slug)
        if right:
            pair_count += 1
            parts += len(right)
        for key in left:
            original = reference["frames"][key]
            current = frames[key]
            require(current["url"].startswith("activities.html?") and current["kind"] != "native",
                    "Incorrect prototype link " + key)
            for tone in tones:
                if current.get("matchedChoice"):
                    require("&example=desktop#" in current["url"] and current[tone][0].startswith("reference-"),
                            "Missing matched controls " + key)
                else:
                    require(original[tone] == current[tone], "Design differs from the accepted board " + key)
        for key in right:
            native = frames[key]
            require(key.startswith("native-") and native["kind"] == "native" and key not in subjects,
                    "Unrelated or repeated native screen " + key)
            subjects.add(key)
            require(native["light"] != native["dark"], "Crossed Light and Dark " + key)
            for tone in tones:
                result = native["evidence"][tone]
                direct = native["surface"] == "guest-window"
                require(direct == ("rect" in result) and direct != ("case" in result),
                        "Unidentified surface " + key)
                if direct:
                    x, y, w, h = result["rect"]
                    dx, dy = result["display"]
                    require(x >= -1 and y >= -1 and x+w <= dx+1 and y+h <= dy+1, "Offscreen capture " + key)
                expected = tone.lower()
                require("shared" not in result, "Each native appearance needs a distinct capture")
                capture = result["capture"]
                require(capture == expected + "-" + key[7:], "Mismatched subject or theme " + key)
                source_files.add(capture)
                require(tuple(result["size"]) == images[tuple(native[tone])], "Rescaled window " + key)
                if key[7:] in {"note-info", "audio-info", "reference-info", "protected-info",
                               "image-info", "video-info", "pdf-info"}:
                    width, height = result["size"]
                    require(not direct and 640 <= width <= 712 and 320 <= height <= 1100,
                            "Item details must show the entire popover on its own " + capture)
                if evidence is not None:
                    path = evidence / "windows" / (capture + ".png")
                    require(hashlib.sha256(path.read_bytes()).hexdigest() == native[tone + "Source"],
                            "Native source changed " + capture)
        for key in left + right:
            linked.add(key)
            for tone in tones:
                ref = tuple(frames[key][tone])
                require(ref in images and re.fullmatch("[0-9a-f]{64}", frames[key][tone+"Source"]),
                        "Missing appearance " + key)
                touched.add(ref)
        if case["status"] == "scroll":
            for tone in tones:
                bottom = 0
                for key in right:
                    x, y, width, height, total, offset, maximum = frames[key]["evidence"][tone]["scroll"]
                    require(0 <= offset <= bottom + 1 and bottom <= offset+height and
                            abs(total-height-maximum) <= 2, "Settings gap " + slug)
                    bottom = offset + height
                require(bottom >= total-1, "Truncated Settings " + slug)
    for name, state in {"proxy-history-all": "allProxies", "proxy-history-proxyfilter": "filterProxies",
                        "proxy-history-bin": "inBin", "proxy-history-deleted": "deleted",
                        "proxy-history-unavailable": "unavailable", "media-strip-four": "fourth",
                        "media-strip-statuses": "stripStatus", "editable-file-txt": "plainFile"}.items():
        for tone in tones:
            require(frames["native-" + name]["evidence"][tone].get("selected") == state,
                    "Unexpected fixture selection " + name)
    for slug in ("basic", "code", "ai", "docs", "writing", "data", "design", "video", "audio", "media"):
        key = "native-history-set" + slug
        expected = "set" + ("AI" if slug == "ai" else slug.title())
        for tone in tones:
            require(frames[key]["evidence"][tone].get("selected") == expected, "Wrong activity " + slug)
    require(set(frames) == linked and len(source_files) == data["captures"] == 4 * parts,
            "Incomplete comparison data or reused capture")
    # Both directions must select the same state and scroll section. The two
    # retired presets have no live counterpart and must not open generic History.
    shown = {k for e in entries for k in e["left"]}
    expected = {k for source in ("swift", "paper") for e in reference["sets"][source] for k in e["right"]}
    duplicates = data.get("duplicates", {})
    require(shown.isdisjoint(duplicates), "Repeated desktop comparison")
    for alias, original in duplicates.items():
        a, b = reference["frames"][alias], reference["frames"][original]
        require(original in shown and a["state"]["selected"] and a["state"] == b["state"]
                and all(a[t + "Source"] == b[t + "Source"] for t in tones),
                "A reference alias must match the selected item and all four captures " + alias)
    require(shown | duplicates.keys() == expected, "The native board must account for every current design state")
    expected_routes = set()
    for collection, source in reference["sets"].items():
        for origin in source:
            route = "ref-" + collection + "-" + origin["id"]
            targets = origin["left" if collection == "colors" else "right"]
            if not targets:
                continue
            expected_routes.add(route)
            actual = data["routes"].get(route, [])
            require(len(targets) == len(actual), "Incomplete route " + route)
            for key, (destination, part) in zip(targets, actual):
                require(destination in cases and 0 < part <= len(cases[destination]["left"])
                        and cases[destination]["left"][part - 1] == duplicates.get(key, key),
                        "Misdirected link " + route)
    require(expected_routes == set(data["routes"]), "Unknown design comparison route")
    origins = {name + "/" + c["id"]: c["left" if name == "colors" else "right"]
               for name, catalog in reference["sets"].items() for c in catalog}
    for entry in entries:
        require(len(entry["comparisonLinks"]) == len(entry["left"]), "Missing return link " + entry["id"])
        for key, (route, part) in zip(entry["left"], entry["comparisonLinks"]):
            require(route in origins and 0 < part <= len(origins[route]) and origins[route][part - 1] == key,
                    "Return link opens a different task " + key)
        for key in entry["right"]:
            native = frames[key]
            for tone in tones:
                require([2 * n for n in native["points"][tone]] == native["evidence"][tone]["size"],
                        "Wrong point scale " + key)
    require({v for v in images if v[0] in new_packs} <= touched, "Unused native image")
    require(pair_count == data["paired"] and parts == data["parts"] and parts >= 150,
            "Incomplete comparison catalog")
    require(all(cases[k+str(i)]["right"] for k, n in (("setup-", 7), ("slide-", 6)) for i in range(n)),
            "A guide step has no corresponding native window")
    for tone in tones:
        for prefix, total in (("setup-", 7), ("slide-", 6)):
            guide = [frames["native-" + prefix + str(i)]["evidence"][tone]["size"] for i in range(total)]
            require(all(abs(w - guide[0][0]) <= 2 and abs(h - guide[0][1]) <= 2 for w, h in guide),
                    "Guide size changed while advancing " + prefix + tone)
        for key in ("strip-options", "item-expiration"):
            w, h = frames["native-" + key]["evidence"][tone]["size"]
            require(w < 1000 and h < 920, "The comparison needs the menu or sheet alone " + key)
        require(frames["native-cleanup-range"]["evidence"][tone]["size"] ==
                frames["native-cleanup-initial"]["evidence"][tone]["size"], "Mismatched cleanup window")
    require(f'id="cr-compare-link" href="compare.html">Compare <span>{pair_count}</span>' in gallery,
            "The original Swift navigation must link to the current comparison count")
    require(f"{pair_count} screens" in gallery and f"{parts} matched" in gallery,
            "Gallery counts do not match the desktop board")
    if evidence is not None:
        native_receipts(directory, evidence, data, subjects)
    print(f"Verified {pair_count} desktop comparisons, {parts} paired states and {len(source_files)} source images.")


def check(directory, evidence=None, native_evidence=None):
    gallery = (directory / "gallery-2026-12-23.html").read_text(encoding="utf-8")
    icon_proposals(directory, gallery)
    comparison = (directory / "compare-2026-12-20.html").read_text(encoding="utf-8")
    for marker in ('id="cr-pairs"', 'id="cr-comparison-section"', 'id="cr-pair-data"', 'id="cr-shot-'):
        require(marker not in gallery, "Comparison payload present in Swift review")
    for marker in ('id="cr-home-compare"', 'id="cr-compare-link"', 'id="cr-viewer-compare"',
                   "compare.html#compare/", "location.replace('compare.html#compare/"):
        require(marker in gallery, "Missing comparison link or redirect " + marker)
    for marker in ('href="gallery.html#home"', 'id="reviewLink"', 'gallery.html#swift-review/example/',
                   'id="pageSteps"', 'id="continuations"', 'id="related"',
                   'data-choice="light"', 'data-choice="dark"', "default-src 'none'", "img-src data:"):
        require(marker in comparison, "Missing navigation or offline guard " + marker)
    require(not re.search(r'(?:src|href)\s*=\s*["\'](?:https?:|//|file:)', comparison, re.I),
            "Only bundled screenshots and relative crosslinks are allowed")
    require("/Users/" not in comparison and "/private/" not in comparison, "Local path in the review")
    records = re.findall(r'<script type="application/json" id="cr-pair-data">(.*?)</script>', comparison, re.S)
    require(len(records) == 1, "Missing or duplicate screen list")
    pairs = json.loads(records[0])
    require(len(pairs) == 79 and len({p["category"] for p in pairs}) == 7, "Unexpected catalog")
    slugs = [p["slug"] for p in pairs]
    require(len(slugs) == len(set(slugs)), "Duplicate screen")
    links = json.JSONDecoder().raw_decode(gallery.split("const comparisonExamples=", 1)[1])[0]
    require(links == {p["slug"]: p["ref"] for p in pairs}, "Gallery and comparison indexes differ")
    capture = re.compile(r'<script type="application/octet-stream" id="(cr-shot-[a-z0-9-]+)">([^<]*)</script>')
    assets = {}
    for match in capture.finditer(comparison):
        name = match[1]
        require(name not in assets, "Duplicate " + name)
        data = base64.b64decode("".join(match[2].split()), validate=True)
        assets[name] = (size(data), hashlib.sha256(data).digest())
    frames = list(views(pairs))
    require(len(frames) == len({p["slug"] for _, _, p in frames}) == 97, "Missing or duplicate views")
    controls = {"strip-sparse", "font-history", "font-large", "capture-legacy", "capture-folders",
                "secret-visible", "animation-hints", "settings-search", "editor-error"}
    require(controls <= set(slugs), "Missing control comparison")
    offsets = json.JSONDecoder().raw_decode(gallery.split("const comparisonOffsets=", 1)[1])[0]
    expected = set()
    for i, p in enumerate(pairs):
        require(p["i"] == i and p["note"] and p["context"], "Invalid notes or index")
        require(all(re.fullmatch(r"[a-z0-9-]+", p[k]) for k in ("ref", "slug")), "Invalid anchor")
        extras = p.get("additional", [])
        if extras:
            require(p["slug"].startswith("settings-") and p["firstTitle"], "Missing Settings heading")
            selected = offsets[p["slug"]]
            require(len(selected) == len(extras) + 1 and selected[0] == 0 and selected == sorted(set(selected)),
                    "Missing gallery section links for " + p["slug"])
    for parent, index, p in frames:
        i = parent["i"]
        require(p["title"] and re.fullmatch(r"[a-z0-9-]+", p["slug"]), "Invalid view")
        require(set(p["appearances"]) == {"dark", "light"}, "Incomplete theme coverage")
        for side in ("design", "native"):
            hashes = set()
            for theme in ("light", "dark"):
                record = p["appearances"][theme][side]
                name = f"cr-shot-{theme}-{i}-{side}"
                if index > 1:
                    name += f"-p{index}"
                require(record["asset"] == name, "Crossed theme or screen " + name)
                require(name in assets, "Missing " + name)
                expected.add(name)
                (width, height), digest = assets[name]
                require([width / 2, height / 2] == record["size"], "Incorrect scale " + name)
                if index == 1:
                    expected.add(name + "-thumb")
                    (small_width, small_height), _ = assets[name + "-thumb"]
                    require(small_width == 540 and abs(small_height - height * small_width / width) <= 1,
                            "Thumbnail distortion " + name)
                hashes.add(digest)
            require(len(hashes) == 2, "Duplicated appearance " + p["slug"] + " " + side)
    require(expected == set(assets), "Unreferenced image data")
    activity_proposal(directory, gallery, pairs, assets)
    current_native(directory, gallery, pairs, native_evidence)
    if evidence is not None:
        originals(evidence, pairs, assets, comparison)
    print(f"Verified the Dec 20 archive of {len(pairs)} screens with {len(frames)} views per theme and {len(assets)} full-size and overview images.")
    print("Both pages link to the same screens. Desktop interaction requires separate native tests.")


if __name__ == "__main__":
    options = argparse.ArgumentParser(description=__doc__)
    options.add_argument("--evidence", type=Path, help="Local folder containing the PNGs and verification receipts")
    options.add_argument("--native-evidence", type=Path, help="Local CopyFrost report or an earlier Paper Nest report")
    options.add_argument("--paper-evidence", type=Path, help="Optional dated Paper Nest report alongside current evidence")
    args = options.parse_args()
    try:
        base = Path(__file__).resolve().parent
        current = args.native_evidence
        earlier = args.paper_evidence
        if current and not (current / "copyfrost.json").exists():
            require((current / "summary.json").exists() or (current / "receipt.json").exists()
                    or (current / "verification.json").exists(), "Missing comparison evidence")
            earlier, current = current, None
        print("Checking the dated CopyFrost and Paper Nest archives.")
        check(base, args.evidence, earlier)
        runpy.run_path(str(base / "frost/verify.py"))["check"](base, size, current)
    except (OSError, ValueError, LookupError, TypeError, StopIteration, AssertionError, struct.error) as error:
        sys.exit("Review check failed. " + str(error))
