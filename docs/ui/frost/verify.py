# Copyright (C) 2026 CopyNest.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Validate the latest CopyFrost pages and optional synthetic guest receipts without opening windows."""
import ast
import base64
import csv
from collections import Counter
import hashlib
from html.parser import HTMLParser
import json
from pathlib import Path
import re
import runpy
import struct
from urllib.parse import unquote, urlsplit

TONES = ("light", "dark", "systemLight", "systemDark")
LOCALES = ("de", "ja", "fr", "es", "zh-Hans", "ko", "ru", "it", "zh-Hant", "pt", "nl")
CAPTURE_INDEX = '<script id="index" type="application/json">'
IMAGE_INDEX = '<script id="assets" type="application/json">'


def require(value, message):
    if not value:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def read(path):
    require(path.is_file() and not path.is_symlink() and path.resolve() == path, "Missing or linked file " + path.name)
    return path.read_bytes()


def load(path):
    return json.loads(read(path))


def data_section(page, marker):
    require(page.count(marker) == 1, "Missing or duplicate data manifest")
    first, rest = page.split(marker)
    payload, last = rest.split("</script>", 1)
    return first + last, json.loads(payload)


class Links(HTMLParser):
    def __init__(self):
        super().__init__()
        self.values = []
        self.ids = set()

    def handle_starttag(self, name, attrs):
        attrs = dict(attrs)
        if "id" in attrs:
            self.ids.add(attrs["id"])
        for field in ("href", "src", "poster"):
            if not attrs.get(field):
                continue
            url = attrs[field]
            if not url.startswith(("#", "data:", "blob:")):
                self.values.append(url)


def links(ui, name, page):
    parsed = Links()
    parsed.feed(page)
    for url in set(parsed.values):
        target = urlsplit(url)
        if name == "copyfrost.html" and url in ("https://github.com/VirtualVFix/CopyNest",
                                                "https://github.com/VirtualVFix/CopyNest#readme"):
            continue
        require(not target.scheme and not target.netloc and not target.path.startswith("/"),
                "Unexpected external or absolute resource on " + name)
        file = ui / unquote(target.path)
        require(file.resolve().is_relative_to(ui.parent.parent) and file.is_file() and not file.is_symlink(),
                "Missing local URL on " + name + " · " + url[:128])
    require(not any(leak in page for leak in ("/Users/", "/private/tmp/", "file:///", "navigator.clipboard", "fetch(")),
            "A review page contains a private path or a network/clipboard call")
    return len(set(parsed.values))


def notes(ui, design, app):
    root = ui.parent.parent
    files = ("README.md", "docs/ui-design.md", "docs/ui/frost/README.md", "docs/ui/copyfrost-notes.md",
             "docs/ui/activity-design.md", "docs/ui/copyfrost-corrections.md", "docs/ui/design-comparison.md", "docs/ui/design-refresh.md",
             "docs/ui/ui-tech-spec.md", "docs/ui/swift-review-notes.md", "docs/engineering/copynest-tests.md",
             "docs/engineering/copynest-tart.md", "docs/engineering/copyfrost-plan.md",
             "docs/engineering/copyfrost-verification.md", "docs/engineering/native-verification.md",
             "docs/engineering/signed-build.md")
    native_paths = {e["id"] for e in app["entries"]} | app["aliases"].keys() | app["routes"].keys()
    groups = {name: {e["id"] for e in rows} for name, rows in design["sets"].items()}
    reference = {"activities.html", "activities-2026-12-23.html", "gallery.html"}
    for board in (design, app):
        for frame in board["frames"].values():
            for record in (frame, *frame.get("localized", {}).values()):
                if record.get("url"):
                    address = urlsplit(record["url"])
                    require(address.path in reference and not address.scheme and not address.netloc
                            and re.fullmatch(r"[a-zA-Z0-9/_{}-]+(?:[?][a-zA-Z0-9_=&-]+)?", address.fragment),
                            "Unexpected launch address " + record["url"][:108])
    for name in files:
        page = root / name
        for link in re.findall(r"\]\(([^)\s]+)\)", read(page).decode()):
            url = urlsplit(link)
            if url.scheme or not url.path:
                continue
            path = (page.parent / unquote(url.path)).resolve()
            require(path.is_relative_to(root) and path.exists(), "Missing link in " + name + " · " + link[:128])
            if not url.fragment:
                continue
            if path.name == "design-compare.html" and url.fragment.startswith("diff/"):
                _, theme, base, slug, *_ = url.fragment.partition("?")[0].split("/")
                require(theme in {"light", "dark", "system"} and slug in groups.get(base, ()),
                        "Missing design change " + link)
            if path.name == "compare.html" and url.fragment.startswith("compare/"):
                _, subject, *_ = url.fragment.partition("?")[0].split("/")
                tone, _, key = subject.partition("-")
                require(tone in {"light", "dark", "system"} and key in native_paths, "Missing desktop link " + link)


