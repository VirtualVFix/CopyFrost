#!/usr/bin/env python3
# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Refresh the design vs native page from scenes.csv.

design  render each studio example in headless Chromium (local files, no network)
shots   run guest_check.py shots for the native scenes, ten screens per VM job
page    pack both sets and write compare.html
gallery bring the counts and links in gallery.html up to date
studio  take the pictures of the studio and its screens for docs/ui/README.md
all     design, shots, page and gallery
readme-shots  take the app pictures for the user guide in the VM
readme  put the app pictures of the user guide together, from the newest shots
"""
import argparse
import base64
import csv
import datetime
import fcntl
import hashlib
import html
import json
import os
from pathlib import Path
import re
import runpy
import shutil
import signal
import struct
import subprocess
import sys
import tempfile
import time

UI = Path(__file__).resolve().parent.parent
ROOT = UI.parents[1]
LIST = UI / "frost/scenes.csv"
WORK = ROOT / "reports/gallery"
TONES = ("light", "dark")
VIEWPORT = (1090, 800)
PACK_BYTES = 3_000_000
# The languages of the app next to English, and the screens of scenes.csv that the page shows in each of them.
LANGUAGES = {"nl": "Dutch", "fr": "French", "de": "German", "it": "Italian", "ja": "Japanese", "ko": "Korean",
             "pt-BR": "Portuguese (Brazil)", "ru": "Russian", "zh-Hans": "Simplified Chinese", "es": "Spanish",
             "zh-Hant": "Traditional Chinese"}
LANGUAGE_SCREENS = {"general-0": "General", "menu": "Status menu", "history": "History", "strip": "Quick strip"}


def scenes(only=None):
    lines = [line for line in LIST.read_text(encoding="utf-8").splitlines() if not line.startswith("#")]
    rows = list(csv.DictReader(lines))
    ids = [row["id"] for row in rows]
    shots = [row["native"] for row in rows if row["native"]]
    if len(set(ids)) != len(ids) or len(set(shots)) != len(shots):
        raise SystemExit("scenes.csv repeats an id or a native scene")
    for row in rows:
        if bool(row["reason"]) == bool(row["native"]) or not (row["design"] or row["native"]):
            raise SystemExit(row["id"] + ": give a reason exactly when there is no native scene")
        row.update(base=row["id"], language="")
    english = {row["id"]: row for row in rows}
    for language, name in LANGUAGES.items():
        for screen, title in LANGUAGE_SCREENS.items():
            rows.append(dict(english[screen], id=f"{language}-{screen}", language=language, title=f"{title} in {name}",
                             section="Languages: " + name, note="The design stays in English."))
    if only:
        wanted = set(only.split(","))
        if missing := wanted - {row["id"] for row in rows} - {"languages"}:
            raise SystemExit("Unknown ids: " + ", ".join(sorted(missing)))
        rows = [row for row in rows if row["id"] in wanted or row["language"] and "languages" in wanted]
    return rows


def stamp(*paths):
    """Short commit that last touched the paths, marked when they have uncommitted edits."""
    git = ["git", "-C", str(ROOT)]
    commit = subprocess.check_output(git + ["log", "-1", "--format=%h", "--", *paths], text=True).strip()
    dirty = subprocess.check_output(git + ["status", "--porcelain", "--", *paths], text=True).strip()
    return commit + ("+edits" if dirty else "")


class Browser:
    """Headless Chromium over its DevTools pipe. Nothing to install."""

    def __init__(self):
        found = sorted(Path.home().glob("Library/Caches/ms-playwright/chromium_headless_shell-*/*/chrome-headless-shell"))
        if not found:
            raise SystemExit("Playwright's headless Chromium is not installed")
        read_in, write_in = os.pipe()
        read_out, write_out = os.pipe()
        child_in = fcntl.fcntl(read_in, fcntl.F_DUPFD, 20)
        child_out = fcntl.fcntl(write_out, fcntl.F_DUPFD, 21)
        self.profile = tempfile.mkdtemp()
        args = [str(found[-1]), "--headless", "--remote-debugging-pipe", "--user-data-dir=" + self.profile,
                "--disable-background-networking", "--host-resolver-rules=MAP * ~NOTFOUND",
                "--proxy-server=127.0.0.1:9", "--hide-scrollbars", "--allow-file-access-from-files", "about:blank"]
        self.pid = os.posix_spawn(args[0], args, os.environ, file_actions=[
            (os.POSIX_SPAWN_DUP2, child_in, 3), (os.POSIX_SPAWN_DUP2, child_out, 4),
            (os.POSIX_SPAWN_OPEN, 2, os.devnull, os.O_WRONLY, 0)])
        for descriptor in (read_in, child_in, write_out, child_out):
            os.close(descriptor)
        self.input, self.output, self.buffer, self.number, self.session = write_in, read_out, b"", 0, None
        target = self.call("Target.createTarget", url="about:blank")["targetId"]
        self.session = self.call("Target.attachToTarget", targetId=target, flatten=True)["sessionId"]
        width, height = VIEWPORT
        self.call("Emulation.setDeviceMetricsOverride", width=width, height=height, deviceScaleFactor=2, mobile=False)

    def call(self, method, **params):
        self.number += 1
        message = dict(id=self.number, method=method, params=params)
        if self.session:
            message["sessionId"] = self.session
        data = json.dumps(message).encode() + b"\0"
        while data:
            data = data[os.write(self.input, data):]
        while True:
            while b"\0" not in self.buffer:
                chunk = os.read(self.output, 1 << 20)
                if not chunk:
                    raise RuntimeError("The browser closed")
                self.buffer += chunk
            raw, self.buffer = self.buffer.split(b"\0", 1)
            reply = json.loads(raw)
            if reply.get("id") == self.number:
                if "error" in reply:
                    raise RuntimeError(reply["error"])
                return reply["result"]

    def run(self, script):
        reply = self.call("Runtime.evaluate", expression=script, returnByValue=True, awaitPromise=True)
        if "exceptionDetails" in reply:
            raise RuntimeError(reply["exceptionDetails"]["exception"].get("description"))
        return reply["result"].get("value")

    def close(self):
        os.kill(self.pid, signal.SIGTERM)
        os.waitpid(self.pid, 0)
        shutil.rmtree(self.profile, ignore_errors=True)


FIND = """function find(selector, root=document){
 const hit=root.querySelector(selector); if(hit) return hit;
 for(const el of root.querySelectorAll('*')) if(el.shadowRoot){const inner=find(selector,el.shadowRoot); if(inner) return inner}
 return null}"""

SETTLE = """(async()=>{await document.fonts.ready;
 for(const a of document.getAnimations()){try{a.finish()}catch{a.pause();a.currentTime=0}}
 for(const v of document.querySelectorAll('video,audio')){v.pause()}
 await new Promise(done=>setTimeout(done,250))})()"""

# The app window area: a window laid over the desktop wins, otherwise every visible app surface.
# The older feature examples draw their own small desktop inside a shadow root.
AREA = """(()=>{
 const shown=el=>{const r=el.getBoundingClientRect(),s=getComputedStyle(el);return r.width>1&&r.height>1&&s.visibility!=='hidden'&&+s.opacity>0};
 const of=(sel,root=document)=>[...root.querySelectorAll(sel)].filter(shown);
 // A surface embedded in a window is part of that window's picture.
 const inner=of('.approved-surface').find(el=>!el.closest('.window')&&el.shadowRoot?.querySelector('.cr-stage'))?.shadowRoot;
 const over=of('#overlay>.window');
 const parts=inner?[...of('.cr-stage>*',inner),...of('.cr-overlay>*',inner)]:over.length?[over.at(-1)]:of('#stage>*,#popover>*,#overlay>*');
 const boxes=parts.map(el=>el.getBoundingClientRect());
 if(!boxes.length)return null;
 const x=Math.max(0,Math.floor(Math.min(...boxes.map(r=>r.left)))),y=Math.max(0,Math.floor(Math.min(...boxes.map(r=>r.top))));
 return [x,y,Math.min(innerWidth,Math.ceil(Math.max(...boxes.map(r=>r.right))))-x,
  Math.min(innerHeight,Math.ceil(Math.max(...boxes.map(r=>r.bottom))))-y]
})()"""

# Cut the area out of a whole-window picture. Asking Chromium to clip instead mirrors the blur behind sheets.
CROP = """(async(data,x,y,w,h)=>{
 const source=new Blob([Uint8Array.from(atob(data),c=>c.charCodeAt(0))],{type:'image/png'});
 const canvas=new OffscreenCanvas(w*2,h*2);
 canvas.getContext('2d').drawImage(await createImageBitmap(source,x*2,y*2,w*2,h*2),0,0);
 const bytes=new Uint8Array(await (await canvas.convertToBlob()).arrayBuffer());
 let text='';for(let i=0;i<bytes.length;i+=32768)text+=String.fromCharCode(...bytes.subarray(i,i+32768));
 return btoa(text)})"""


def design_step(step):
    """A step of the click column: a selector, or "selector := text" to fill a field."""
    selector, mark, value = step.partition(" := ")
    return selector, value if mark else None


def render(rows, work):
    if (UI / "activities.html").is_file():
        subprocess.run([sys.executable, "-B", str(UI / "studio/build.py"), "--check"], check=True)
    snapshot = (UI / "studio/snapshot.js").read_text(encoding="utf-8")
    app = json.loads(snapshot[snapshot.index("window.snapshot = ") + 18:].rstrip().rstrip(";"))["app"]
    out = work / "design"
    out.mkdir(parents=True, exist_ok=True)
    index_file = out / "index.json"
    index = json.loads(index_file.read_text()) if index_file.is_file() else {}
    commit = stamp("docs/ui/studio", "docs/ui/studio.html")
    # The example page resolves artwork relative to docs/ui, so it has to sit there while it is open.
    page = UI / ".refresh-studio.html"
    page.write_text(app, encoding="utf-8")
    browser = Browser()
    failed = []
    try:
        browser.call("Page.navigate", url=page.as_uri())
        for _ in range(100):
            time.sleep(0.1)
            if browser.run("!!window.studio"):
                break
        known = set(browser.run("window.studio.catalog.map(x=>x.id)"))
        wanted = [row for row in rows if row["design"] and not row["language"]]
        if missing := sorted({row["design"] for row in wanted} - known):
            raise SystemExit("The studio has no example named: " + ", ".join(missing))
        for number, row in enumerate(wanted, 1):
            for tone in TONES:
                name = f"{tone}-{row['id']}"
                try:
                    browser.run(f"window.studio.show({json.dumps(row['design'])},'{tone}','ice-fold','folded-tail','fox')")
                    browser.run(SETTLE)
                    # A trailing " !" takes the frame straight after the last click, for states that pass by.
                    passing = row["click"].endswith(" !")
                    for step in filter(None, row["click"].removesuffix(" !").split(" >> ")):
                        selector, value = design_step(step)
                        act = "el.click()" if value is None else (
                            f"el.value={json.dumps(value)};el.dispatchEvent(new Event('input',{{bubbles:true}}))")
                        browser.run(f"(()=>{{{FIND};const el=find({json.dumps(selector)});"
                                    f"if(!el)throw Error('Nothing to click: '+{json.dumps(selector)});{act}}})()")
                        if not passing:
                            browser.run(SETTLE)
                    previous = None
                    for _ in range(10):
                        area = browser.run(AREA)
                        if not area:
                            raise RuntimeError("No app window on screen")
                        shot = browser.call("Page.captureScreenshot")["data"]
                        if passing or shot == previous:
                            break
                        previous = shot
                        browser.run(SETTLE)
                    else:
                        print("Still moving, kept the last frame:", name)
                    cut = browser.run(f"{CROP}({json.dumps(shot)},{','.join(map(str, area))})")
                    (out / (name + ".png")).write_bytes(base64.b64decode(cut))
                    index[name] = dict(example=row["design"], click=row["click"], commit=commit)
                except RuntimeError as error:
                    failed.append(f"{name}: {str(error).splitlines()[0]}")
                    (out / (name + ".png")).unlink(missing_ok=True)
                    index.pop(name, None)
            if number % 20 == 0:
                print(f"design {number}/{len(wanted)}", flush=True)
    finally:
        browser.close()
        page.unlink(missing_ok=True)
        index_file.write_text(json.dumps(index, indent=1, sort_keys=True) + "\n")
    print(f"design: {len(index)} images in {out}, {len(failed)} failed")
    for line in failed:
        print("  " + line)


def shot_command(arguments, out, tree, language=""):
    return [sys.executable, str(tree / "scripts/guest_check.py"), "shots", "--tree", str(tree),
            "--out", str(out), *(["--language", language] if language else []), *arguments]


def verified(folder):
    """Names that shots.sh accepted. A scene that failed can still leave a picture behind."""
    receipt = folder / "shots/receipt"
    return {line.split()[0] for line in receipt.read_text().splitlines()} if receipt.is_file() else set()


def shoot(rows, work, batch, tree, dry_run):
    native = {}
    for row in rows:
        if row["native"]:
            native.setdefault(row.get("language", ""), []).append(row["native"])
    jobs = [(language, scenes[first:first + batch]) for language, scenes in native.items()
            for first in range(0, len(scenes), batch)]
    started = datetime.datetime.now().strftime("%m%d-%H%M%S")
    failed, run = [], 0
    for language, some in jobs:
        pending = [f"{tone}:{scene}" for scene in some for tone in TONES]
        while pending:
            run += 1
            out = work / "shots" / f"{started}-{run:02}"
            command = shot_command(pending, out, tree, language)
            if dry_run:
                print(" ".join(command))
                break
            if subprocess.run(command).returncode == 0:
                break
            have = verified(out)
            missing = [a for a in pending if "-".join(a.split(":")[:3]) not in have]
            log = out / "log.txt"
            text = log.read_text(errors="replace") if log.is_file() else ""
            # shots.sh stops at the first scene it cannot verify. Skip that one and go on with the rest.
            broken = [a for a in missing if "No verified window for " + "-".join(a.split(":")[:3]) in text]
            if not broken:
                raise SystemExit("The VM job failed before any scene could be blamed. See " + str(log))
            failed += [f"{language} {scene}".strip() for scene in broken]
            pending = [a for a in missing if a not in broken]
    if failed:
        print("No verified window, fix these and rerun them with --ids:", " ".join(failed))


# Scene variants that photograph a window of the test host, not of the app.
HOST_WINDOWS = {"showsave"}


def native_names(row):
    scene, variant, _ = row["native"].split(":")
    return {tone: spoken(row.get("language"), f"{tone}-{scene}-{variant}") for tone in TONES}


def spoken(language, name):
    """The pictures of all languages have the same file names, so the language goes in front."""
    return f"{language}/{name}" if language else name


def screen_status(row, natives):
    """What the page calls a screen. Without the app's picture in every appearance it is no pair."""
    if not row["native"]:
        return "unpaired"
    if row["native"].split(":")[1] in HOST_WINDOWS or any(n not in natives for n in native_names(row).values()):
        return "waiting"
    return "pair" if row["design"] else "native"


