#!/usr/bin/env python3
# Copyright (C) 2026 CopyNest.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check the local design, app comparison and icon review without launching an app or a browser."""

import argparse
import base64
import hashlib
import json
from pathlib import Path
import re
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
    expected = {"paper-nest", "double-c", "bluebird", "secure-stack"}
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
    print("Verified four local icon originals, their previews and generation notes.")


def check(directory, evidence=None):
    gallery = (directory / "gallery.html").read_text(encoding="utf-8")
    icon_proposals(directory, gallery)
    comparison = (directory / "compare.html").read_text(encoding="utf-8")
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
    if evidence is not None:
        originals(evidence, pairs, assets, comparison)
    print(f"Verified {len(pairs)} screens with {len(frames)} views per theme and {len(assets)} full-size and overview images.")
    print("Both pages link to the same screens. Desktop interaction requires separate native tests.")


if __name__ == "__main__":
    options = argparse.ArgumentParser(description=__doc__)
    options.add_argument("--evidence", type=Path, help="Local folder containing the PNGs and verification receipts")
    try:
        check(Path(__file__).resolve().parent, options.parse_args().evidence)
    except (OSError, ValueError, LookupError, TypeError, struct.error) as error:
        sys.exit("Review check failed. " + str(error))