def art(ui, media):
    root = ui.parent.parent
    reference = (ui / "frost/reference.sha256").read_text(encoding="utf-8").splitlines()
    require(len(reference) == 17, "The complete accepted reference is required")
    # The concept page can evolve independently. Verify the three text inputs as
    # supplied for this build and check the artwork directly against the same manifest.
    originals = {"docs/ui/" + name for name in ("copyfrost.html", "brand-preview.js", "brand-preview.css")}
    seen = set()
    for item in reference:
        digest, relative = item.split("  ", 1)
        require(relative not in seen and (relative in originals or
                re.fullmatch(r"docs/ui/copyfrost/[a-z-]+[.]png", relative)), "Invalid reference path " + relative)
        seen.add(relative)
        source = ui / "frost/accepted" / (Path(relative).name + ".txt") if relative in originals else root / relative
        require(sha(read(source)) == digest, "Changed reference input " + relative)
    require(originals <= seen, "Incomplete original concept sources")
    folder = root / "Sources/CopyNestApp/Resources/Assets.xcassets"
    sizes = set()
    for entry in load(folder / "AppIcon.appiconset/Contents.json")["images"]:
        width = int(entry["size"].split("x")[0])
        scale = int(entry["scale"][0])
        require(entry["idiom"] == "mac" and entry["size"] == f"{width}x{width}"
                and entry["filename"] == f"icon-{width}x{width}@{scale}x.png", "Invalid Finder entry")
        png = read(folder / "AppIcon.appiconset" / entry["filename"])
        require(struct.unpack(">II", png[16:24]) == (width * scale,) * 2 and png[25] == 6, "Incorrect icon size")
        sizes.add((width, scale))
    require(sizes == {(w, s) for w in (16, 32, 128, 256, 512) for s in (1, 2)}, "Incomplete Finder icon set")
    for tone in ("light", "dark"):
        for stem, suffix in (("PaperFox", "paper-fox"), ("IceFold", "app-icon")):
            key = stem + tone.title()
            master = read(folder / (key + ".imageset") / (key + ".png"))
            payload = media[tone + "-" + suffix]
            require(payload.startswith("data:image/png;base64,") and
                    base64.b64decode(payload.split(",", 1)[1], validate=True) == master,
                    "The app and design use different " + key + " artwork")
            if stem == "PaperFox":
                require(master == read(ui / "copyfrost" / ("folded-tail-" + tone + ".png")),
                        "Mismatched Paper Fox reference")
    require(media["dark-app-icon"] != media["light-app-icon"], "Only one icon appearance")


def packs(ui, boards, size):
    records, paths = {}, set()
    for board in boards:
        for name, metadata in board["packs"].items():
            require(re.fullmatch("[a-z0-9-]+", name), "Invalid pack name")
            if name in records:
                require(records[name][0] == metadata, "Conflicting frame manifests")
                continue
            relative = metadata["src"]
            require(relative in (f"design-frames/{name}.js", f"design-frames/frost/{name}.js",
                                 f"native-frames/frost/{name}.js"), "Unexpected local resource " + relative)
            paths.add(relative)
            blob = read(ui / relative)
            require(len(blob) == metadata["bytes"] and sha(blob) == metadata["sha256"], "Changed pack " + name)
            brand = "CopyFrost" if "/frost/" in relative else "CopyNest"
            prefix = f'/* {brand} gallery. Bundled WebP screenshots. */\nwindow.copyNestFrames("{name}",'.encode()
            require(blob.startswith(prefix) and blob.endswith(b");\n"), "Unrecognized frame script " + name)
            values = json.loads(blob[len(prefix):-3])
            require(len(values) == metadata["count"] and values, "Missing image in " + name)
            measurements = {}
            for key, payload in values.items():
                binary = base64.b64decode(payload, validate=True)
                require(key == sha(binary)[:20], "Changed image " + key)
                measurements[key] = size(binary)
                require(min(measurements[key]) > 50 and max(measurements[key]) < 5200, "Invalid dimensions " + key)
            records[name] = (metadata, measurements)
    available = {path.relative_to(ui).as_posix() for folder in ("design-frames", "native-frames")
                 for path in (ui / folder / "frost").glob("*.js")}
    require(available == {p for p in paths if "/frost/" in p}, "Unreferenced current screenshot packs")
    return {name: v[1] for name, v in records.items()}


def appearance(frame, theme, dimensions, scope, index):
    image = frame[theme]
    require(isinstance(image, list) and len(image) == 2, "Invalid image key " + scope)
    pack, key = image
    require(pack in index["packs"] and key in dimensions[pack], "Missing " + scope + " in " + pack)
    if frame["kind"] not in ("swift", "earlier"):
        require(re.fullmatch("[0-9a-f]{64}", frame[theme + "Source"]), "Missing source digest " + scope)
    return dimensions[pack][key]