# Pictures of this commit and before it show screens that have changed a lot since.
OLD_BUILD = "7bb4de4"


def older_build(commit):
    # Git answers 128 for a commit of the history before the rename, and that is an older build too.
    command = ["git", "-C", str(ROOT), "merge-base", "--is-ancestor", commit.split("+")[0], OLD_BUILD]
    return subprocess.run(command, stderr=subprocess.DEVNULL).returncode != 1


def native_images(folders):
    """Name of a picture to (path, app commit, run). A later run replaces an earlier one."""
    images = {}
    for folder in folders:
        result = folder / "result.json"
        if not result.is_file():
            raise SystemExit("Not a guest_check result folder: " + str(folder))
        data = json.loads(result.read_text())
        commit = data["commit"] + ("+edits" if data["uncommitted"] else "")
        for name in verified(folder):
            images[spoken(data.get("language"), name)] = (folder / "shots" / (name + ".png"), commit, folder.name)
    return images


class Packs:
    def __init__(self, work, cwebp):
        self.cache = work / "webp"
        self.cache.mkdir(parents=True, exist_ok=True)
        self.cwebp = cwebp
        self.open = {}
        self.done = {}

    def add(self, group, directory, path):
        raw = path.read_bytes()
        if raw[:8] != b"\x89PNG\r\n\x1a\n":
            raise SystemExit("Not a PNG: " + str(path))
        target = self.cache / (hashlib.sha256(raw).hexdigest() + ".webp")
        if not target.is_file():
            subprocess.run([self.cwebp, "-quiet", "-q", "93", "-m", "5", "-alpha_q", "100", "-sharp_yuv",
                            "-metadata", "icc", str(path), "-o", str(target)], check=True)
        body = target.read_bytes()
        digest = hashlib.sha256(body).hexdigest()[:20]
        number, records, size = self.open.get(group, (1, {}, 0))
        if size > PACK_BYTES:
            self.write(group, directory, number, records)
            number, records, size = number + 1, {}, 0
        records[digest] = base64.b64encode(body).decode("ascii")
        self.open[group] = (number, records, size + len(body))
        return [f"{group}-{number}", digest], struct.unpack(">II", raw[16:24]), hashlib.sha256(raw).hexdigest()

    def write(self, group, directory, number, records):
        name = f"{group}-{number}"
        source = f"{directory}/frost/{name}.js"
        data = ("window.copyFrostFrames(" + json.dumps(name) + "," + json.dumps(records) + ");\n").encode("ascii")
        (UI / source).parent.mkdir(parents=True, exist_ok=True)
        (UI / source).write_bytes(data)
        self.done[name] = dict(count=len(records), bytes=len(data), sha256=hashlib.sha256(data).hexdigest(), src=source)

    def finish(self):
        for group, (number, records, _) in self.open.items():
            self.write(group, "design-frames" if "-design-" in group else "native-frames", number, records)
        return self.done


