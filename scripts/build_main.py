#!/usr/bin/env python3
# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Make the release branch from the development branch, on this Mac only.

build_main.py --out FOLDER [REF]  write the release files of REF (default dev) to a new folder
build_main.py --commit [REF]      put them on the local main branch as one commit. Nothing is pushed.

main holds the app that a Release build ships: the files that branch-files.json lists for main,
without code for Debug builds and optional features, and without development notes.

- Swift: DEBUG and the COPYFROST_ flags count as off, and what that turns off is removed. A flag that
  .env.example sets to 1 counts as on, so main always has the features of a Release build.
- docs/release/ holds the pages for people who use the app. They go to the root of main and replace
  the file of the same name there, so README.md is another page on each branch.
- All text: the lines from `dev only >>>` to `<<< dev only` and a line that ends in `# dev only` go,
  `# main only: TEXT` becomes TEXT. The comment sign can also be // or <!-- -->.
"""

import argparse
import os
from pathlib import Path
import plistlib
import re
import subprocess
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bump_version
import check_commits
from check_commits import git

CONDITION = re.compile(r"^(\s*)#(if|elseif|else|endif)\b[ \t]*(.*?)[ \t]*(//.*)?$")
TOKEN = re.compile(r"\s*(&&|\|\||!|\(|\)|[A-Za-z_]\w*(?:\([^()]*\))?)")
FLAG = re.compile(r"DEBUG|COPYFROST_[A-Z_]+")
ONLY_MAIN = re.compile(r"^([ \t]*)(?:<!--|//|#) main only: ?(.*?)(?: -->)?$", re.M)
ONLY_DEV = re.compile(r"^[^\n]*\bdev only >>>[^\n]*\n.*?^[^\n]*<<< dev only[^\n]*\n", re.M | re.S)
DEV_LINE = re.compile(r"^.*(?:#|//|<!--) dev only(?: -->)?[ \t]*\n", re.M)
MARKER = re.compile(r"\bdev only >>>|<<< dev only|(?:#|//|<!--) main only:")
PAGES = "docs/release/"
# This page is not in PAGES, because coding tools would follow an AGENTS.md there while they work on dev.
SOURCES = {"AGENTS.md": "docs/engineering/agents-main.md"}


def simplify(text, on=()):
    """Work out a condition for a Release build. Return True, False or the text that is left."""
    tokens = TOKEN.findall(text)
    if "".join(tokens) != re.sub(r"\s", "", text):
        raise ValueError("can't read the condition " + text)

    def either(stop, combine):
        parts = [both() if combine == "||" else single()]
        while tokens and tokens[0] == combine:
            tokens.pop(0)
            parts.append(both() if combine == "||" else single())
        if stop in parts:
            return stop
        parts = [part for part in parts if isinstance(part, str)]
        if not parts:
            return not stop
        if len(parts) == 1:
            return parts[0]
        return (" %s " % combine).join("(%s)" % part if combine == "&&" and "||" in part else part for part in parts)

    def both():
        return either(False, "&&")

    def single():
        token = tokens.pop(0)
        if token == "!":
            value = single()
            return (not value) if isinstance(value, bool) else "!(%s)" % value if " " in value else "!" + value
        if token == "(":
            value = either(True, "||")
            tokens.pop(0)
            return value
        return token in on if FLAG.fullmatch(token) else token

    result = either(True, "||")
    if tokens:
        raise ValueError("can't read the condition " + text)
    return result


def strip_swift(text, on=()):
    """Remove the code that DEBUG or a feature flag turns off in a Release build."""
    lines = text.split("\n")

    def block(position, nested):
        """Return the lines up to the end of this level and the position of what ended it."""
        kept = []
        while position < len(lines):
            match = CONDITION.match(lines[position])
            if not match:
                kept.append(lines[position])
                position += 1
                continue
            indent, word, condition, _ = match.groups()
            if word != "if":
                if not nested:
                    raise ValueError("line %d: #%s without #if" % (position + 1, word))
                return kept, position
            branches, first = [], position
            while True:
                value = True if word == "else" else simplify(condition, on)
                header = lines[position]
                body, position = block(position + 1, True)
                branches.append((value, header, body))
                if position >= len(lines):
                    raise ValueError("line %d: #if without #endif" % (first + 1))
                _, word, condition, _ = CONDITION.match(lines[position]).groups()
                if word == "endif":
                    break
            left = choose(indent, branches, lines[position])
            position += 1
            if left is None:
                # The comment right above described what is gone. The file header has a blank line below it.
                while kept and kept[-1].lstrip().startswith("//"):
                    kept.pop()
                if (not kept or not kept[-1].strip()) and position < len(lines) and not lines[position].strip():
                    position += 1
            else:
                kept += left
        if nested:
            raise ValueError("#if without #endif")
        return kept, position

    return "\n".join(block(0, False)[0])


def choose(indent, branches, end):
    """Put the branches that can still be true back together. None means there are none."""
    left = []
    for value, header, body in branches:
        if value is not False:
            left.append((value, header, body))
        if value is True:
            break
    if not left:
        return None
    if left[0][0] is True:
        return left[0][2]
    kept = []
    for number, (value, header, body) in enumerate(left):
        if value is True:
            kept.append(indent + "#else")
        else:
            words = "%s#%s %s" % (indent, "elseif" if number else "if", value)
            kept.append(header if words.split() == header.split() else words)
        kept += body
    return kept + [end]


def is_empty(text):
    """Say if a Swift file has nothing left but its header and imports."""
    rest = re.sub(r"/\*.*?\*/|//[^\n]*", "", text, flags=re.S)
    return not re.sub(r"^\s*(?:@testable\s+|@preconcurrency\s+)*import\s+[\w.]+\s*$|^\s*#(?:if|endif)\b.*$", "", rest, flags=re.M).strip()


def release_text(path, text, on=()):
    """Return the text of a file for main, or None when nothing is left of it."""
    before = text
    text = DEV_LINE.sub("", ONLY_DEV.sub("", text))
    text = ONLY_MAIN.sub(lambda match: match.group(1) + match.group(2), text)
    if text != before:
        text = text.rstrip("\n") + "\n"
    if MARKER.search(text):
        raise ValueError(path + ": a dev only or main only mark has no partner")
    if path.endswith(".swift") and path != "Package.swift":
        text = strip_swift(text, on)
        if text != before and is_empty(text):
            return None
    if path.startswith(("Sources/", "Tests/", "docs/")):
        text = text.replace("CLAUDE.md", "project rules")
    return text


def release_files(ref):
    """Yield (path, mode, content) of every file on main."""
    listed = check_commits.json.loads(git("show", "%s:%s" % (ref, check_commits.FILES)))["main"]
    entries = {}
    for entry in git("ls-tree", "-r", "-z", ref).split(b"\0")[:-1]:
        details, path = entry.split(b"\t", 1)
        mode, _, blob = details.decode().split()
        entries[os.fsdecode(path)] = (mode, blob)
    on = set(re.findall(r"^(COPYFROST_[A-Z_]+)=1\s*$", git("show", ref + ":.env.example").decode(), re.M))
    sources = {path: path for path in entries if check_commits.matches(path, listed)}
    sources.update({path.removeprefix(PAGES): path for path in entries if path.startswith(PAGES)}, **SOURCES)
    for path in sorted(sources):
        mode, blob = entries[sources[path]]
        data = git("cat-file", "blob", blob)
        if b"\0" not in data[:8000] and path != "LICENSE":
            text = release_text(path, data.decode("utf-8"), on)
            if text is None:
                continue
            data = text.encode()
        yield path, mode, data


def write_folder(files, folder):
    if folder.exists() and any(folder.iterdir()):
        sys.exit("%s is not empty." % folder)
    for path, mode, data in files:
        file = folder / path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_bytes(data)
        file.chmod(0o755 if mode == "100755" else 0o644)


def commit(files, ref):
    """Add one commit to main. The gate checks it like every other one."""
    if git("branch", "--show-current").strip() == b"main":
        sys.exit("Leave the main branch first, its files would not follow.")
    entries = "".join("%s %s\t%s\0" % (mode, git("hash-object", "-w", "--stdin", data=data).decode().strip(), path)
                      for path, mode, data in files)
    with tempfile.TemporaryDirectory() as folder:
        index = {**os.environ, "GIT_INDEX_FILE": os.path.join(folder, "index")}
        subprocess.run(["git", "update-index", "-z", "--index-info"], input=os.fsencode(entries), env=index, check=True)
        tree = subprocess.run(["git", "write-tree"], env=index, stdout=subprocess.PIPE, check=True).stdout.decode().strip()
    before = check_commits.output("git", "rev-parse", "-q", "--verify", "refs/heads/main")
    if before and git("rev-parse", before + "^{tree}").decode().strip() == tree:
        print("main already has these files.")
        return 0
    found = bump_version.problems(ref)
    if found:
        sys.exit("\n".join(["Nothing changed on main:", *found]))
    info = plistlib.loads(git("show", ref + ":Sources/CopyFrostApp/Resources/Info.plist"))
    title = "Version " + info["CFBundleShortVersionString"]
    message = "%s\n\nBuild %s. The history of the work is on the dev branch.\n" % (title, info["CFBundleVersion"])
    new = subprocess.run(["git", "commit-tree", tree, *(["-p", before] if before else [])], input=message.encode(),
                         env={**os.environ, "TZ": "UTC"}, stdout=subprocess.PIPE, check=True).stdout.decode().strip()
    if subprocess.run(["git", "update-ref", "refs/heads/main", new, before]).returncode:
        return 1
    print("main is at %s, %s, build %s" % (new[:9], title, info["CFBundleVersion"]))
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--out", type=Path)
    action.add_argument("--commit", action="store_true")
    parser.add_argument("ref", nargs="?", default="dev")
    options = parser.parse_args()
    files = list(release_files(options.ref))
    if options.commit:
        return commit(files, options.ref)
    write_folder(files, options.out)
    print("%d files in %s" % (len(files), options.out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