def design_checks(board, dimensions, cards, previous):
    known = board["frames"]
    require(board["after"] == "CopyFrost" and board["schema"] == 3, "Wrong design generation")
    require(set(board["sets"]) == {"frost", "swift", "paper", "colors"}, "Missing design starting point")
    require(len(board["languages"]) == 8 and board["languages"] == previous["languages"], "Lost a wizard locale")
    require(set(previous["frames"]) <= set(known), "Lost an earlier screen")
    for key, rows in previous["sets"].items():
        require({row["id"] for row in rows} == {row["id"] for row in board["sets"][key]}, "Lost design link " + key)
    seen = set()
    for group, rows in board["sets"].items():
        require(len(rows) == len({row["id"] for row in rows}), "Duplicate design link " + group)
        for row in rows:
            left, right = row["left"], row["right"]
            require(left or right, "Empty design entry")
            if row["status"] in ("new", "retired"):
                require(not (left and right), "A new or retired screen has an invented match")
            else:
                require(left and len(left) == len(right), "Unmatched design columns " + row["id"])
            seen.update(left + right)
    require(seen == set(known), "Unreachable design frame")
    entries = {item["id"]: item for item in board["sets"]["frost"]}
    require(cards <= entries.keys(), "Missing CopyFrost states")
    for name in cards:
        require(entries[name]["right"] == [name] and known[name]["url"].endswith("#" + name), "Incorrect example " + name)
    for key, frame in known.items():
        if key.startswith("preceding-"):
            original = previous["frames"][key.removeprefix("preceding-")]
            require(all(frame[t] == original[t] for t in TONES), "Altered preceding view " + key)
        if frame["kind"] in ("earlier", "swift"):
            require(all(frame[t] == previous["frames"][key][t] for t in ("dark", "light")), "Changed earlier art")
        for item in (frame, *frame.get("localized", {}).values()):
            if item.get("localized"):
                require(set(item["localized"]) | {"en"} == {k for k, _ in board["languages"]}, "Missing wizard picture")
            themes = ("light", "dark") if item["kind"] in ("earlier", "swift") else TONES
            for theme in themes:
                width, height = appearance(item, theme, dimensions, key, board)
                if "points" in item:
                    x, y = item["points"][theme]
                    require(x > 0 and y > 0 and abs(width / x - height / y) < 0.045, "Distorted design image " + key)
    for i in range(7):
        require("localized" in known["now-setup-" + str(i)], "Missing translations on step " + str(i + 1))
    require(len(board["sets"]["colors"]) == 24, "App color coverage changed")


def scroll_extent(row, key):
    """Check pixel measurements from the guest ScrollView, including content shorter than its viewport."""
    require(isinstance(row, list) and len(row) == 7 and all(type(v) is int and v >= 0 for v in row),
            "Invalid scroll metrics in " + key)
    _, _, width, height, content, offset, maximum = row
    distance = max(0, content - height)
    require(min(width, height, content) > 0 and offset <= maximum and abs(distance - maximum) <= 2
            and (distance > 0 or maximum == 0), "Impossible scroll position in " + key)
    return height, content, offset, maximum


def verify_scroll_coverage(parts, key):
    require(parts, "Missing scroll measurements in " + key)
    end = 0
    last = 0
    total = 0
    for row in parts:
        height, content, offset, _ = scroll_extent(row, key)
        require(not total or abs(total - content) <= 2, "Changed scroll content in " + key)
        require(last <= offset <= end + 1 and (end or offset == 0) and end <= offset + height,
                "Scroll gap in " + key)
        end, last, total = offset + height, offset, content
    require(end >= total - 1, "Missing bottom of " + key)


def verify_settings_viewport(row, key):
    # At regular width, SettingsPage has 15 pt above the first group and 18 pt below the last.
    height, content, offset, _ = scroll_extent(row, key)
    require(offset <= 30 and content - height - offset <= 36, "Settings controls may be clipped in " + key)


