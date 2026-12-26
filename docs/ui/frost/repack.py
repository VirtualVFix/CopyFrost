#!/usr/bin/env python3
# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Reconstruct local CopyFrost display packs from reviewed PNGs and their frozen indexes."""

import argparse
import base64
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess


UI = Path(__file__).resolve().parents[1]
THEMES = ("light", "dark", "systemLight", "systemDark")


def sha(data):
    return hashlib.sha256(data).hexdigest()


def read(path):
    if path.resolve() != path or not path.is_file():
        raise ValueError(f"Missing original or linked path {path.name}")
    return path.read_bytes()


def collect(originals, report, folder, name, digest):
    if not re.fullmatch(r"[a-z0-9-]+[.]png", name):
        raise ValueError("Unexpected capture name")
    path = report / folder / name
    if digest not in originals:
        originals[digest] = path


def sources(report):
    by_digest = {}
    design = json.loads(read(report / "design.json"))
    for records in design["groups"].values():
        for row in records.values():
            collect(by_digest, report, "design", row["file"], row["sha256"])
    native = json.loads(read(report / "native.json"))
    for name, details in native["frames"].items():
        collect(by_digest, report, "native", name + ".png", details["hash"])
    return by_digest


def jobs(report):
    groups, metadata = {}, {}
    for page in ("design-compare", "compare"):
        data = json.loads(read(report / "indexes" / (page + ".json")))
        if data.get("schema") != 3:
            raise ValueError("Unsupported comparison metadata")
        for key, settings in data["packs"].items():
            if "/frost/" not in settings["src"]:
                continue
            if (not re.fullmatch("[a-z0-9-]+", key) or
                    settings["src"] not in (f"design-frames/frost/{key}.js", f"native-frames/frost/{key}.js") or
                    metadata.setdefault(key, settings) != settings):
                raise ValueError("Unexpected or conflicting pack label")
            groups.setdefault(key, {})
        for frame in data["frames"].values():
            for record in (frame, *frame.get("localized", {}).values()):
                for tone in THEMES:
                    if tone not in record:
                        continue
                    key, display_digest = record[tone]
                    if key in groups:
                        groups[key][display_digest] = record[tone + "Source"]
    return groups, metadata


def repack(report, write=False):
    encoder = shutil.which("cwebp")
    if not encoder:
        raise ValueError("Use the local WebP encoder recorded in the comparison report.")
    originals = sources(report)
    groups, metadata = jobs(report)

    def convert(item):
        display, digest = item
        raw = read(originals[digest])
        if sha(raw) != digest or not raw.startswith(b"\x89PNG\r\n\x1a\n"):
            raise ValueError("PNG differs from the original capture")
        cmd = [encoder, "-quiet", "-q", "93", "-m", "5", "-alpha_q", "100", "-sharp_yuv",
               "-metadata", "icc", str(originals[digest]), "-o", "-"]
        webp = subprocess.check_output(cmd)
        if sha(webp)[:20] != display:
            raise ValueError(f"Unexpected display copy {display}. Check the source and encoder version.")
        return json.dumps(display) + ":" + json.dumps(base64.b64encode(webp).decode("ascii"))

    if not groups:
        raise ValueError("No current display packs in the report")
    total = 0
    with ThreadPoolExecutor(max_workers=2) as workers:
        for name, selected in sorted(groups.items()):
            header = "/* CopyFrost gallery. Bundled WebP screenshots. */\nwindow.copyFrostFrames("
            payload = header + json.dumps(name) + ",{\n"
            payload += ",\n".join(workers.map(convert, sorted(selected.items()))) + "\n});\n"
            data, record = payload.encode("ascii"), metadata[name]
            if len(selected) != record["count"] or sha(data) != record["sha256"]:
                raise ValueError(f"Pack differs from the reviewed data {name}")
            target = UI / record["src"]
            if target.resolve() != target:
                raise ValueError("Linked display path")
            if write:
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(data)
            elif read(target) != data:
                raise ValueError(f"Bundled pack differs {name}")
            total += len(selected)
    print(f"Verified {total} display copies in {len(groups)} CopyFrost packs.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("report", type=Path, help="Local report with verified indexes and PNG originals")
    parser.add_argument("--write", action="store_true", help="Write verified packs to the comparison folders")
    args = parser.parse_args()
    repack(args.report.resolve(), args.write)
