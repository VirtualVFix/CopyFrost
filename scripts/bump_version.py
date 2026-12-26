#!/usr/bin/env python3
# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Raise the version of the app. Nothing is committed, tagged or pushed.

bump_version.py patch|minor|major  a new version, and an empty What's New entry for it
bump_version.py 1.4.0              the same with an exact version, which has to be higher
bump_version.py build              only the build number, for another upload of the same version
bump_version.py check [REF]        say if REF (default dev) is ready to become a release

The build number goes up by one each time and never starts again, because App Store Connect takes
each number once. Tags such as v1.0.0 on main say what was released.
"""

import datetime
import json
from pathlib import Path
import plistlib
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
# The app and the service inside it have to carry the same numbers.
PLISTS = ("Sources/CopyFrostApp/Resources/Info.plist", "Sources/CopyFrostTransformService/Info.plist")
NOTES = "Sources/CopyFrostCore/Resources/release-notes.json"
FIELDS = ("CFBundleShortVersionString", "CFBundleVersion")
PARTS = ("major", "minor", "patch")


def git(*arguments):
    return subprocess.run(["git", "-C", str(ROOT), *arguments], stdout=subprocess.PIPE, check=True).stdout


def numbers(data):
    """Return the version as a tuple and the build of one Info.plist."""
    version, build = (plistlib.loads(data).get(field, "") for field in FIELDS)
    if not re.fullmatch(r"\d+\.\d+\.\d+", version) or not re.fullmatch(r"[1-9]\d*", build):
        raise ValueError("Info.plist needs a version like 1.2.3 and a whole build number, not %r and %r." % (version, build))
    return tuple(map(int, version.split("."))), int(build)


def current(read):
    """Return version and build from READ, a function that gives the bytes of a path."""
    app, service = (numbers(read(path)) for path in PLISTS)
    if app != service:
        raise ValueError("The app and the transform service have different versions: %s and %s." % (label(*app), label(*service)))
    return app


def label(version, build):
    return "%s (%d)" % (".".join(map(str, version)), build)


def is_written(entry):
    """The app skips an entry without readable text, so an empty one shows nothing in What's New."""
    texts = [item["text"] if isinstance(item, dict) else item for key in ("features", "fixes") for item in entry.get(key, ())]
    return any(text.strip() for text in texts)


def bump(part, today):
    version, build = current(lambda path: (ROOT / path).read_bytes())
    if part != "build":
        if part in PARTS:
            place = PARTS.index(part)
            new = version[:place] + (version[place] + 1,) + (0,) * (2 - place)
        else:
            new = tuple(map(int, part.split(".")))
            if new <= version:
                raise ValueError("%s is not higher than the current %s." % (part, ".".join(map(str, version))))
        notes = json.loads((ROOT / NOTES).read_text("utf-8"))
        old = ".".join(map(str, version))
        # A bump right after another one. Nobody wrote notes for the version in between.
        if old in notes["versions"] and not is_written(notes["versions"][old]):
            del notes["versions"][old]
        entry = {"date": today.strftime("%B %Y"), "features": [], "fixes": []}
        notes["versions"] = {".".join(map(str, new)): entry, **notes["versions"]}
    else:
        new = version
    changed = {}
    for path in PLISTS:
        text = (ROOT / path).read_text("utf-8")
        for field, value in zip(FIELDS, (".".join(map(str, new)), str(build + 1))):
            text, count = re.subn(r"(<key>%s</key>\s*<string>)[^<]*" % field, lambda match: match[1] + value, text)
            if count != 1:
                raise ValueError("%s: expected one %s." % (path, field))
        changed[path] = text
    if part != "build":
        changed[NOTES] = json.dumps(notes, indent=2, ensure_ascii=False) + "\n"
    for path, text in changed.items():
        (ROOT / path).write_text(text, "utf-8")
    print("%s is now %s" % (label(version, build), label(new, build + 1)))
    if part != "build":
        print("Write What's New for it in " + NOTES)


def released():
    """Yield the version and build of every release tag."""
    for tag in git("tag", "--list", "v[0-9]*").decode().split():
        yield (tag, *numbers(git("show", "%s:%s" % (tag, PLISTS[0]))))


def problems(ref):
    """Say what keeps REF from becoming a release."""
    try:
        version, build = current(lambda path: git("show", "%s:%s" % (ref, path)))
    except ValueError as error:
        return [str(error)]
    found = []
    entry = json.loads(git("show", "%s:%s" % (ref, NOTES)))["versions"].get(".".join(map(str, version)))
    if entry is None or not is_written(entry):
        found.append("What's New has no text for %s. Write it in %s." % (".".join(map(str, version)), NOTES))
    for tag, old_version, old_build in released():
        if version < old_version or build <= old_build:
            found.append("%s was already released as %s. Raise the version first: make bump PART=patch" % (tag, label(old_version, old_build)))
    return found


def main(arguments):
    if arguments[:1] == ["check"] and len(arguments) < 3:
        ref = (arguments[1:] or ["dev"])[0]
        found = problems(ref)
        print("\n".join(found) if found else "%s is ready to be released." % ref)
        return 1 if found else 0
    if len(arguments) != 1 or not re.fullmatch(r"major|minor|patch|build|\d+\.\d+\.\d+", arguments[0]):
        sys.exit(__doc__)
    try:
        bump(arguments[0], datetime.date.today())
    except ValueError as error:
        sys.exit(str(error))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