def native_checks(ui, data, design, dimensions, cards, previous):
    require(data["product"] == "CopyFrost" and data["schema"] == 3, "Wrong native generation")
    require(data["renderInput"] == design["renderInput"], "Different interaction models")
    for key in ("manifest", "fixtureBundle", "fixtureExecutable", "renderInput"):
        require(re.fullmatch(r"[a-f0-9]{64}", data[key]), "Missing identity " + key)
    frames = data["frames"]
    entries = {v["id"]: v for v in data["entries"]}
    paired = [e for e in entries.values() if e["right"]]
    require(len(entries) == len(data["entries"]) and cards <= entries.keys(), "Missing native screens")
    require(len(paired) == data["paired"] and data["parts"] == sum(len(v["right"]) for v in paired),
            "Wrong comparison totals")
    with (ui / "native-pairs.csv").open(newline="", encoding="utf-8") as file:
        rows = list(csv.DictReader(file))
    approved = {(row["Screen ID"], int(row["Part"])): row for row in rows}
    require(len(approved) == len(rows) == data["parts"], "Incorrect count of reviewed subjects")
    require(data["captures"] == len(rows) * 4, "Missing appearance evidence")
    paths = entries.keys() | data["aliases"].keys()
    photo = entries.get("history-after", {})
    require(photo.get("left") == ["match-pinned"] and photo.get("right") == ["native-history-after"],
            "Pin a photo must compare the selected photo in both lists")
    previous_paths = {row["id"] for row in previous["entries"]} | previous["aliases"].keys()
    require(previous_paths <= paths, "A prior desktop link disappeared")
    seen, captures, named = set(), set(), {}
    panes = set()
    for key, item in entries.items():
        right, left = item["right"], item["left"]
        require(left and (len(right) == len(left) or not right and item["status"] == "unpaired"),
                "Unlabeled unmatched state " + key)
        seen.update(left + right)
        if not right:
            require(item.get("context") or item.get("note"), "Unexplained missing counterpart " + key)
        for i, subject in enumerate(right):
            row = approved.pop((key, i + 1))
            require(row["Screen"] == item["title"] and row["Section"] == (item["parts"] or [""])[i] and
                    row["Design"] == left[i] and subject == "native-" + row["Swift capture"],
                    "Changed pair " + key)
        for design_key in left:
            current = design["frames"][design_key]
            require(design_key in frames and current["kind"] == frames[design_key]["kind"], "Unrelated design frame")
            if not frames[design_key].get("matchedChoice"):
                require(all(current[t + "Source"] == frames[design_key][t + "Source"] for t in TONES),
                        "Unverified design variant " + design_key)
        if item.get("settingsPart"):
            parts = item["settingsPart"]
            require(len(parts) == len(right), "Incorrect Settings pane mapping for " + key)
            for position, slug in enumerate(parts):
                subject = right[position]
                section = subject.removeprefix("native-settings-").split("-")[0]
                panes.add((section, slug))
                for theme in TONES:
                    info = frames[subject]["evidence"][theme]
                    require(info.get("requestedPart") == slug and info["size"] == [1816, 1288]
                            and frames[left[position]]["points"][theme] == [908, 644],
                            "Incorrect Settings window for " + subject + " · " + theme)
                    verify_settings_viewport(info.get("scroll"), subject + " · " + theme)
        if item["status"] == "scroll":
            for theme in TONES:
                parts = [frames[x]["evidence"][theme]["scroll"] for x in right]
                verify_scroll_coverage(parts, key + " · " + theme)
        for number, (route, part) in enumerate(item["comparisonLinks"]):
            group, slug = route.split("/")
            origin = next(e for e in design["sets"][group] if e["id"] == slug)
            columns = origin["left"] if group == "colors" else origin["right"]
            require(1 <= part <= len(columns) and columns[part - 1] == left[number],
                    "Incorrect reverse link for " + key)
    expected_panes = {
        "general": "setup startup delivery reset", "view": "layout rows content strip font",
        "capture": "limits media proxies excluded", "security": "recording lock expiration history",
        "transforms": "pinned recipes format rules builtins", "keyboard": "keys panel",
        "permissions": "macos app protection",
    }
    require(panes == {(k, value) for k, group in expected_panes.items() for value in group.split()},
            "Some Settings panes are missing")
    require(not approved and seen == frames.keys(), "Missing or unreachable source views")
    require(all(ref in entries and 1 <= pos <= len(entries[ref]["left"]) for ref, pos in data["aliases"].values()),
            "Broken desktop alias")
    for key, items in design["sets"].items():
        for case in items:
            targets = case["left"] if key == "colors" else case["right"]
            if not targets:
                continue
            route = data["routes"]["ref-" + key + "-" + case["id"]]
            require(len(route) == len(targets), "Missing comparison route " + case["id"])
            for subject, (dest, part) in zip(targets, route):
                canonical = data["duplicates"].get(subject, subject)
                require(entries[dest]["left"][part - 1] == canonical, "Incorrect sample pairing " + case["id"])
    for key, frame in frames.items():
        if frame["kind"] == "native":
            require(frame["darkSource"] != frame["lightSource"], "Identical Light and Dark " + key)
        for theme in TONES:
            width, height = appearance(frame, theme, dimensions, key, data)
            x, y = frame["points"][theme]
            require(abs(width / x - height / y) < 0.045, "Distorted frame " + key)
            if frame["kind"] == "native":
                mode = theme.lower()
                evidence = frame["evidence"][theme]
                name = evidence["capture"]
                require(name == mode + "-" + key.removeprefix("native-") and name not in captures,
                        "Wrong source label " + name)
                captures.add(name)
                require(evidence["size"] == [width, height] and [width, height] == [x * 2, y * 2],
                        "Resized desktop " + name)
                require(("case" in evidence) == (frame["surface"] == "attachment"), "Unverified entry " + name)
                if "rect" in evidence:
                    x0, y0, w, h = evidence["rect"]
                    dx, dy = evidence["display"]
                    require(x0 >= -1 and y0 >= -1 and x0 + w <= dx + 1 and y0 + h <= dy + 1,
                            "Offscreen desktop capture " + name)
                named[name] = (frame[theme + "Source"], evidence)
    require(len(captures) == data["captures"], "Missing native originals")
    return named


def desktop_rosters(ui):
    """Read the fixed Xcode case lists without importing or executing a project script."""
    script = read(ui.parent.parent / "scripts" / "native_ui_result.py")
    fields = {}
    for node in ast.parse(script).body:
        if not isinstance(node, ast.Assign) or len(node.targets) != 1 or not isinstance(node.targets[0], ast.Name):
            continue
        key = node.targets[0].id
        if key in {"DEFAULT", "PAPER_NEST", "COPY_FROST", "PANEL_AND_SETTINGS"}:
            fields[key] = ast.literal_eval(node.value)
        elif key == "EXTENDED":
            value = node.value
            require(isinstance(value, ast.BinOp) and isinstance(value.op, ast.Add) and
                    isinstance(value.left, ast.Name) and value.left.id == "DEFAULT", "Unknown Xcode list format")
            fields[key] = fields["DEFAULT"] + ast.literal_eval(value.right)
    extended = ["HistoryPanelSmokeTests/" + name for name in fields["EXTENDED"]]
    paper = list(fields["PAPER_NEST"] + fields["COPY_FROST"] + fields["PANEL_AND_SETTINGS"])
    require(len(extended) == len(set(extended)) == 97 and len(paper) == len(set(paper)) == 129 and
            set(extended).isdisjoint(paper), "Invalid Xcode roster")
    return {"extended": set(extended), "paper": set(paper)}


