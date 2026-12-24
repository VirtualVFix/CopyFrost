#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Prepare offline app/design evidence packets. Never starts an app or VM."""
import argparse
import base64
import hashlib
from html import escape
import json
from pathlib import Path
import re
import struct
import subprocess
import sys

from check_specs import ROOT, catalog

UI = ROOT / "docs/ui"
THEMES = ("light", "dark", "systemLight", "systemDark")


def require(ok, message):
    if not ok:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def candidate():
    data = subprocess.check_output([sys.executable, "-I", "-B", "scripts/stage-guest.py"], cwd=ROOT)
    return digest(data)


def design():
    files = [UI / "studio.html"] + [UI / "studio" / f for f in ("snapshot.js", "studio.css", "studio.js", "spec.js")]
    files += sorted((UI / "copyfrost").glob("*.png"))
    return digest("".join(f"{p.relative_to(ROOT)} {digest(p.read_bytes())}\n" for p in files).encode())


def archive(path):
    """Check identity of an existing fixture receipt without starting a comparison."""
    receipt = json.loads((path / "copyfrost.json").read_text())
    page = (UI / "compare.html").read_bytes()
    require(digest(page) == receipt["pages"]["compare"], "Different comparison page")
    index = json.loads(page.split(b'id="index" type="application/json">', 1)[1].split(b"</script>", 1)[0])
    require(receipt["manifest"] == index["manifest"] == candidate(), "Different Swift candidate")
    for field in ("fixtureBundle", "fixtureExecutable"):
        require(receipt["comparison"][field] == index[field], f"Different {field}")
    print("Fixture receipt matches staged sources and archived page. No product or visual verdict.")


def packet(scenes, all_scenes, manifest, studio):
    require(scenes and set(scenes) <= all_scenes, "Choose known studio scene IDs")
    return {"schema": 1, "candidate": manifest, "studio": studio, "appExecutable": "",
            "appVersion": "", "macOS": "", "syntheticReviewed": False,
            "cases": [{"scene": scene, "theme": theme, "locale": "en", "action": "",
                       "expected": "", "observed": "", "result": "pending", "note": "",
                       "design": f"{scene}-{theme}-design.png", "native": f"{scene}-{theme}-native.png",
                       "designScale": 1, "nativeScale": 2, "designSHA256": "", "nativeSHA256": ""}
                      for scene in dict.fromkeys(scenes) for theme in THEMES[:2]]}


def image(base, row, key):
    name = row[key]
    require(isinstance(name, str) and re.fullmatch(r"[a-zA-Z0-9._-]+\.png", name), "Expected local PNG basename")
    path = base / name
    require(not path.is_symlink() and path.is_file() and path.stat().st_size <= 25_000_000, "Missing or invalid PNG")
    data = path.read_bytes()
    require(data.startswith(b"\x89PNG\r\n\x1a\n\0\0\0\rIHDR") and data.endswith(b"IEND\xaeB`\x82"), "Malformed PNG")
    require(digest(data) == row[key+"SHA256"], f"Changed {key} evidence")
    scale = row[key+"Scale"]
    require(type(scale) in (float, int) and 0 < scale <= 4, "Invalid screen scale")
    width, height = (n / scale for n in struct.unpack(">II", data[16:24]))
    require(0 < width <= 8192 and 0 < height <= 8192, "Invalid dimensions")
    src = base64.b64encode(data).decode()
    return (width, height), f'<figure><figcaption>{key.title()} · {width:g} × {height:g} pt</figcaption><img alt="{key}" width="{width:g}" src="data:image/png;base64,{src}"></figure>'


def board(data, base, scenes, manifest, studio):
    require(data["schema"] == 1 and data["syntheticReviewed"] is True, "Review synthetic evidence before importing")
    require(data["candidate"] == manifest and data["studio"] == studio, "Stale Swift or studio evidence")
    require(re.fullmatch(r"[0-9a-f]{64}", data["appExecutable"]) and data["appVersion"] and data["macOS"],
            "Supply the actual app executable digest, version and guest macOS")
    require(data["cases"], "No cases")
    seen, panels = set(), []
    for case in data["cases"]:
        key = (case["scene"],case["theme"],case["locale"],case["action"])
        require(key not in seen and key[0] in scenes and key[1] in THEMES and all(x.strip() for x in key), "Invalid or duplicate case")
        seen.add(key)
        require(case["result"] in ("pending","match","difference","blocked"), "Invalid review result")
        require(case["expected"].strip(), "Describe the expected state")
        if case["result"] in ("match","difference"):
            require(case["observed"].strip(), "A verdict requires an observed result")
        if case["result"] in ("blocked","difference"):
            require(case["note"].strip(), "Explain differences and blockers")
        pictures = ""
        if case["result"] != "blocked":
            require(case["nativeSHA256"] != case["designSHA256"], "Same capture used on both sides")
            a,left = image(base,case,"design")
            b,right = image(base,case,"native")
            if a != b:
                require(case["result"] != "match", "Different frame sizes cannot be marked a match")
                pictures = '<strong>Different frame sizes</strong>'
            pictures += '<div>'+left+right+'</div>'
        text = "".join(f"<p><b>{field.title()}</b> {escape(case[field])}</p>" for field in ("expected","observed","note") if case[field])
        panels.append(f"<section><h2>{escape(' · '.join(key))} — {case['result']}</h2>{text}{pictures}</section>")
    return """<!doctype html><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; style-src 'unsafe-inline'">
<title>CopyFrost · App review</title><style>body{background:#121820;color:#eef6ff;font:15px system-ui;margin:28px}
section{padding:18px 0;border-top:1px solid #536278}div{display:flex;gap:18px;overflow:auto}figure{margin:0;flex:none}
figcaption,b{color:#8ed4ff}figcaption{padding:12px 0}strong{color:#ffbc77}code{overflow-wrap:anywhere}</style>
<h1>CopyFrost · App review</h1><p>Recorded reviewer findings · synthetic data · visual evidence only</p>""" + \
        "".join(f"<p>{field} <code>{escape(data[field])}</code></p>" for field in ("appVersion","macOS","candidate","studio","appExecutable")) + "".join(panels)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--archive", type=Path, help="Preflight a saved fixture receipt")
    mode.add_argument("--prepare", nargs="+", metavar="SCENE", help="Print a blank product review packet")
    mode.add_argument("--render", type=Path, help="Read a sanitized packet and render a local HTML board")
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    if args.archive:
        archive(args.archive)
        return
    subprocess.run([sys.executable, "-B", str(UI/"studio/build.py"), "--check"], check=True)
    scenes, manifest, studio = catalog(), candidate(), design()
    if args.prepare:
        print(json.dumps(packet(args.prepare, scenes, manifest, studio), indent=2))
    else:
        require(args.output and args.output.suffix == ".html", "Supply a new --output file ending in .html")
        html = board(json.loads(args.render.read_text()), args.render.resolve().parent, scenes, manifest, studio)
        with args.output.open("x", encoding="utf-8") as output:
            output.write(html)
        print("Rendered reviewer evidence. No automatic visual pass.")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, KeyError, IndexError, TypeError, OSError, subprocess.CalledProcessError) as error:
        sys.exit(f"Evidence check failed: {error}")
