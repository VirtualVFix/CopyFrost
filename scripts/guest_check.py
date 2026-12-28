#!/usr/bin/env python3
# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later

"""Build and test one CopyFrost worktree inside the isolated test VM.

Only one job can use the VM, so every run waits for its turn. Results go to --out,
by default ~/projects/CopyFrost-archive/work/checks/<time>-<tree>-<command>.
"""

import argparse
import contextlib
import fcntl
import hashlib
import io
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tarfile
import tempfile
import time

HERE = Path(__file__).resolve().parent
TART = Path.home() / ".local/share/macos-sandbox/tart.app/Contents/MacOS/tart"
GUEST = "copyfrost-mac-test"
JOB = "/Users/admin/copyfrost-job"
LOCK = Path.home() / ".local/state/copyfrost/guest.lock"
QUEUE = LOCK.parent / "queue"
CHECKS = Path.home() / "projects/CopyFrost-archive/work/checks"
# The languages of the project with the region that sets dates and numbers in a screenshot.
REGIONS = {"de": "de_DE", "ja": "ja_JP", "fr": "fr_FR", "es": "es_ES", "zh-Hans": "zh-Hans_CN", "ko": "ko_KR", "ru": "ru_RU",
           "it": "it_IT", "zh-Hant": "zh-Hant_TW", "pt-BR": "pt_BR", "nl": "nl_NL"}
SLICE = 4 * 1024 * 1024
BUNDLE = "CopyFrostNativeUITests"
# Megabytes of messages from the app after which a UI run is stopped. A normal run prints well under one.
FLOOD = 100

# The only package tests a unit run may skip. Any other skip fails it, a filtered run too.
NEEDS_ENCLAVE = "needs Secure Enclave hardware"
NEEDS_APP = "needs another running app as the paste target"
ALLOWED_SKIPS = {
    "SecureEnclaveKeyWrapTests testECIESAlgorithmSupportedOnThisSE": NEEDS_ENCLAVE,
    "SecureEnclaveKeyWrapTests testTransientSEWrapUnwrapRoundTrips": NEEDS_ENCLAVE,
    "SecureEnclaveKeyWrapTests testWrappedBlobIsExpectedSize": NEEDS_ENCLAVE,
    "PasteCoordinatorTests testRemembersFrontmostApp": NEEDS_APP,
    "PasteCoordinatorTests testOwnProcessFrontmostDoesNotClobberPreviousTarget":
        "needs a session where this process is the running app, and another app",
    "PasteCoordinatorTests testNilFrontmostKeepsPreviousTarget": NEEDS_APP,
}

ISOLATED = r"""
test "$(/usr/sbin/sysctl -n hw.model | cut -c1-10)" = VirtualMac
for f in -inet -inet6; do /sbin/route -n get "$f" default 2>&1 | grep -qF "not in table"; done
if /sbin/mount | grep -Eiq "(virtiofs|osxfuse|smbfs|webdav|sshfs|nfs)"; then echo "shared mount found"; exit 6; fi
test "$(/usr/bin/stat -f %Su /dev/console)" = "$(/usr/bin/id -un)"
test "$(cat "$G/marker")" = copyfrost-job-1
"""

# The holder's pid is inside the file, so a run whose host side was killed can be told from a live one.
CLAIM = r"""
for n in $(seq 1 720); do
  if [ ! -e "$G/busy" ]; then break; fi
  p=$(cat "$G/busy" 2>/dev/null || true)
  if [ -z "$p" ] || ! kill -0 "$p" 2>/dev/null; then rm -f "$G/busy"; break; fi
  sleep 5
done
test ! -e "$G/busy"
echo $$ > "$G/busy"
trap 'rm -f "$G/busy"' EXIT
export PATH="$G/bin:/usr/bin:/bin:/usr/sbin:/sbin" GIT_CONFIG_GLOBAL="$G/offline.gitconfig" GIT_TERMINAL_PROMPT=0
export TEST_RUNNER_COPYFROST_UI_GUEST=""" + GUEST + r""" TEST_RUNNER_COPYFROST_NATIVE_REVIEW=1
"""

XCODE = r"""
for p in CopyFrost CopyFrostUITestHost; do if /usr/bin/pgrep -x "$p" >/dev/null; then echo "$p is already running"; exit 75; fi; done
xcodegen generate --quiet
pins=CopyFrost.xcodeproj/project.xcworkspace/xcshareddata/swiftpm
mkdir -p "$pins"; cp Package.resolved "$pins/Package.resolved"
xc() { xcodebuild "$@" -project CopyFrost.xcodeproj -scheme CopyFrost -configuration "${CONFIGURATION:-Debug}" -derivedDataPath "$G/dd" \
  -scmProvider system -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile -skipPackageUpdates \
  -jobs 2 -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO; }
"""