def verify_desktop_selections(report, record, family, manifest, host, executable):
    """Each group must be one full, successful Xcode run with a disjoint list of methods."""
    selections = record["selections"]
    require(len(selections) > 1, "Missing desktop groups")
    names = set()
    routes = {}
    accepted = set()

    def receipt(identifier):
        require(re.fullmatch(r"frost-[a-z0-9-]+", identifier) is not None, "Invalid selection name")
        item = load(report / "rechecks" / ("xcresult-" + identifier + ".json"))
        require(item["id"] == identifier and item["manifest"] == manifest and
                item["family"] == family and item["system"] is (family == "system") and
                item["bundle"] == "CopyNestNativeUITests" and
                item["host"] == host and item["executable"] == executable,
                "Unexpected desktop selection, bundle or fixture")
        methods = item["cases"]
        counts = item["summary"]
        require(methods and set(methods.values()) <= {"Passed", "Failed", "Skipped"} and
                all(re.fullmatch(r"\w+Tests/test\w+", name) for name in methods), "Invalid test identifiers")
        require(counts["totalTestCount"] == len(methods) and
                all(counts[key] == list(methods.values()).count(value) for key, value in
                    (("passedTests", "Passed"), ("failedTests", "Failed"), ("skippedTests", "Skipped"))),
                "Incorrect desktop selection totals")
        require(all(re.fullmatch("[0-9a-f]{64}", item[field])
                    for field in ("outputSHA", "testTreeSHA", "summarySHA")), "Missing Xcode checksums")
        return item

    for selection in selections:
        identifier = selection["id"]
        raw = receipt(identifier)
        cases = raw["cases"]
        require(raw == selection and identifier not in accepted and names.isdisjoint(cases) and
                set(cases.values()) == {"Passed"} and raw["exit"] == 0 and raw["expectedFailures"] == 0,
                "Overlapping or unsuccessful Xcode selection")
        accepted.add(identifier)
        names.update(cases)
        routes.update({case: identifier for case in cases})
    require(names == set(record["cases"]), "Incomplete desktop selections")
    earlier = record["earlierAttempts"]
    require(len(set(earlier)) == len(earlier) and not accepted.intersection(earlier),
            "Inconsistent desktop retry ledger")
    for identifier in earlier:
        attempt = receipt(identifier)
        require(attempt["exit"] and any(set(attempt["cases"]) == set(r["cases"]) for r in selections),
                "A failed group needs a full repeat with the same tests")
    return routes