def page(work, folders, cwebp, app_commit=None):
    rows = scenes()
    design_index = work / "design/index.json"
    designs = json.loads(design_index.read_text()) if design_index.is_file() else {}
    natives = native_images(folders)
    packs = Packs(work, cwebp)
    frames, entries, trace = {}, [], {}
    for row in rows:
        status = screen_status(row, natives)
        entry = dict(id=row["id"], title=row["title"], group=row["section"], note=row["note"], left=[], right=[],
                     reason=row["reason"], status=status, language=row["language"])
        for side, kind, directory in (("left", "frost", "design-frames"), ("right", "native", "native-frames")):
            if not (row["design"] if side == "left" else row["native"] and status != "waiting"):
                continue
            key = "design-" + row["base"] if side == "left" else "native-" + row["id"]
            entry[side] = [key]
            if key in frames:
                continue
            frame = dict(title=row["title"], kind=kind, points={})
            if side == "left":
                frame["url"] = "studio.html#" + row["design"]
                frame["example"] = row["design"]
            else:
                frame["scene"] = row["native"].rsplit(":", 1)[0]
            for tone in TONES:
                if side == "left":
                    name = f"{tone}-{row['id']}"
                    saved = designs.get(name)
                    if not saved or (saved["example"], saved["click"]) != (row["design"], row["click"]):
                        continue
                    path, commit, run = work / "design" / (name + ".png"), saved["commit"], "studio"
                else:
                    name = native_names(row)[tone]
                    path, commit, run = natives[name]
                asset, (width, height), digest = packs.add(
                    f"now-{'design' if side == 'left' else 'native'}-{tone}", directory, path)
                frame[tone] = asset
                frame[tone + "Commit"] = commit
                frame["points"][tone] = [width / 2, height / 2]
                trace[f"{side}/{tone}/{row['id']}"] = dict(commit=commit, run=run, png=digest)
            frames[key] = frame
            if side == "right" and any(older_build(frame[t + "Commit"]) for t in TONES):
                entry["note"] = " ".join(filter(None, [entry["note"], "App picture from an older build."]))
        entries.append(entry)
    app = sorted({v["commit"] for k, v in trace.items() if k.startswith("right/")})
    design = sorted({v["commit"] for k, v in trace.items() if k.startswith("left/")})
    index = dict(schema=3, product="CopyFrost", date=datetime.date.today().isoformat(),
                 appCommit=app_commit or ", ".join(app) or "none", designCommit=", ".join(design) or "none",
                 platform="macOS test host in the VM, 2x", entries=entries, frames=frames, packs=packs.finish(),
                 aliases=ALIASES)
    stale = {p for d in ("design-frames", "native-frames") for p in (UI / d / "frost").glob("now-*.js")}
    for path in stale - {UI / record["src"] for record in index["packs"].values()}:
        path.unlink()
    (UI / "native-frames/frost/now-index.json").write_text(json.dumps(trace, indent=1, sort_keys=True) + "\n")
    with tempfile.TemporaryDirectory() as folder:
        (Path(folder) / "compare.json").write_text(json.dumps(index), encoding="utf-8")
        board = runpy.run_path(str(UI / "build-copyfrost.py"))["board"]
        (UI / "compare.html").write_bytes(board("compare", Path(folder)))
    print("compare.html:", summary(index))


