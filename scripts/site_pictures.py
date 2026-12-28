# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Take the app pictures of the web site in the test Mac and cut them out.

shoot WORK [NAME...]    take the pictures of docs/engineering/site-pictures.csv, all or only these
cut WORK OUT [NAME...]  write them to OUT as NAME-dark.webp and NAME-light.webp
tutorial WORK           write the pictures that the tutorial names beside it, in Dark

WORK keeps the original PNG files, and taken.json in it the commit each of them was taken from. Give the same folder
again, then shoot takes only what is missing.
Nothing inside a window is changed. docs/engineering/site.md explains the list.
"""

import base64
import csv
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[1]
LIST = ROOT / "docs/engineering/site-pictures.csv"
TUTORIAL = ROOT / "docs/release/docs/tutorial.md"
BATCH = 24
# The test host is a Debug build. Its Settings list pages that no released app has, so the list is cut off.
SIDEBAR, TITLE = 180, 30
WINDOW = (720, 560)
# A menu or a popover can reach past the window, and the desktop of the test Mac shows beside both. The cut follows
# the window and what reaches out of it. A pixel is desktop when it has the color of the corner, or a shadow of it.
SHAPE = """(()=>{const i=document.querySelector('img'),W=i.naturalWidth,H=i.naturalHeight,c=new OffscreenCanvas(W,H).getContext('2d');
c.drawImage(i,0,0);const d=c.getImageData(0,0,W,H).data,at=(x,y)=>d.subarray((y*W+x)*4,(y*W+x)*4+3),D=[...at(W-1,0)],w=%d,h=%d;
const app=(x,y)=>{const p=at(x,y),k=p[2]/D[2];return k>1.1||Math.abs(p[0]-D[0]*k)>6||Math.abs(p[1]-D[1]*k)>6};
let T=0;while(!app(40,T))T++;
let l=W,r=0,t=H,b=0;for(let y=0;y<H;y++)for(let x=0;x<W;x++)if((x>w+4||y<T-4||y>T+h+4)&&app(x,y)){l=Math.min(l,x);r=Math.max(r,x+1);t=Math.min(t,y);b=Math.max(b,y+1)}
let e=r-1;while(!app(e,t))e--;const R=(r-e)/2+1;if(l>w)l=w-80;
const box=(l,t,r,b,R)=>`M${l+R} ${t}H${r-R}a${R} ${R} 0 0 1 ${R} ${R}V${b-R}a${R} ${R} 0 0 1 -${R} ${R}H${l+R}a${R} ${R} 0 0 1 -${R} -${R}V${t+R}a${R} ${R} 0 0 1 ${R} -${R}Z`;
document.querySelector('#a').style.clipPath=`path('${box(0,T/2,w/2,(T+h)/2,12)} ${box(l/2,t/2,r/2,b/2,R)}')`;return [T,l,t,r,b,R]})()""" % (WINDOW[0] * 2, WINDOW[1] * 2)


def rows(names=()):
    lines = [line for line in LIST.read_text("utf-8").splitlines() if line and not line.startswith("#")]
    found = list(csv.DictReader(lines))
    known = [row["name"] for row in found]
    if len(set(known)) != len(known):
        raise SystemExit("site-pictures.csv repeats a name")
    for row in found:
        if row["paste"] not in ("on", "off") or row["tones"] not in ("both", "dark", "light") or row["scene"].count(":") != 2:
            raise SystemExit("Wrong line in site-pictures.csv: " + row["name"])
    if missing := set(names) - set(known):
        raise SystemExit("Not in site-pictures.csv: " + ", ".join(sorted(missing)))
    return [row for row in found if not names or row["name"] in names]


def tones(row):
    return ("dark", "light") if row["tones"] == "both" else (row["tones"],)


def original(work, row, tone):
    scene, variant, _ = row["scene"].split(":")
    return work / ("paste-" + row["paste"] + ("-" + row["language"] if row["language"] else "")) / f"{tone}-{scene}-{variant}.png"


def taken(scene):
    """The name that the test Mac gives to the picture of a scene."""
    parts = scene.split(":")
    return "-".join(parts[:3] + parts[4:])


def commits(work, new=()):
    """The commit of the app in each original picture, with the new ones added."""
    path = work / "taken.json"
    known = json.loads(path.read_text("utf-8")) if path.is_file() else {}
    if new:
        known.update(new)
        path.write_text(json.dumps(known, indent=1, sort_keys=True) + "\n", "utf-8")
    return known


def stamp():
    sys.path.insert(0, str(ROOT / "docs/ui/frost"))
    import refresh
    return refresh.stamp("Sources", "UITestHost")


def shoot(work, wanted):
    rounds = {}
    for row in wanted:
        for tone in tones(row):
            if not original(work, row, tone).is_file():
                scene = f"{tone}:{row['scene']}" + (":" + row["language"] if row["language"] else "")
                rounds.setdefault(row["paste"], {})[scene] = original(work, row, tone)
    failed = []
    for paste, scenes in rounds.items():
        pending = list(scenes)
        while pending:
            batch, pending = pending[:BATCH], pending[BATCH:]
            out = work / "runs" / f"{len(list((work / 'runs').glob('*'))) + 1:03}"
            command = [sys.executable, "-B", str(ROOT / "scripts/guest_check.py"), "shots", "--tree", str(ROOT), "--out", str(out), *batch]
            command += ["--paste"] * (paste == "on")
            commit = stamp()
            done = subprocess.run(command, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)
            receipt = out / "shots/receipt"
            have = {line.split()[0] for line in receipt.read_text().splitlines()} if receipt.is_file() else set()
            for scene in batch:
                name = taken(scene)
                if name in have:
                    scenes[scene].parent.mkdir(parents=True, exist_ok=True)
                    shutil.copy2(out / "shots" / (name + ".png"), scenes[scene])
                    commits(work, {str(scenes[scene].relative_to(work)): commit})
            missing = [scene for scene in batch if taken(scene) not in have]
            log = out / "log.txt"
            if missing and log.is_file() and "The app is covered" in log.read_text("utf-8", "replace"):
                raise SystemExit("A question of macOS covers the app in the test Mac. The owner decides about it, then run this again.")
            print(f"{out.name}: {len(batch) - len(missing)} of {len(batch)}", flush=True)
            if missing and not have:
                print((done.stderr or "")[-800:])
                # Without one good picture the first scene is to blame, or the job itself.
                failed.append(missing.pop(0))
                if len(missing) == BATCH - 1 and len(failed) > 2:
                    raise SystemExit("The test Mac doesn't answer. See " + str(out))
            elif missing:
                failed.append(missing.pop(0))
            pending = missing + pending
    if failed:
        raise SystemExit("No picture for: " + ", ".join(failed))


def cut(work, out, wanted, beside_text=False):
    sys.path.insert(0, str(ROOT / "docs/ui/frost"))
    import refresh
    browser = refresh.Browser()
    browser.call("Emulation.setDefaultBackgroundColorOverride", color=dict(r=0, g=0, b=0, a=0))
    out.mkdir(parents=True, exist_ok=True)
    sources, made = out / "sources.json", commits(work)
    known = json.loads(sources.read_text()) if sources.is_file() else {}
    missing = []
    for row in wanted:
        for tone in ("dark",) if beside_text else tones(row):
            path = original(work, row, tone)
            if not path.is_file():
                missing.append(row["name"] + "-" + tone)
                continue
            scene, head = row["scene"].split(":")[0], path.read_bytes()[16:24]
            size = int.from_bytes(head[:4], "big"), int.from_bytes(head[4:], "big")
            style, move = "border-radius:12px", ""
            if scene in ("menu", "media-menu"):
                # The picture of the menu has 13 points of the desktop around it, and the arrow on top.
                height = size[1] // 2 - 26
                style, move = f"border-radius:11px;width:380px;height:{height}px", "margin:-13px 0 0 -13px"
            elif scene.startswith("settings-"):
                move = f"margin:-{TITLE}px 0 0 -{SIDEBAR}px"
            elif row["scene"].startswith("history:do-") and size != (WINDOW[0] * 2, WINDOW[1] * 2):
                style = ""
            page = (f'<style>body{{margin:0;background:transparent}}img{{display:block;zoom:.5}}'
                    f'#a{{display:inline-block;overflow:hidden;{style}}}#b{{{move}}}</style>'
                    f'<div id="a"><div id="b"><img src="data:image/png;base64,{base64.b64encode(path.read_bytes()).decode()}"></div></div>')
            browser.run(f"document.open();document.write({json.dumps(page)});document.close()")
            browser.run("(async()=>{for(const i of document.images)await i.decode()})()")
            if not style:
                browser.run(SHAPE)
            width, height = browser.run("(()=>{const r=document.querySelector('#a').getBoundingClientRect();return [Math.floor(r.width),Math.floor(r.height)]})()")
            browser.call("Emulation.setDeviceMetricsOverride", width=width, height=height, deviceScaleFactor=2, mobile=False)
            shot = browser.call("Page.captureScreenshot", format="png", clip=dict(x=0, y=0, width=width, height=height, scale=1))["data"]
            name = row["name"] if beside_text else f"{row['name']}-{tone}"
            png = out / (name + ".png")
            png.write_bytes(base64.b64decode(shot))
            subprocess.run(["cwebp", "-quiet", "-q", "88", "-m", "6", "-alpha_q", "100", "-sharp_yuv", str(png), "-o", str(png.with_suffix(".webp"))], check=True)
            png.unlink()
            if not beside_text:
                commit = made.get(str(path.relative_to(work))) or known.get(name, {}).get("commit", "unknown")
                known[name] = dict(commit=commit, width=width * 2, height=height * 2, scene=row["scene"], paste=row["paste"], language=row["language"])
    browser.close()
    if not beside_text:
        sources.write_text(json.dumps(known, indent=1, sort_keys=True) + "\n")
    print(f"{len(list(out.glob('*.webp')))} pictures in {out}")
    if missing:
        raise SystemExit("No picture for: " + ", ".join(missing))


def main(arguments):
    if len(arguments) >= 2 and arguments[0] == "shoot":
        return shoot(Path(arguments[1]).resolve(), rows(arguments[2:]))
    if len(arguments) >= 3 and arguments[0] == "cut":
        return cut(Path(arguments[1]).resolve(), Path(arguments[2]).resolve(), rows(arguments[3:]))
    if len(arguments) == 2 and arguments[0] == "tutorial":
        names = re.findall(r"\]\(images/tutorial/([\w-]+)\.webp", TUTORIAL.read_text("utf-8"))
        return cut(Path(arguments[1]).resolve(), TUTORIAL.parent / "images/tutorial", rows(names), beside_text=True)
    raise SystemExit(__doc__)


if __name__ == "__main__":
    main(sys.argv[1:])