def evidence_checks(ui, report, data, design, subjects):
    proof = load(report / "copyfrost.json")
    package = load(report / "package.json")
    manifest = data["manifest"]
    require(proof["manifest"] == package["manifest"] == manifest == sha(read(report / "inputs.sha256")),
            "The tested Swift inputs differ from the gallery")
    for line in read(report / "inputs.sha256").decode().splitlines():
        digest, relative = line.split("  ", 1)
        path = ui.parent.parent / relative
        require(path.resolve().is_relative_to(ui.parent.parent) and sha(read(path)) == digest,
                "The checkout differs from the tested code " + relative)
    require(package["signed"] is False and set(package["bundleArchitectures"]) == {"arm64", "x86_64"},
            "Incorrect local build classification")
    for mode in ("debug", "release"):
        detail = load(report / (mode + "-cases.json"))
        summary = package[mode]
        total = sum(len(v) for v in detail["suites"].values())
        require(detail["manifest"] == manifest and detail["summary"] == summary and
                0 < total == summary["passed"] and not summary["failures"] and not summary["skipped"] and
                all(len(v) == len(set(v)) for v in detail["suites"].values()), "Incorrect " + mode + " test inventory")
        for family in ("SetupCommitTests", "CN81AppearanceTests", "CFGlyphTests", "CFRevisionTests",
                       "CFDraftTests", "CFMenuBarTests", "CFUpgradeTests"):
            require(any(k.endswith("." + family) for k in detail["suites"]), "Missing " + family)
        pin_tests = detail["suites"].get("CopyNestUITests.CN81HistoryControlsTests", [])
        require("testRecordPinMatchesTheOriginalTiltedOutline" in pin_tests,
                "The original row pin regression did not run in " + mode)
    app = load(report / "built-artwork.json")
    require(app["manifest"] == manifest and set(app["bundles"]) == {"Debug", "Release"}, "Build proof is incomplete")
    for name, bundle in app["bundles"].items():
        fields = bundle["fields"]
        require(fields["CFBundleIdentifier"] == "ai.copynest.CopyNest" and
                all(fields[k] == "CopyFrost" for k in ("CFBundleName", "CFBundleDisplayName", "CFBundleExecutable")),
                "Incorrect packaged app identity")
        require(bundle["icon"] == package["bundle"][name]["AppIcon.icns"], "App icon mismatch")
        expect = Counter((s * r, s * r, r) for s in (16, 32, 128, 256, 512) for r in (1, 2))
        actual = Counter((x["PixelWidth"], x["PixelHeight"], x["Scale"]) for x in bundle["art"]
                         if x["AssetType"] == "Icon Image" and x["Name"] == "AppIcon")
        require(actual == expect, "The packaged Finder icon sizes differ")
        require({"IceFoldDark", "IceFoldLight", "PaperFoxDark", "PaperFoxLight"} <=
                {x["Name"] for x in bundle["art"]}, "Missing packaged art")
    passing = {}
    routes = {}
    rosters = desktop_rosters(ui)
    for family in ("extended", "paper", "system"):
        record = load(report / ("desktop-" + family + ".json"))
        cases = record["cases"]
        result = record["summary"]
        require(record["manifest"] == manifest and
                0 < len(set(cases)) == len(cases) == result["totalTestCount"] == result["passedTests"] and
                result["failedTests"] == result["skippedTests"] == 0, "Incorrect desktop selection " + family)
        if family in rosters:
            require(set(cases) == rosters[family], "Missing registered desktop cases in " + family)
        else:
            require(len(cases) == 45, "Incomplete System appearance run")
        if "selections" in record:
            routes[family] = verify_desktop_selections(
                report, record, family, manifest, data["fixtureBundle"], data["fixtureExecutable"])
        passing[family] = set(cases)
    require(passing["extended"].isdisjoint(passing["paper"]) and
            passing["system"] <= passing["extended"] | passing["paper"], "Inconsistent desktop lists")
    for title in ("testPinnedPhotoKeepsNumberAndSelectionAcrossRefresh",
                  "testAudioWaveformStartsPausedAndClearsWithSelection",
                  "testFullPreviewsHaveExactlyOneHeaderMoreAndPeekHasOneFooterMore",
                  "testReviewMediaDetailsInBothAppearances"):
        require("HistoryPanelSmokeTests/" + title in passing["extended"], "Missing desktop regression " + title)
    index = load(report / "native.json")
    require(index["manifest"] == manifest and set(index["frames"]) == subjects.keys(), "Different desktop state list")
    for name, (digest, metadata) in subjects.items():
        raw = read(report / "native" / (name + ".png"))
        frame = index["frames"][name]
        require(sha(raw) == frame["hash"] == digest and raw[:8] == b"\x89PNG\r\n\x1a\n" and
                list(struct.unpack_from(">II", raw, 16)) == metadata["size"], "Original changed " + name)
        require(frame["host"] == data["fixtureBundle"] and frame["executable"] == data["fixtureExecutable"],
                "Unexpected UI fixture " + name)
        if "case" in metadata:
            case = re.sub(r"^CopyNestNativeUITests[/\.]", "", metadata["case"]).removesuffix("()")
            case = case.replace(".test", "/test")
            family = frame["suite"]
            require(family in passing and case in passing[family], "No passing case for " + name)
            if family in routes:
                require(frame["run"] == routes[family][case], "Capture belongs to another Xcode run")
    controls = load(report / "controls-reading.json")
    require(controls["manifest"] == manifest and len(controls["summary"]) == len(subjects), "Missing control checks")
    checked = {r["image"].removesuffix(".png"): r for r in controls["summary"]}
    require(checked.keys() == subjects.keys() and all(checked[n]["digest"] == v[0] and
            not checked[n]["unreadable"] and not checked[n]["possibleLoading"] for n, v in subjects.items()),
            "Review a loading or unreadable desktop frame")
    verify_settings_selection(report, data, checked)
    verify_library_samples(load(report / "matched-libraries.json"), data)
    verify_matching_contexts(load(report / "matched-contexts.json"), data)
    verify_transform_tabs(load(report / "fixed-transform.json"), data["renderInput"])
    for tone in TONES:
        for preset in ("fox", "paws", "clipboard"):
            name = tone.lower() + "-cf-motion-" + preset
            matrix = checked[name]["visual"]["pulse"]
            require(len(matrix) == 11 and all(len(row) == 24 for row in matrix),
                    "Missing all-action measurements " + name)
    evidence = load(report / "design.json")
    require(evidence["renderInput"] == design["renderInput"], "Different prototype source")
    accepted = set()
    for group, records in evidence["groups"].items():
        receipt = load(report / "webkit" / (group + ".receipt.json"))
        require(receipt["sourceDigest"] == evidence["renderInput"] and receipt["screenshots"] == len(records),
                "Incorrect WebKit source " + group)
        for key, field in ((".json", "selectionDigest"), (".images", "imageIndexDigest"), (".out", "runDigest")):
            require(sha(read(report / "webkit" / (group + key))) == receipt[field], "Mismatched WebKit receipt " + group)
        images = load(report / "webkit" / (group + ".images"))
        require(len(images) == len(records), "Incomplete WebKit output " + group)
        for row in records.values():
            name = row["file"]
            require(re.fullmatch(r"[a-z0-9-]+[.]png", name) and not row["issues"] and
                    sha(read(report / "design" / name)) == row["sha256"] == images[name],
                    "Unverified design original " + name)
            accepted.add(images[name])
    for board in (design, data):
        for key, frame in board["frames"].items():
            if frame["kind"] in ("earlier", "swift", "native") or key.startswith("preceding-"):
                continue
            for record in (frame, *frame.get("localized", {}).values()):
                require(all(record[t + "Source"] in accepted for t in TONES), "Unknown design original " + key)
    language = load(report / "english-observations.json")
    require(language["manifest"] == manifest and set(LOCALES) | {"en"} <= language["observed"].keys(),
            "Missing English fallback checks")
    required = {
        "guide": {"what do you use copyfrost for", "skip setup", "continue"},
        "general": {"menu bar symbol", "fox", "paws", "clipboard", "preview animations"},
        "about": {"about copyfrost", "encrypted on this mac", "keychain"},
    }
    for locale, sample in language["observed"].items():
        require(sample["manifest"] == manifest and sample["host"] == data["fixtureBundle"] and
                sample["fallbackChecks"] == 4 * language["uniqueEnglishCandidates"] and
                sample["compiled"]["menuSymbols"] == ["Fox", "Paws", "Clipboard"] and
                sample["compiled"]["brand"][0] == "CopyFrost", "Unexpected fallback " + locale)
        require(len(sample["images"]) == len(required) and all(
                labels <= set(sample["screenWords"].get(surface, [])) for surface, labels in required.items()),
                "Unverified visible English controls for " + locale)
        for name, image in sample["images"].items():
            require(sha(read(report / "english-native" / name)) == image["sha256"], "Missing locale sample " + locale)
    for family, minimum in (("CopyFrostLayoutTests", 14), ("CopyFrostPreviewTests", 25), ("CopyFrostSettingsTests", 11),
                            ("CopyFrostLibraryTests", 3), ("CopyFrostPaneTests", 3), ("CopyFrostRowTests", 3)):
        require(sum(case.startswith(family + "/") for case in passing["paper"]) >= minimum,
                "Missing desktop regression coverage for " + family)
    for name in ("language-coverage.csv", "wizard-language-coverage.csv"):
        with (report / name).open(newline="", encoding="utf-8") as file:
            table = list(csv.DictReader(file))
        require(table and all(all(row[tag] for tag in LOCALES) for row in table), "Language coverage gap " + name)
    for k in ("gallery", "activities", "compare", "design-compare"):
        require(proof["pages"][k] == sha(read(ui / (k + ".html"))), "Different page " + k)
    print(f"Verified the current package, {len(passing['extended'] | passing['paper'])} desktop methods, "
          f"{len(subjects)} native originals and {len(accepted)} distinct design sources.")