# The pictures of the user guide on main: file name to rows of shots.sh scenes. The three views select code or Markdown.
README = {"menu": [["media-menu:before:n"]],
          "history": [["history:do-pickcode:n", "peek:do-peekmarkdown:n"], ["media-strip:do-stripcode:n"]]}
# The desktop of the test Mac, so the pointer of the menu keeps its background.
DESKTOP = {"light": "rgb(213,229,244)", "dark": "rgb(24,40,57)"}


def readme_rows():
    return [dict(native=scene) for lines in README.values() for line in lines for scene in line]


def readme_commit(natives):
    """The one app commit of all pictures of the user guide. Users must not see a mix of builds."""
    names = [native_names(row)[tone] for tone in TONES for row in readme_rows()]
    missing = [name for name in names if name not in natives]
    if missing:
        raise SystemExit("No app picture for: " + ", ".join(missing))
    commits = sorted({natives[name][1] for name in names})
    if len(commits) > 1:
        raise SystemExit("The pictures come from different builds: " + ", ".join(commits))
    if commits[0].endswith("+edits"):
        raise SystemExit("The pictures come from a tree with edits. Commit first, then take them again.")
    if older_build(commits[0]):
        raise SystemExit("The pictures come from an older build: " + commits[0])
    return commits[0]