def fail(message, code=1):
    print(message, flush=True)
    raise SystemExit(code)


def guest(script, data=None, timeout=600):
    command = [str(TART), "exec"] + (["-i"] if data is not None else []) + [GUEST, "/bin/bash", "-c",
               "set -eu; umask 077; export G=" + JOB + '; cd "$G"\n' + script]
    return subprocess.run(command, input=data, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=timeout)


def must(result, what):
    if result.returncode:
        fail(f"{what} failed ({result.returncode}): " + (result.stderr + result.stdout).decode(errors="replace")[-1500:])
    return result.stdout


def ahead(ticket):
    """Runs that asked for the VM earlier and are still alive. The ticket name is <time>-<pid>."""
    earlier = []
    for other in sorted(QUEUE.iterdir()):
        if other.name >= ticket.name:
            break
        try:
            os.kill(int(other.name.split("-")[1]), 0)
            earlier.append(other)
        except ProcessLookupError:
            other.unlink(missing_ok=True)
    return earlier


@contextlib.contextmanager
def turn(label, first=False):
    """Wait for the VM, first come, first served. The lock decides, the tickets only keep the order."""
    QUEUE.mkdir(parents=True, exist_ok=True)
    ticket = QUEUE / f"{time.time_ns() // (10 if first else 1):020d}-{os.getpid()}"
    ticket.write_text(label)
    try:
        with LOCK.open("a+") as lock:
            started = time.time()
            told = False
            while True:
                earlier = ahead(ticket)
                if not earlier:
                    try:
                        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                        break
                    except BlockingIOError:
                        pass
                if not told:
                    lock.seek(0)
                    print(f"Waiting for the VM, in use by: {lock.read().strip() or 'another run'}, {len(earlier)} more ahead", flush=True)
                    told = True
                time.sleep(3)
            ticket.unlink(missing_ok=True)
            lock.seek(0)
            lock.truncate()
            lock.write(f"{label} since {time.strftime('%H:%M:%S')}")
            lock.flush()
            if told:
                print(f"VM free after {time.time() - started:.0f} s", flush=True)
            try:
                yield
            finally:
                lock.seek(0)
                lock.truncate()
    finally:
        ticket.unlink(missing_ok=True)


def send(name, body):
    digest = hashlib.sha256(body).hexdigest()
    must(guest(f": > {name}.part"), "Upload")
    for start in range(0, len(body), SLICE):
        piece = body[start:start + SLICE]
        for _ in range(3):
            r = guest(f"cat > {name}.slice; shasum -a 256 {name}.slice", piece)
            if r.returncode == 0 and r.stdout.decode().split()[0] == hashlib.sha256(piece).hexdigest():
                break
            time.sleep(1)
        else:
            fail("Upload was cut off three times.")
        must(guest(f"cat {name}.slice >> {name}.part; rm {name}.slice"), "Upload")
    must(guest(f'test "$(shasum -a 256 {name}.part | cut -d" " -f1)" = {digest}; mv {name}.part {name}'), "Upload check")


# Swift's incremental build trusts what a failed one left behind, and then links or runs old code. Our own modules are
# rebuilt from nothing when the last build in the folder did not finish, and always for the full check. The marker of
# an unfinished build lies in the build folder, so it goes along when the folder is put away, taken back or cloned.
# SwiftPM's saved plan goes too, because it writes each module's Info.plist only while planning.
FRESH = ('rm -rf "$G"/work/.build/arm64-apple-macosx/*/CopyFrost*.build "$G"/dd/Build/Intermediates.noindex/CopyFrost.build'
         ' "$G"/work/.build/*.yaml "$G"/work/.build/arm64-apple-macosx/*/*description.json')
BUILT = r"""if grep -qE "Build complete!|Testing started|TEST BUILD SUCCEEDED" "$R/log"; then rm -f "$G/work/unfinished"; fi"""