def verify_library_samples(proof, board):
    """The history of the design retains Media, AI and Video. The Swift examples start with Basic."""
    require(proof["manifest"] == board["manifest"] and proof["source"] == board["renderInput"],
            "Different library comparison input")
    required = {(key, tone) for key in ("now-sets", "now-filters", "now-transforms") for tone in TONES}
    for sample in proof["windows"]:
        key, tone = sample["key"], sample["theme"]
        require((key, tone) in required, "Unknown or repeated library choice")
        required.remove((key, tone))
        frame = board["frames"][key]
        category = "" if key == "now-sets" else "All"
        require(frame.get("matchedChoice") and frame[tone + "Source"] == sample["sha256"]
                and sample["preset"] == "basic" and sample["category"] == category
                and sample["geometry"] == frame["points"][tone] == [908, 644],
                "Incorrect library comparison for " + key + " · " + tone)
    require(not required, "Incomplete library coverage")


def verify_matching_contexts(proof, board):
    """A matching alert count is insufficient if one window has a side preview."""
    require(proof["manifest"] == board["manifest"] and proof["source"] == board["renderInput"],
            "Different notice or exclusion sample")
    pairs = {
        "extra-alerts-two": ("native-notices-before", [520, 560], 2),
        "extra-alerts-one": ("native-notices-after", [520, 560], 1),
        "now-preferences-capture-excluded": ("native-settings-capture-settings3", [908, 644], None),
    }
    remaining = {(key, tone) for key in pairs for tone in TONES}
    for entry in proof["observations"]:
        key, tone = entry["key"], entry["theme"]
        require((key, tone) in remaining, "Unexpected comparison context")
        remaining.remove((key, tone))
        native, size, count = pairs[key]
        design_side, swift_side = board["frames"][key], board["frames"][native]
        require(design_side.get("matchedChoice") and design_side[tone + "Source"] == entry["design"]
                and swift_side[tone + "Source"] == entry["native"] and swift_side["points"][tone] == size
                and entry["size"] == size and all(abs(a - b) <= 1 for a, b in zip(design_side["points"][tone], size)),
                "Unmatched sample or window dimensions in " + key + " · " + tone)
        if count is not None:
            require(entry["layout"] == "list" and entry["notices"] == count, "Wrong alert layout or count")
        else:
            require(entry["layout"] == "excluded" and entry["ignored"] == 0, "Different ignored application count")
    require(not remaining, "Missing comparison contexts")


def verify_transform_tabs(proof, render_input):
    require(proof["source"] == render_input and set(proof["measured"]) == {"dk", "lt", "sd", "sl"},
            "Different Transform tab prototype")
    for appearance, rows in proof["measured"].items():
        require([row["state"] for row in rows] == ["pinned", "recipes", "format", "rules", "builtins", "pinned"],
                "Incomplete Transform tab navigation")
        for row in rows:
            pinned = row["state"] == "pinned"
            require(abs(row["barY"] - (102.5 if pinned else 86.5)) <= 1 and row["actions"] == 1,
                    "Unexpected Transform heading or creation count in " + appearance)
            if pinned:
                require(row["actionY"] > 32 and row["actionBottom"] < row["barY"]
                        and row["actionX"] > row["hintRight"] and row["hintBottom"] < row["barY"]
                        and row["hintBottom"] > row["titleBottom"],
                        "Pinned action and explanation must precede the tabs in " + appearance)
            else:
                require(row["actionY"] > row["barY"] + 30, "Unexpected Pinned header in " + appearance)


def verify_settings_selection(report, board, checked):
    """Match the highlighted segment in each native window to the design's selected control."""
    measurements = load(report / "settings-review.json")
    require(measurements["manifest"] == board["manifest"] and measurements["fixture"] == board["fixtureBundle"]
            and not measurements["findings"] and measurements["table"] == sha(read(report / "settings-review.csv")),
            "Missing Settings review or unresolved selection differences")
    controls = load(report / "design-controls.json")["screens"]
    checked_positions = 0
    for entry in board["entries"]:
        for position, slug in enumerate(entry.get("settingsPart", [])):
            left, right = entry["left"][position], entry["right"][position]
            for tone in TONES:
                example = controls[entry["id"]][left][tone]
                pane = example["preferences"]
                tabs = [tab for tab in pane["tabset"] if tab[1]]
                require(example["source"] == board["frames"][left][tone + "Source"] and
                        [tab[0] for tab in tabs] == [slug] and pane["overflow"] <= 2,
                        "Wrong design selection on " + left + " in " + tone)
                native = board["frames"][right]["evidence"][tone]["capture"]
                fill = checked[native]["visual"].get("selectedSettingsTab")
                require(fill and len(fill) == 5 and fill[4] >= 3, "Missing selected tab in " + native)
                x, y, width, height = tabs[0][2]
                require(abs(fill[0] + fill[2] / 2 - x - width / 2) <= 9 and abs(fill[2] - width) <= 16
                        and abs(fill[1] + fill[3] / 2 - y - height / 2) <= 15 and abs(fill[3] - height) <= 6,
                        "Native and design tabs differ in " + native)
                checked_positions += 1
    require(checked_positions == measurements["count"] == 112 and measurements["distinctPanes"] == 27,
            "Incomplete four-appearance Settings coverage")


