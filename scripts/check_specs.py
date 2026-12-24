#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check references and report Swift files without a direct specification anchor."""
import argparse
import json
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]


def records():
    rows = []
    for path in sorted((ROOT / "docs/specs").glob("*.json")):
        pack = json.loads(path.read_text(encoding="utf-8"))
        if not isinstance(pack, list) or not pack:
            raise ValueError(f"{path.name} must contain a nonempty array")
        rows.extend(pack)
    if not rows:
        raise ValueError("No specification records")
    return rows


def check(rows):
    ids = set()
    for row in rows:
        key = row["id"]
        if not re.fullmatch(r"(app|ui)(\.[a-z][a-z0-9-]*)+", key) or key in ids:
            raise ValueError(f"Duplicate or invalid ID {key}")
        ids.add(key)
        for field in ("title", "target", "current", "invariant", "example"):
            if not isinstance(row[field], str) or not row[field].strip():
                raise ValueError(f"{key} needs {field}")
        for field in ("related", "scenes", "source", "tests"):
            if not isinstance(row[field], list):
                raise ValueError(f"{key} needs a list for {field}")
        for name in ("related", "scenes"):
            if not all(isinstance(v, str) and v.strip() for v in row[name]) or len(set(row[name])) != len(row[name]):
                raise ValueError(f"{key} invalid or duplicate {name}")
        if key.startswith("ui.") and not row["scenes"]:
            raise ValueError(f"{key} needs a live scene")
        if not row["source"] or (not row["tests"] and not row.get("testGap")):
            raise ValueError(f"{key} needs evidence or a named test gap")
        for path, anchor in row["source"] + row["tests"]:
            file = (ROOT / path).resolve()
            if not file.is_relative_to(ROOT) or not path.startswith(("Sources/", "Tests/", "UITests/", "docs/", "scripts/")):
                raise ValueError(f"{key} invalid reference {path}")
            if not anchor.strip() or anchor not in file.read_text(encoding="utf-8"):
                raise ValueError(f"{key} lost anchor {anchor!r} in {path}")
    for row in rows:
        missing = set(row["related"]) - ids
        if missing:
            raise ValueError(f"{row['id']} unresolved records {sorted(missing)}")


def inventory(rows, verbose):
    covered = {p for row in rows for p, _ in row["source"]}
    for target in sorted((ROOT / "Sources").iterdir()):
        files = sorted(p.relative_to(ROOT).as_posix() for p in target.rglob("*.swift"))
        if files:
            gaps = [p for p in files if p not in covered]
            print(f"{target.name}  {len(files)-len(gaps)}/{len(files)} Swift files directly referenced")
            if verbose:
                print(*gaps, sep="\n")


def catalog():
    raw = subprocess.check_output(["node", str(ROOT / "docs/ui/studio/test.cjs"), "--catalog"], cwd=ROOT)
    return set(json.loads(raw))


def coverage(rows, scenes):
    linked = {scene for row in rows for scene in row["scenes"]}
    unknown = linked - scenes
    if unknown:
        raise ValueError(f"Unknown scene IDs: {sorted(unknown)}")
    print(f"Explicit specification links: {len(linked)}/{len(scenes)} studio scenes")
    if scenes - linked:
        print("Unlinked scenes:", " ".join(sorted(scenes - linked)))
    for row in rows:
        if row.get("testGap"):
            print(f"Test gap {row['id']}: {row['testGap']}")
    return scenes - linked


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--inventory", action="store_true", help="List unreferenced Swift paths")
    parser.add_argument("--coverage", action="store_true", help="List unmapped live scenes (requires jsdom)")
    parser.add_argument("--review", action="store_true", help="Include scene coverage and all studio regressions")
    args = parser.parse_args()
    entries = records()
    check(entries)
    inventory(entries, args.inventory)
    subprocess.run([sys.executable, str(ROOT / "docs/ui/studio/build.py"), "--check"], check=True)
    print(f"{len(entries)} records and generated snapshot checked.", flush=True)
    if args.coverage or args.review:
        gaps = coverage(entries, catalog())
        if args.review:
            subprocess.run(["node", str(ROOT / "docs/ui/studio/test.cjs"), "--all"], cwd=ROOT, check=True)
            if gaps:
                raise ValueError(f"{len(gaps)} studio scenes lack specification links")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, KeyError, TypeError, OSError, subprocess.CalledProcessError) as error:
        sys.exit(f"Specification check failed: {error}")