def readme(work, folders, cwebp, out):
    """Lay whole app windows side by side on the desktop color. Nothing inside a window is changed."""
    natives = native_images(folders)
    commit = readme_commit(natives)
    shots = {}
    browser = Browser()
    try:
        browser.call("Emulation.setDefaultBackgroundColorOverride", color=dict(r=0, g=0, b=0, a=0))
        for tone in TONES:
            for name, lines in README.items():
                body = ""
                for line in lines:
                    body += '<div class="line">'
                    for scene in line:
                        path = natives[native_names(dict(native=scene))[tone]][0]
                        data = base64.b64encode(path.read_bytes()).decode()
                        body += f'<div class="{"menu" if name == "menu" else "window"}"><img src="data:image/png;base64,{data}"></div>'
                    body += "</div>"
                shade = ".45" if tone == "dark" else ".22"
                page = f"""<style>body{{margin:0;display:inline-block}}img{{display:block;zoom:.5}}
                    #area{{display:inline-block;padding:32px;border-radius:16px;background:{DESKTOP[tone]}}}
                    .line{{display:flex;justify-content:center;gap:28px}}.line+.line{{margin-top:28px}}
                    .window{{border-radius:12px;overflow:hidden;box-shadow:0 10px 28px rgba(0,0,0,{shade})}}
                    .menu{{overflow:hidden;margin-top:-6px;mask:linear-gradient(90deg,#0000,#000 9px calc(100% - 9px),#0000),
                    linear-gradient(#000 calc(100% - 9px),#0000);mask-composite:intersect}}.menu img{{margin-top:-4px}}</style><div id="area">{body}</div>"""
                browser.run(f"document.open();document.write({json.dumps(page)});document.close()")
                browser.run("(async()=>{for(const i of document.images)await i.decode()})()")
                width, height = browser.run("(()=>{const r=document.querySelector('#area').getBoundingClientRect();"
                                            "return [Math.ceil(r.width),Math.ceil(r.height)]})()")
                browser.call("Emulation.setDeviceMetricsOverride", width=width, height=height, deviceScaleFactor=2, mobile=False)
                shot = work / f"readme-{name}-{tone}.png"
                shot.write_bytes(base64.b64decode(browser.call("Page.captureScreenshot")["data"]))
                shots[shot] = (out / f"{name}-{tone}.webp", width * 2, height * 2)
    finally:
        browser.close()
    # The old pictures stay until all new ones are there.
    out.mkdir(parents=True, exist_ok=True)
    for shot, (target, width, height) in shots.items():
        subprocess.run([cwebp, "-quiet", "-q", "88", "-m", "6", "-sharp_yuv", str(shot), "-o", str(target)], check=True)
        print(f"{target.name}: {width} x {height}, {target.stat().st_size // 1024} KB, app {commit}")