# Each worktree keeps its own sources and build output, so switching between packages doesn't rebuild everything.
# They are swapped into the same path because SwiftPM and Xcode start over when the path changes. A new worktree
# starts from an APFS clone of the last one, which takes no space until files differ.
SWAP = r"""
for n in $(seq 1 100); do if [ -e busy ] && kill -0 "$(cat busy)" 2>/dev/null; then sleep 5; else break; fi; done
if [ -e busy ] && kill -0 "$(cat busy)" 2>/dev/null; then echo "An earlier run is still active in the VM"; exit 75; fi
# On a nearly full disk macOS keeps purging caches, which takes the VM's two CPUs away from the tests.
room() {
  while [ "$(df -m /System/Volumes/Data | awk 'END{print $4}')" -lt 6000 ]; do
    old=$(ls -1tr trees 2>/dev/null | head -1); [ -n "$old" ] || break; rm -rf "trees/$old"
  done
}
# A run that was cut off leaves its recording behind. Make room before the switch, which fails on a full disk.
rm -rf results/*/run.xcresult
room
last=$(cat current 2>/dev/null || echo unnamed)
if [ "$last" != "$tree" ]; then
  mkdir -p trees
  [ ! -d "trees/$last" ] || rm -rf "trees/$last"
  mkdir "trees/$last"
  for d in work dd; do [ ! -d $d ] || mv $d "trees/$last/$d"; done
  if [ ! -d "trees/$tree" ]; then cp -cRp "trees/$last" "trees/$tree"; fi
  for d in work dd; do [ ! -d "trees/$tree/$d" ] || mv "trees/$tree/$d" $d; done
  rm -rf "trees/$tree"; touch "trees/$last"
  mkdir -p work
  echo "$tree" > current
fi
if [ -e work/unfinished ]; then """ + FRESH + r"""; fi
room
"""


def tree_state(tree):
    git = lambda *args: subprocess.run(["git", "-C", str(tree), *args], capture_output=True, text=True).stdout.strip()
    return git("rev-parse", "--short", "HEAD"), bool(git("status", "--porcelain"))