def check(ui, webp_size, evidence=None):
    generator = runpy.run_path(str(ui / "build-copyfrost.py"))
    pages = {}
    for name in ("compare", "design-compare"):
        page = read(ui / (name + ".html"))
        require(page == generator["board"](name), "Comparison templates are stale " + name)
        shell, data = data_section(page.decode(), CAPTURE_INDEX)
        require(all(marker in shell for marker in ('data-tone="light"', 'data-tone="dark"', 'data-tone="system"',
                "CopyFrost", "connect-src 'none'", 'id="board"', 'id="query"', 'id="rail"', 'id="modes"')),
                "Missing local navigation controls on " + name)
        links(ui, name, shell)
        pages[name] = data
    native, design = pages["compare"], pages["design-compare"]
    require(sha(generator["compose"](capture=True)) == design["renderInput"], "The interactive model changed after capture")
    gallery = read(ui / "gallery.html")
    gallery_builder = runpy.run_path(str(ui / "frost/gallery.py"))
    require(gallery == gallery_builder["build"](ui), "Stale gallery links or counts")
    links(ui, "gallery", gallery.decode())
    for item in ("icons.html", "copyfrost.html"):
        links(ui, item, read(ui / item).decode())
    proposal = read(ui / "activities.html")
    require(proposal == generator["compose"](), "The gallery still contains earlier preview images")
    shell, media = data_section(proposal.decode(), IMAGE_INDEX)
    art(ui, media)
    require(all(word in shell for word in ("cfSymbols", "Menu bar symbol", "cfSyncSavedSymbol", "cfPreviewReady",
            "cfSettingsPicker", "cf-menu-auth", "cf-setup-symbol", "cf-choose", "cf-open", "cf-close",
            "cf-play", "cf-history-empty", "cf-symbol-search", "cf-menu", "cf-motion", "CopyFrost",
            "opacity:.055", "opacity:.13", "prefers-reduced-motion", "prefers-reduced-transparency",
            "prefers-contrast", "Save to File", "Setup", "App appearance", "setupTranslations")),
            "Missing CopyFrost control or protection")
    require(all(marker in shell for marker in ("rotate(39 12 12)", "[data-do=pin-row][aria-pressed=true]",
            "action==='pin-row'?attrs('aria-pressed',!!r.pinned)", "--cf-pin-ink:#ffb13a", "--cf-pin-ink:#ad5800")),
            "Missing pin state, shape or appearance")
    require(not any(term in shell for term in ("<b>C</b>opy", "Paper Nest in Light", "Q29weU5lc3Q=")),
            "Out-of-date prototype identity")
    require(shell.count("github.com/VirtualVFix/CopyNest") == 8,
            "The repository URL changed during the product rename")
    links(ui, "activities", shell)
    archive = read(ui / "activities-2026-12-23.html").decode()
    def translations(page):
        return json.JSONDecoder().raw_decode(page.split("const setupTranslations=")[1].lstrip())[0]
    prior = translations(archive)
    updated = translations(shell)
    rename = lambda v: v.replace("CopyNest", "CopyFrost")
    require(len(prior) == 609 and updated == {rename(k): [rename(v) for v in values] for k, values in prior.items()},
            "The eight-language prototype lost an existing phrase")
    del archive, proposal, shell, media, gallery
    cards = {r[0] for r in load(ui / "frost/examples.json")}
    expected = {"cf-" + scope + "-" + p + suffix for scope in ("general", "setup")
                for p in ("fox", "paws", "clipboard") for suffix in ("", "-capture", "-pin")}
    expected.update("cf-motion-" + p for p in ("fox", "paws", "clipboard"))
    expected.update(("cf-history", "cf-history-empty", "cf-history-search", "cf-about",
                     "cf-menu-auth", "cf-symbol-search", "cf-symbol-search-result"))
    require(expected == cards, "Incomplete symbol examples")
    notes(ui, design, native)
    dimensions = packs(ui, (design, native), webp_size)
    design_checks(design, dimensions, cards, generator["index"]("design-compare-2026-12-23.html"))
    subjects = native_checks(ui, native, design, dimensions, cards, generator["index"]("compare-2026-12-23.html"))
    require(len(subjects) >= 4 * 208 and all(name in subjects for name in
            ("dark-cf-about", "light-cf-history-empty", "systemdark-menu-auth", "systemlight-cf-motion-fox")),
            "Missing required CopyFrost captures")
    if evidence is not None:
        evidence_checks(ui, evidence.resolve(), native, design, subjects)
    print(f"Verified the CopyFrost prototype, {len(design['sets']['frost'])} change entries, "
          f"{native['paired']} desktop comparisons, {native['parts']} paired states and {len(subjects)} native images.")