# The screens on the design page, docs/ui/README.md: file name to studio example.
STUDIO = {"history": "match-history", "strip": "match-strip", "menu": "match-menu",
          "settings": "settings", "setup": "setup-1", "transform": "match-transform"}
# Choose the Transform button, as a click in Inspect does.
INSPECT = """pick([...doc.querySelectorAll('button')].find(el=>el.innerText.trim()==='Transform'&&el.getClientRects().length))"""


def studio(work, cwebp, out):
    """The studio with the workflow of a selected control, then only the desktop inside it for each screen."""
    shots = {}
    browser = Browser()

    def size(width, height):
        browser.call("Emulation.setDeviceMetricsOverride", width=width, height=height, deviceScaleFactor=2, mobile=False)

    def show(name):
        browser.run(f"location.hash={json.dumps(name)}")
        browser.run(SETTLE)
        if browser.run("current.id") != name:
            raise SystemExit("The studio has no example named: " + name)

    def take(name, tone):
        browser.run(SETTLE.replace("document", "doc"))
        shot = work / f"studio-{name}-{tone}.png"
        shot.write_bytes(base64.b64decode(browser.call("Page.captureScreenshot")["data"]))
        shots[shot] = out / f"{name}-{tone}.webp"

    try:
        size(1440, 900)
        browser.call("Page.navigate", url=(UI / "studio.html").as_uri())
        for _ in range(100):
            time.sleep(0.1)
            if browser.run("document.readyState==='complete'&&!!document.querySelector('#count')?.textContent"):
                break
        for tone in TONES:
            browser.run(f"$('#theme').value='{tone}';$('#theme').onchange()")
            show(STUDIO["history"])
            browser.run(INSPECT)
            browser.run("showTab('Workflow')")
            take("studio", tone)
            browser.run("showTab('Specification')")
            browser.run("setMode(false)")
        size(*VIEWPORT)
        browser.run("document.head.insertAdjacentHTML('beforeend','<style>iframe{position:fixed!important;inset:0;"
                    "transform:none!important;z-index:99}body>*:not(main),aside{visibility:hidden}</style>')")
        for tone in TONES:
            browser.run(f"$('#theme').value='{tone}';$('#theme').onchange()")
            for name, example in STUDIO.items():
                show(example)
                take(name, tone)
    finally:
        browser.close()
    out.mkdir(parents=True, exist_ok=True)
    for shot, target in shots.items():
        width = 1440 if "studio" in target.name else VIEWPORT[0]
        subprocess.run([cwebp, "-quiet", "-q", "82", "-m", "6", "-sharp_yuv", "-resize", str(width), "0", str(shot), "-o", str(target)], check=True)
        print(f"{target.name}: {target.stat().st_size // 1024} KB")