def stage(tree):
    """Copy the worktree's build inputs, uncommitted edits included. Unchanged files keep their dates, so builds stay incremental.
    Returns the manifest with the commit and the uncommitted state, read here because the branch can move while the job runs."""
    label = re.sub(r"[^A-Za-z0-9-]", "-", tree.name)
    must(guest(ISOLATED + f"tree={label}\n" + SWAP), "Switching the build folder")
    commit, dirty = tree_state(tree)
    with tempfile.TemporaryDirectory() as folder:
        archive = Path(folder) / "inputs.tar.gz"
        r = subprocess.run([sys.executable, str(tree / "scripts/stage-guest.py"), str(archive)],
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        if r.returncode:
            fail("Packaging the worktree failed: " + r.stdout[-800:])
        manifest = re.search(r"Input manifest SHA-256 ([0-9a-f]{64})", r.stdout)[1]
        send("inputs.tar.gz", archive.read_bytes())
    must(guest(ISOLATED + r"""
rm -rf incoming; mkdir incoming; tar -xzpf inputs.tar.gz -C incoming; rm inputs.tar.gz
(cd incoming; shasum -a 256 -c inputs.sha256 --quiet; test -z "$(find . -type l)")
for d in Sources Tests UITests UITestHost scripts; do mkdir -p "work/$d"; rsync -rcp --delete "incoming/$d/" "work/$d/"; done
for f in Package.swift Package.resolved project.yml LICENSE Makefile inputs.sha256; do
  cmp -s "incoming/$f" "work/$f" || cp "incoming/$f" "work/$f"; done
rm -rf incoming
cd work; shasum -a 256 -c inputs.sha256 --quiet
"""), "Staging")
    return manifest, (commit, dirty)


def start_script(name, manifest, builds_here=True):
    return ISOLATED + CLAIM + f"""
cd "$G/work"
test "$(shasum -a 256 inputs.sha256 | cut -d' ' -f1)" = {manifest}
R="$G/results/{name}"; mkdir -p "$R"
ls -1dt "$G"/results/*/ | tail -n +7 | while read -r old; do rm -rf "$old"; done
{"touch unfinished" if builds_here else ""}
if [ ! -d .build/checkouts/GRDB.swift ]; then swift package resolve --force-resolved-versions > "$R/resolve.log" 2>&1 || {{ tail -20 "$R/resolve.log"; exit 1; }}; fi
"""


def problems(text):
    keep = [line for line in text.splitlines() if re.search(r"(: error: |^error: |: warning: |failed \(|SIGABRT|Fatal error|unexpected signal)", line)]
    return list(dict.fromkeys(line.replace(JOB + "/work/", "").strip()[:420] for line in keep))


def report(out, name, manifest, state, ok, lines, started, **more):
    commit, dirty = state
    result = dict(name=name, passed=ok, commit=commit, uncommitted=dirty, manifest=manifest, seconds=round(time.time() - started), **more, summary=lines)
    (out / "result.json").write_text(json.dumps(result, indent=2) + "\n")
    print("\n".join(lines))
    print(("PASS " if ok else "FAIL ") + name, commit + ("+edits" if dirty else ""), "manifest", manifest[:12],
          f"{result['seconds']} s", "log:", out, flush=True)
    raise SystemExit(0 if ok else 1)


def bounded(command, limit):
    """Run the command in its own process group and end it at the limit, so one hanging test cannot hold the VM."""
    return f"""
code=0; set -m; : > "$R/log"
{command} >> "$R/log" 2>&1 & job=$!
( sleep {limit}; echo "error: stopped after {limit} s" >> "$R/log"; kill -TERM -$job; sleep 5; kill -KILL -$job ) 2>/dev/null & dog=$!
wait $job || code=$?
kill -TERM -$dog 2>/dev/null || true; wait $dog 2>/dev/null || true
if grep -q "^error: stopped after" "$R/log"; then pkill -KILL -x xctest || true; fi
{BUILT}
cat "$R/log"; exit $code"""


def unfinished(text):
    """The test that was running when the log ends."""
    last = None
    for name, state in re.findall(r"Test Case '-\[(.+?)\]' (started|passed|failed|skipped)", text):
        last = name if state == "started" else None
    return last


def unexpected_skips(text):
    """Skipped tests that aren't on the list, from XCTest and Swift Testing output."""
    names = [found[1] for found in re.findall(r"Test Case '-\[(?:(\w+)\.)?(.+?)\]' skipped", text)]
    names += re.findall(r"^\W*Test (?!Case )(.+?) skipped\b", text, re.MULTILINE)
    return list(dict.fromkeys(name for name in names if name not in ALLOWED_SKIPS))


def feature(value):
    if not re.fullmatch(r"COPYFROST_[A-Z_]+", value) or f'"{value}"' not in (HERE.parent / "Package.swift").read_text():
        raise argparse.ArgumentTypeError("not a feature in Package.swift")
    return value


def test_filter(value):
    """Refused before the job joins the queue, not when its turn comes."""
    if value and not re.fullmatch(r"[A-Za-z0-9_.|/()+-]+", value):
        raise argparse.ArgumentTypeError("only letters, digits and _ . | / ( ) + - work here")
    return value


def unit(args, out, name):
    started = time.time()
    manifest, state = stage(args.tree)
    command = "swift build" if args.command == "build" else "swift test"
    command += " --disable-automatic-resolution --jobs 2" + (" -c release" if args.release else "")
    if args.command == "build":
        command += " --build-tests"
    elif args.filter:
        command += f" --filter '{args.filter}'"
    limit = 3600 if args.release else 1800
    off = "".join(f"export {feature}=0\n" for feature in args.off)
    r = guest(start_script(name, manifest) + off + bounded(command, limit), timeout=limit + 300)
    text = (r.stdout + r.stderr).decode(errors="replace")
    (out / "log.txt").write_text(text)
    totals = re.findall(r"Executed (\d+) tests?, with (?:(\d+) tests? skipped and )?(\d+) failures?", text)
    swift_testing = re.findall(r"Test run with (\d+) tests?.*?(passed|failed)", text)
    lines = problems(text)[:args.lines]
    ran = max([int(t[0]) for t in totals], default=0) + sum(int(t[0]) for t in swift_testing)
    ok = r.returncode == 0
    if not ok and (hanging := unfinished(text)):
        lines.append(f"Never finished: {hanging}")
    if args.command == "unit":
        skipped = max([int(t[1] or 0) for t in totals], default=0)
        failures = max([int(t[2]) for t in totals], default=0)
        lines.append(f"Tests run {ran}, failures {failures}, skipped {skipped}")
        if ran == 0:
            lines.append("No tests ran. Check the filter or the build errors above.")
            ok = False
        if unexpected := unexpected_skips(text):
            lines += [f"Skipped and not on the list: {test}" for test in unexpected]
            ok = False
    if not ok and len(lines) < 3:
        lines.append(text[-1500:])
    report(out, name, manifest, state, ok, lines, started)


def ui_tests(tree, system):
    """Every native UI test in the worktree, or the ones that are repeated in the System appearance."""
    found = []
    for path in sorted((tree / "UITests").glob("*.swift")):
        current = None
        for line in path.read_text().splitlines():
            if kind := re.search(r"\b(?:class|extension) (\w+Tests)\b", line):
                current = kind[1]
            if test := re.match(r"\s+(?:@MainActor )?func (test\w+)\(\)", line):
                found.append(f"{current}/{test[1]}")
    if system:
        wanted = (HERE / "guest/system-tests.txt").read_text().split()
        if missing := sorted(set(wanted) - set(found)):
            fail("scripts/guest/system-tests.txt names tests that no longer exist: " + ", ".join(missing))
        return wanted
    return found


def not_run(only, tests):
    """The classes and tests that were asked for but aren't in the results. xcodebuild ignores a name it doesn't know."""
    ran = set()

    def collect(node):
        if node.get("nodeType") == "Test Case":
            test = node.get("nodeIdentifier", "").removesuffix("()")
            ran.update((test, test.split("/")[0]))
        for child in node.get("children", []):
            collect(child)

    for node in tests.get("testNodes", []):
        collect(node)
    return [item for item in only if item not in ran]


def run_ui(out, name, manifest, only, system, timeout=21600):
    """Run the named tests once. Returns whether all passed, the counts and the problem lines."""
    selection = " ".join(f"-only-testing:{BUNDLE}/{item}" for item in only)
    r = guest(start_script(name, manifest) + ("export TEST_RUNNER_COPYFROST_UI_SYSTEM=1\n" if system else "") + XCODE + f"""
rm -rf "$R/run.xcresult"
: > "$R/log"  # both writers append, or xcodebuild overwrites the note below
code=0; xc test -parallel-testing-enabled NO -resultBundlePath "$R/run.xcresult" {selection} >> "$R/log" 2>&1 & job=$!
while kill -0 $job 2>/dev/null; do
  sleep 3
  if [ -n "$(find "$R/run.xcresult" -name 'StandardOutputAndStandardError*' -size +{FLOOD}M 2>/dev/null | head -1)" ]; then
    echo "error: stopped, the app printed more than {FLOOD} MB, most of it:" \
      "$(find "$R/run.xcresult" -name 'StandardOutputAndStandardError*' -exec tail -c 2000 {{}} + | tail -2 | head -1 | cut -c1-120)" >> "$R/log"
    pkill -x CopyFrostUITestHost || true; pkill -TERM -x xcodebuild || true; break
  fi
done
wait $job || code=$?
{BUILT}
cat "$R/log"
if [ -d "$R/run.xcresult" ]; then
  xcrun xcresulttool get test-results summary --path "$R/run.xcresult" > "$R/summary.json" || true
  xcrun xcresulttool get test-results tests --path "$R/run.xcresult" > "$R/tests.json" || true
  rm -rf "$R/shots"; mkdir "$R/shots"
  xcrun xcresulttool export attachments --path "$R/run.xcresult" --output-path "$R/shots" >/dev/null 2>&1 || true
  xcrun xcresulttool export diagnostics --path "$R/run.xcresult" --output-path "$R/console" >/dev/null 2>&1 || true
  find "$R/console" -name 'StandardOutputAndStandardError*' -exec cat {{}} + > "$R/console.txt" 2>/dev/null || true
  if [ -s "$R/console.txt" ]; then echo "Layout cycles reported by the app: $(grep -c "AttributeGraph: cycle detected" "$R/console.txt" || true)"
    awk '/^CN_LAUNCH /{{s=$0}} /AttributeGraph: cycle detected/{{n[s]++}} END{{for(k in n) print "Layout cycles by launch: " n[k] " " k}}' "$R/console.txt"
  else echo "Layout cycles not counted, the app's messages could not be read"; fi
  rm -rf "$R/console" "$R/console.txt"
  rm -rf "$R/run.xcresult"
fi
exit $code""", timeout=timeout)
    text = (r.stdout + r.stderr).decode(errors="replace")
    (out / "log.txt").write_text(text)
    fetch(f"results/{name}", out, ["summary.json", "tests.json", "shots"])
    rename_shots(out / "shots")
    lines = [line for line in problems(text) if "warning:" not in line]
    lines += [line for line in re.findall(r"^Layout cycles (?:reported by the app: [1-9]\d*|by launch: .*|not counted.*)$", text, re.MULTILINE)]
    summary = out / "summary.json"
    if not (summary.is_file() and summary.stat().st_size):
        return False, dict(total=0, passed=0, failed=0, skipped=0), lines + ["No result bundle. " + text[-1200:]]
    s = json.loads(summary.read_text())
    counts = dict(total=s.get("totalTestCount", 0), passed=s.get("passedTests", 0), failed=s.get("failedTests", 0), skipped=s.get("skippedTests", 0))
    for f in s.get("testFailures", []):
        lines.append(f"{f.get('testIdentifierString', f.get('testName'))}: {f.get('failureText', '')[:500]}")
    tests = out / "tests.json"
    missing = not_run(only, json.loads(tests.read_text()) if tests.is_file() and tests.stat().st_size else {})
    lines = [f"Asked for but did not run: {item}" for item in missing] + lines
    return r.returncode == 0 and counts["passed"] == counts["total"] > 0 and not missing, counts, lines


def desktop(args, out, name):
    only = args.only or ui_tests(args.tree, args.system)
    for item in only:
        if not re.fullmatch(r"[A-Za-z0-9_]+(/[A-Za-z0-9_]+)?", item):
            fail("Use Class or Class/testName with --only")
    started = time.time()
    manifest, state = stage(args.tree)
    chunks = [only] if args.only else [only[i:i + 20] for i in range(0, len(only), 20)]
    ok, lines, sums = True, [], dict(total=0, passed=0, failed=0, skipped=0)
    for number, chunk in enumerate(chunks, 1):
        folder = out if len(chunks) == 1 else out / f"part{number:02}"
        folder.mkdir(exist_ok=True)
        passed, counts, notes = run_ui(folder, name if folder == out else f"{name}-{number:02}", manifest, chunk, args.system)
        ok = ok and passed
        lines += notes
        sums = {key: sums[key] + counts[key] for key in sums}
        if len(chunks) > 1:
            print(f"part {number}/{len(chunks)}: {counts['passed']} of {len(chunk)} passed, {time.time() - started:.0f} s", flush=True)
            (out / "progress.json").write_text(json.dumps(dict(part=number, parts=len(chunks), **sums, problems=lines), indent=2) + "\n")
    lines = lines[:args.lines] + [f"UI tests {sums['total']}, passed {sums['passed']}, failed {sums['failed']}, skipped {sums['skipped']}"]
    report(out, name, manifest, state, ok, lines, started)


def rename_shots(folder):
    """xcresulttool exports attachments under random names; give them the names the tests chose."""
    index = folder / "manifest.json"
    if not index.is_file():
        return
    for test in json.loads(index.read_text()):
        for item in test.get("attachments", []):
            source = folder / item["exportedFileName"]
            wanted = re.sub(r"_\d+_[0-9A-F-]{36}(?=\.)", "", item.get("suggestedHumanReadableName") or source.name)
            wanted = re.sub(r"[^A-Za-z0-9._-]+", "-", wanted)
            if source.is_file() and not (folder / wanted).exists():
                source.rename(folder / wanted)


def fetch(base, out, names):
    listing = " ".join(names)
    data = guest(f'cd "{base}"; COPYFILE_DISABLE=1 tar -cf - $(for n in {listing}; do [ -e "$n" ] && echo "$n"; done)', timeout=900).stdout
    if not data:
        return
    with tarfile.open(fileobj=io.BytesIO(data)) as archive:
        archive.extractall(out, filter="data")


def shots(args, out, name):
    for item in args.scene:
        if not re.fullmatch(r"(dark|light|systemdark|systemlight):[a-z-]+:[a-z0-9-]+:([0-9]+|n)(:(" + "|".join(REGIONS) + "))?", item):
            fail("Scene format is appearance:scene:variant:offset, for example light:history:before:n. A language may follow, for example :de")
    scenes = [item + ":" + REGIONS[item.split(":")[4]] if item.count(":") == 4 else item for item in args.scene]
    started = time.time()
    manifest, state = stage(args.tree)
    send("shots.sh", (HERE / "guest/shots.sh").read_bytes())
    send("window.swift", (HERE / "guest/window.swift").read_bytes())
    read = ""
    if args.language:
        send("read-text.swift", (HERE / "guest/read-text.swift").read_bytes())
        read = f"""
if [ ! -x "$G/read-text" ] || [ "$G/read-text.swift" -nt "$G/read-text" ]; then swiftc "$G/read-text.swift" -o "$G/read-text"; fi
"$G/read-text" {args.language} "$R"/shots/*.png || code=$?"""
    r = guest(start_script(name, manifest) + XCODE + f"""
code=0; xc build-for-testing > "$R/log" 2>&1 || code=$?
if [ $code -ne 0 ]; then cat "$R/log"; exit $code; fi
{BUILT}
if [ ! -x "$G/window" ] || [ "$G/window.swift" -nt "$G/window" ]; then swiftc "$G/window.swift" -o "$G/window"; fi
rm -rf "$R/shots"; mkdir "$R/shots"
COPYFROST_SHOT_LANGUAGE="{f'{args.language} {REGIONS[args.language]}' if args.language else ''}" COPYFROST_SHOT_PASTE="{'1' if args.paste else ''}" bash "$G/shots.sh" "$R/shots" {' '.join(scenes)} || code=$?{read}
exit $code""", timeout=7200)
    text = (r.stdout + r.stderr).decode(errors="replace")
    (out / "log.txt").write_text(text)
    fetch(f"results/{name}", out, ["shots"])
    images = sorted((out / "shots").glob("*.png")) if (out / "shots").is_dir() else []
    lines = [line for line in problems(text) if "warning:" not in line][:args.lines]
    lines += [line for line in text.splitlines() if line.startswith(("CN_FIXTURE_MISMATCH", "No verified window"))]
    lines += [str(p) for p in images]
    ok = r.returncode == 0 and len(images) == len(args.scene)
    if not ok:
        lines.append(text[-900:])
    report(out, name, manifest, state, ok, lines, started, language=args.language)


def app_texts(args, out, name):
    """Every text of the Release app for the translation catalog, as the compiler sees it."""
    started = time.time()
    manifest, state = stage(args.tree)
    r = guest(start_script(name, manifest) + XCODE + r"""
# A leftover list of the other processor type would bring back texts that are gone.
rm -rf "$G/dd/Build/Intermediates.noindex/CopyFrost.build/Release"
code=0; CONFIGURATION=Release xc build ONLY_ACTIVE_ARCH=YES SWIFT_EMIT_LOC_STRINGS=YES > "$R/log" 2>&1 || code=$?
[ $code -ne 0 ] || rm -f "$G/work/unfinished"
[ $code -ne 0 ] || python3 -I -B scripts/check_translations.py collect "$G/dd/Build/Intermediates.noindex" > "$R/texts.json" || code=$?
cat "$R/log"; exit $code""", timeout=3600)
    text = (r.stdout + r.stderr).decode(errors="replace")
    (out / "log.txt").write_text(text)
    fetch(f"results/{name}", out, ["texts.json"])
    lines = [line for line in problems(text) if "warning:" not in line][:args.lines]
    if r.returncode == 0:
        lines.append(f"{len(json.loads((out / 'texts.json').read_text()))} texts in {out / 'texts.json'}")
    report(out, name, manifest, state, r.returncode == 0, lines, started)


def full(args, out, name):
    """The full check, or with the products command only its two apps, which are saved as archives."""
    products = args.command == "products"
    started = time.time()
    manifest, state = stage(args.tree)
    r = guest(start_script(name, manifest) + r"""
for c in "$G"/checks.*; do [ -d "$c" ] && rm -rf "$c"; done
""" + FRESH + r"""
code=0; python3 -I -B scripts/verify-guest.py "$G" --""" + args.command + r""" > "$R/log" 2>&1 || code=$?
cat "$R/log"; if [ $code -ne 0 ]; then for f in "$G"/checks.*/*.log; do echo "== $f"; grep -E ': error: |failed \(|^error:' "$f" | head -30; done; fi
[ $code -ne 0 ] || rm -f "$G/work/unfinished"
exit $code""", timeout=14400)
    text = (r.stdout + r.stderr).decode(errors="replace")
    (out / "log.txt").write_text(text)
    if products and r.returncode == 0:
        for configuration in ("Debug", "Release"):
            archive = must(guest('/usr/bin/ditto -c -k --keepParent "$G/dd/Build/Products/' + configuration +
                                 '/CopyFrost.app" -'), "Saving the app")
            (out / f"CopyFrost-{configuration}.zip").write_bytes(archive)
            text += f"\n{configuration}.zip {hashlib.sha256(archive).hexdigest()}"
    report(out, name, manifest, state, r.returncode == 0, text.splitlines()[-args.lines:], started)


def flags(args, out, name):
    """Build one case of the feature flag matrix from an empty folder and check what the product contains."""
    if not re.fullmatch(r"[a-z+-]+", args.case):
        fail("Use a case name from scripts/check-build-flags.py")
    started = time.time()
    manifest, state = stage(args.tree)
    r = guest(start_script(name, manifest, builds_here=False) + f"""
while [ "$(df -m /System/Volumes/Data | awk 'END{{print $4}}')" -lt 4500 ]; do
  old=$(ls -1tr "$G/trees" 2>/dev/null | head -1); [ -n "$old" ] || break; rm -rf "$G/trees/$old"
done
rm -rf "$G/flags"; mkdir "$G/flags"
code=0; python3 -I -B scripts/check-build-flags.py matrix "$G/flags" --system {args.system} --case {args.case} > "$R/log" 2>&1 || code=$?
cat "$R/log"; rm -rf "$G/flags"
exit $code""", timeout=7200)
    text = (r.stdout + r.stderr).decode(errors="replace")
    (out / "log.txt").write_text(text)
    report(out, name, manifest, state, r.returncode == 0, text.splitlines()[-args.lines:], started)


def status():
    holder = LOCK.read_text().strip() if LOCK.is_file() else ""
    print("In use by:", holder or "nobody")
    waiting = sorted(QUEUE.iterdir()) if QUEUE.is_dir() else []
    print(f"Waiting: {len(waiting)}", *[p.read_text() for p in waiting], sep="\n  ")
    print(must(guest(ISOLATED + 'if [ -e busy ]; then echo "guest busy, pid $(cat busy)"; else echo "guest idle"; fi; '
                     'df -h /System/Volumes/Data | tail -1; ls -1t results | head -8'), "Status").decode())


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    summaries = dict(unit="package tests", build="build the package and its tests", ui="native UI tests",
                 shots="fixture screenshots", full="all package tests in Debug and Release, universal builds and the smoke test",
                 texts="list every text of the Release app for check_translations.py sync",
                 products="build and check the Debug and Release apps, no tests, and save them",
                 flags="one feature flag combination, built from an empty folder", status="who is using the VM")
    for key, text in summaries.items():
        p = commands.add_parser(key, help=text, description=text)
        if key == "status":
            continue
        p.add_argument("--tree", type=Path, required=True, help="worktree to test, uncommitted edits included")
        p.add_argument("--out", type=Path, help="new or empty folder for the results")
        p.add_argument("--lines", type=int, default=40, help="most problem lines to print")
        p.add_argument("--next", action="store_true", help="run before the waiting jobs, for a merged tree that covers them")
        if key in ("unit", "build"):
            p.add_argument("--release", action="store_true")
            p.add_argument("--filter", type=test_filter, default="", help="swift test regex, for example 'SettingsTests|LuhnTests'")
            p.add_argument("--off", type=feature, action="append", default=[],
                           help="build without this feature, for example COPYFROST_AUTO_PASTE, repeatable")
        if key == "ui":
            which = p.add_mutually_exclusive_group(required=True)
            which.add_argument("--only", action="append", help="Class or Class/testName, repeatable")
            which.add_argument("--all", action="store_true", help="every UI test, or with --system the ones in scripts/guest/system-tests.txt")
            p.add_argument("--system", action="store_true", help="run in the System appearance")
        if key == "flags":
            p.add_argument("--system", choices=("swiftpm", "xcode"), required=True)
            p.add_argument("--case", required=True, help="case name from scripts/check-build-flags.py, for example release+all")
        if key == "shots":
            p.add_argument("scene", nargs="+", help="appearance:scene:variant:offset")
            p.add_argument("--language", choices=sorted(REGIONS), default="",
                           help="show the app in this language and read the text in each picture into a .txt file")
            p.add_argument("--paste", action="store_true", help="turn on Paste into active app, so that the buttons say Paste")
    args = parser.parse_args()
    if args.command == "status":
        return status()
    args.tree = args.tree.resolve()
    if not (args.tree / "scripts/stage-guest.py").is_file():
        fail("Not a CopyFrost worktree: " + str(args.tree))
    name = f"{time.strftime('%m%d-%H%M%S')}-{re.sub(r'[^A-Za-z0-9-]', '-', args.tree.name)}-{args.command}"
    out = args.out or CHECKS / name
    try:
        out.mkdir(parents=True, exist_ok=args.out is not None)
    except FileExistsError:
        # Two runs of one tree can start in the same second.
        name += f"-{os.getpid()}"
        out = CHECKS / name
        out.mkdir()
    with turn(name, args.next):
        dict(unit=unit, build=unit, ui=desktop, shots=shots, texts=app_texts, full=full, products=full, flags=flags)[args.command](args, out, name)


if __name__ == "__main__":
    main()