# Links in the gallery and in older notes that used the previous pair names.
ALIASES = {old: [new, 1] for old, new in {
    "history-after": "history-pinned", "history-layout": "history-view-options", "peek-keyboard": "peek-keyboard",
    "media-menu-before": "menu", "strip-options": "strip-options", "strip-peek": "strip-peek",
    "image-info": "history-details", "proxy-history-bin": "proxy-bin", "settings-general-before": "general-0", "updates-0": "updates-1",
}.items()}


def summary(index):
    entries = index["entries"]
    count = lambda status: sum(e["status"] == status for e in entries)
    spoken_in = len({e["language"] for e in entries if e["language"]})
    images = {side: sum(tone in f for f in index["frames"].values() if f["kind"] == side for tone in TONES)
              for side in ("frost", "native")}
    return (f"{len(entries)} screens, {spoken_in} more languages, {count('pair')} paired, {count('unpaired')} design only, "
            f"{count('native')} native only, {count('waiting')} without a native picture; images design {images['frost']}, native {images['native']}; "
            f"app {index['appCommit']}, design {index['designCommit']}")


def gallery():
    """Bring the counts and dates of the four gallery blocks up to date."""
    text = (UI / "compare.html").read_text(encoding="utf-8")
    index = json.JSONDecoder().raw_decode(text.split('<script id="index" type="application/json">')[1])[0]
    english = [e for e in index["entries"] if not e["language"]]
    languages = {e["language"] for e in index["entries"] if e["language"]}
    count = {s: sum(e["status"] == s for e in english) for s in ("pair", "unpaired", "native", "waiting")}
    path = UI / "gallery.html"
    body = path.read_text(encoding="utf-8")

    def swap(pattern, replacement):
        nonlocal body
        body, found = re.subn(pattern, lambda m: m[1] + replacement + m[2], body, flags=re.S)
        if found != 1:
            raise SystemExit(f"gallery.html: expected one {pattern[:50]!r}, found {found}")

    def day(iso):
        date = datetime.date.fromisoformat(iso)
        return f'datetime="{iso}">{date.day} {date:%b %Y}'

    parts = [f"{count['pair']} screens side by side", f"{count['unpaired']} design only", f"{count['native']} app only"]
    parts.append(f"{len(LANGUAGE_SCREENS)} screens in {len(languages)} languages")
    if count["waiting"]:
        parts.append(f"{count['waiting']} without a picture of the app")
    swap(r'(<span id="compare-count">)[^<]*(</span>)', ", ".join(parts))
    swap(r'(<time id="compare-date" )[^<]*(</time>)', day(index["date"]))
    for paths in re.findall(r'<time data-paths="([^"]+)"', body):
        last = subprocess.run(["git", "log", "-1", "--format=%as", "--", *paths.split()], cwd=ROOT,
                              capture_output=True, text=True, check=True).stdout.strip()
        swap(f'(<time data-paths="{re.escape(paths)}" )[^<]*(</time>)', day(last))
    path.write_text(body, encoding="utf-8")
    print("gallery.html: " + ", ".join(parts))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("step", choices=("design", "shots", "page", "gallery", "all", "studio", "readme-shots", "readme"))
    parser.add_argument("--ids", help="comma-separated screen ids for design and shots; languages stands for all screens in other languages")
    parser.add_argument("--work", type=Path, default=WORK, help="local images and caches, kept out of git")
    parser.add_argument("--shots", type=Path, action="append", help="guest_check result folder, repeatable; default: all under --work")
    parser.add_argument("--app-commit", help="one commit for the page header, when later commits change no picture")
    parser.add_argument("--batch", type=int, default=10, help="screens per VM job")
    parser.add_argument("--tree", type=Path, default=ROOT, help="worktree whose app is photographed")
    parser.add_argument("--cwebp", default=shutil.which("cwebp") or "/opt/homebrew/bin/cwebp")
    parser.add_argument("--dry-run", action="store_true", help="print the VM commands only")
    args = parser.parse_args()
    work = args.work.resolve()
    rows = scenes(args.ids)
    if args.step in ("design", "all"):
        render(rows, work)
    if args.step == "studio":
        work.mkdir(parents=True, exist_ok=True)
        studio(work, args.cwebp, UI / "assets/studio")
    if args.step == "readme-shots":
        shoot(readme_rows(), work, args.batch, args.tree.resolve(), args.dry_run)
    if args.step in ("shots", "all"):
        shoot(rows, work, args.batch, args.tree.resolve(), args.dry_run)
    if args.step in ("page", "all", "readme") and not args.dry_run:
        folders = [p.resolve() for p in args.shots] if args.shots else sorted(
            (p.parent for p in (work / "shots").glob("*/result.json")), key=lambda p: (p / "result.json").stat().st_mtime)
        if args.step == "readme":
            readme(work, folders, args.cwebp, ROOT / "docs/release/docs/images")
        else:
            page(work, folders, args.cwebp, args.app_commit)
    if args.step in ("gallery", "all") and not args.dry_run:
        gallery()


if __name__ == "__main__":
    main()
