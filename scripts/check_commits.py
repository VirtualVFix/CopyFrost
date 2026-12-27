#!/usr/bin/python3 -I
# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Keep private data, keys, AI trailers and other licenses out of the public branches.

install              set up the git hooks for every worktree of this repository
staged               check what a commit adds (pre-commit, pre-merge-commit)
message FILE         clean and check a commit message (commit-msg)
gate                 check every commit before dev, main or site moves to it (reference-transaction)
push                 check a push, and allow only dev, main, site and release tags (pre-push)
branch NAME REF      check a branch (dev, main or site) with its whole history
private              read private words and paths from standard input, one on each line, and keep
                     them in the Keychain. A line with a slash is a path. This replaces the old list.

This file holds no private data. It learns the home folder, the names and the time zone from the
Mac it runs on. Everything else that must stay private, such as a mail address or the name of a
client, is in the Keychain of that Mac.

The gate is the check that counts: git runs it for every move of a branch, --no-verify does not
skip it. git asks no hook about a renamed or copied branch, so the gate trusts only its own list of
checked commits. The next commit there stops, and so does a push. No finding prints the value it
found. A made-up key, address or home path of somebody else passes with `private-data: ok` on its
line. Nothing else does.
"""

import base64
import concurrent.futures
import functools
import hashlib
import json
import os
from pathlib import Path
import pwd
import re
import shutil
import subprocess
import sys
import time
import zlib

# Look at what a push sends, not at what `git replace` shows here.
os.environ["GIT_NO_REPLACE_OBJECTS"] = "1"

SCRIPT = "scripts/check_commits.py"
FILES = "scripts/branch-files.json"
BRANCHES = {"refs/heads/dev": "dev", "refs/heads/main": "main", "refs/heads/site": "site"}
DOCUMENTS = (".md", ".txt")
MARKER = "private-data: ok"
KEYCHAIN = ("-s", "CopyFrost commit check", "-a", "private words")
HOOK_NOTE = "# Installed by scripts/check_commits.py"
UNREADABLE = "binary file that can't be checked"
# The GNU GPL version 3 without its line breaks.
GPL = "972a178adadacfbdddec346b16d45fd4ed9937ec5e4a5bb46d8685ba4e73a0b1"
PLACEHOLDER_USERS = {"admin", "bob", "dev", "example", "name", "runner", "shared", "user", "username", "x", "you"}

# Each kind has the words that must be in a text before the slow pattern is tried.
SECRETS = [(name, hints.split("|"), re.compile(pattern, re.M)) for name, hints, pattern in (
    ("Claude key or login token", "sk-ant-",
     r"\bsk-ant-[A-Za-z0-9_-]{24,}"),
    ("Langfuse key", "k-lf-",
     r"\b[sp]k-lf-[0-9a-f-]{32,}"),
    ("LangSmith or LangGraph key", "lsv2_|ls__",
     r"\blsv2_(?:pt|sk)_[A-Za-z0-9_]{32,}|\bls__[A-Za-z0-9]{32,}"),
    ("OpenAI or OpenRouter key", "sk-",
     r"\bsk-(?!ant-|lf-)(?:[a-z0-9]+-)*[A-Za-z0-9_]{20,}[A-Za-z0-9_-]*"),
    ("OpenAI login token", "rt_|rt.",
     r"\brt[_.][A-Za-z0-9_.-]{40,}"),
    ("Google or Gemini key", "aiza|aq.",
     r"\bAIza[0-9A-Za-z_-]{35}|\bAQ\.[A-Za-z0-9_-]{30,}"),
    ("Google login token", "ya29.|1//0|gocspx-",
     r"\bya29\.[A-Za-z0-9_-]{20,}|(?<![\w/:])1//0[A-Za-z0-9_-]{30,}|\bGOCSPX-[A-Za-z0-9_-]{20,}"),
    ("AI service key", "hf_|gsk_|r8_|fw_|xai-|pplx-|tvly-|ctx7sk-",
     r"\b(?:hf_|gsk_|r8_|fw_)[A-Za-z0-9]{30,}|\b(?:xai|pplx)-[A-Za-z0-9]{40,}"
                       r"|\btvly-[A-Za-z0-9-]{25,}|\bctx7sk-[A-Za-z0-9-]{20,}"),
    ("GitHub token", "ghp_|gho_|ghu_|ghs_|ghr_|github_pat_",
     r"\bgh[pousr]_[A-Za-z0-9]{36,}|\bgithub_pat_[A-Za-z0-9_]{40,}"),
    ("GitLab token", "glpat-",
     r"\bglpat-[A-Za-z0-9_-]{20,}"),
    ("AWS key", "akia|asia",
     r"\b(?:AKIA|ASIA)[0-9A-Z]{16}\b"),
    ("Slack token", "xox|xapp-",
     r"\bxox[abeprs]-[A-Za-z0-9-]{20,}|\bxapp-[A-Za-z0-9-]{20,}"),
    ("Stripe key", "k_live_",
     r"\b[rs]k_live_[A-Za-z0-9]{20,}"),
    ("package registry token", "npm_|pypi-",
     r"\bnpm_[A-Za-z0-9]{36}\b|\bpypi-[A-Za-z0-9_-]{50,}"),
    ("service token", "ntn_|secret_|lin_api_|figd_|dop_v1_|sg.|:aa",
     r"\bntn_[A-Za-z0-9]{40,}|\bsecret_[A-Za-z0-9]{43}\b|\blin_api_[A-Za-z0-9]{40}|\bfigd_[A-Za-z0-9_-]{40,}"
                      r"|\bdop_v1_[0-9a-f]{64}|\bSG\.[A-Za-z0-9_-]{22}\.[A-Za-z0-9_-]{43}|\b\d{8,10}:AA[A-Za-z0-9_-]{33}\b"),
    ("signed login token", ".eyj",
     r"\beyJ[A-Za-z0-9_-]{15,}\.eyJ[A-Za-z0-9_-]{15,}\.[A-Za-z0-9_-]{20,}"),
    ("private key", "private key|miie|miic|miij|migh|b3blbnnz|putty-|age-secret-",
     r"-----BEGIN [A-Z ]*PRIVATE KEY(?: BLOCK)?-----[ \t\r]*$"
                    r"|-----BEGIN [A-Z ]*PRIVATE KEY(?: BLOCK)?-----(?:\\r|\\n|\s)+[A-Za-z0-9+/]{20,}"
                    r"|\bMI(?:IE[a-zA-Z0-9]|ICX|IJ[a-zA-Z0-9]|GH)[A-Za-z0-9+/]{0,8}(?:AgEA|IBADAN|AgEAMBMG)[A-Za-z0-9+/]{20,}"
                    r"|\bb3BlbnNzaC1rZXktdjE[A-Za-z0-9+/]{20,}"
                    r"|^PuTTY-User-Key-File-\d|\bAGE-SECRET-KEY-1[A-Z0-9]{50,}"),
    ("Apple team ID", "development_team|developmentteam|teamid|developer id",
     r"(?i:\bDEVELOPMENT_?TEAM)(?:\[[^\]]*\])?\s*[:=]\s*\"?[A-Z0-9]{10}\b|(?i:\bteamid(?:entifier)?)\W{1,20}(?:string>)?(?=[A-Z]*\d)[A-Z0-9]{10}\b"
     r"|\bDeveloper ID \w+: [^(\n]+\([A-Z0-9]{10}\)"),
    ("Apple app password", "password", r"(?i:password)\W{1,6}[a-z]{4}(?:-[a-z]{4}){3}\b"),
    ("password in an address", "://",
     r"\b[a-z][a-z0-9+.-]*://[^\s/:@\"'<>${}]+:[^\s/@\"'<>${}]{8,}@[\w.-]+"),
    # Services without a recognizable prefix. The value needs letters and digits in quotes or after =.
    ("key or password", "key|token|secret|passw",
     r"(?i:api[_-]?key|access[_-]?key|private[_-]?key|(?:access|refresh|auth|id|session|bearer)[_-]?token"
                        r"|client[_-]?secret|secret[_-]?key|passwo?r?d)[\"']?\s*[:=]\s*[\"']?"
                        r"(?=[A-Za-z0-9+/_.=-]*\d)(?=[A-Za-z0-9+/_.=-]*[A-Za-z])[A-Za-z0-9+/_=-]{24,}(?![A-Za-z0-9+/_=(-])"),
    ("login header", "authorization",
     r"(?i:authorization[\"']?\s*[:=]\s*[\"']?(?:bearer|basic)\s+)(?=[^\s\"']*\d)[A-Za-z0-9+/_.=-]{24,}"),
)]
FAKE = re.compile(r"example|fake|abcde12345|(.)\1{5,}", re.I)
# Hashes of the made-up keys in the tests of the app and in the design examples.
SAMPLES = {"a670302fce5877f5", "76063ea328e351e4", "1f1b5c4e3d0ab39a", "9732ef1cd0864300"}
EMAIL = re.compile(r"\b[A-Za-z0-9._%+-]+@(?:[A-Za-z0-9-]+\.)+[A-Za-z]{2,}\b")
SAFE_EMAIL = re.compile(r"@(?:[\w-]+\.)*example\.\w+$|\.(?:example|invalid|test|png|jpe?g|webp|svg|gif|heic|pdf)$"
                        r"|^noreply@|^git@|@users\.noreply\.github\.com$", re.I)
# The license of a library has to keep the address of its author.
COPYRIGHT = re.compile(r"copyright \(c\)[^@\n]{0,60}@(?:[A-Za-z0-9-]+\.)+[A-Za-z]{2,}", re.I)
NOREPLY = re.compile(r"\d+\+([A-Za-z0-9-]+(?:\[bot\])?)@users\.noreply\.github\.com")
IDENTITY = re.compile(r"(.*) <(.*)> \d+ ([+-]\d{4})")
HOME_USER = re.compile(r"(?<![\w.])(?:/Users|/home)/([A-Za-z0-9][A-Za-z0-9._-]*)")
SECRET_FILE = re.compile(r"(?:^|/)(?!(?-i:\.env\.example)$)(?:[^/]*\.env(?:\..+)?|\.envrc|id_(?:rsa|ed25519|ecdsa)[^/]*"
                         r"|[^/]+\.(?:p12|pfx|p8|pem|cer|key|ppk|kdbx|jks|keystore|mobileprovision|provisionprofile|keychain(?:-db)?"
                         r"|db|sqlite3?(?:-(?:wal|shm))?|xcuserstate)|(?:auth|token|secrets?|credentials|service-account[^/]*"
                         r"|settings\.local|\.claude|\.credentials)\.json|credentials|rclone\.conf"
                         r"|\.(?:netrc|npmrc|pypirc|pgpass|git-credentials|htpasswd|ds_store))$|(?:^|/)xcuserdata/", re.I)
AI = r"(?:claude|anthropic|codex|openai|chatgpt|gpt-\d|gemini|copilot|cursor)"
MODEL = r"(?:opus|sonnet|haiku|fable|antigravity|jules|devin|aider|" + AI[3:]
AI_TRAILER = re.compile(r"(?im)^[ \t]*(?:[a-z]+(?:[- ][a-z]+)*[- ](?:by|with):.*\b" + MODEL + r"\b.*|(?:agent|claude|codex)-session:.*"
                        r"|.*\b(?:generated|made|created|written) (?:with|using) \[?" + AI + r"\b.*"
                        r"|[^a-z\n]*(?:generated|made|created|written) by \[?" + AI + r"\b.*)$\n?"
                        r"|^.*https://(?:claude\.ai/(?:code|chat|share|public|artifact)|chatgpt\.com/(?:codex|c|share))/\S+.*$\n?")
# The name of a merged branch, as git writes it into the message.
AI_BRANCH = re.compile(r"(?<![\w./-])(?:claude|codex)/(?=[a-z0-9])")
LICENSE_TAG = re.compile(r"SPDX-License-Identifier:[ \t]*(\(?[A-Za-z0-9.+-]+\)?(?:[ \t]+(?:OR|AND|WITH)[ \t]+\(?[A-Za-z0-9.+-]+\)?)*)")
# The first lines of a file under another license. The licenses of the two libraries are text files.
OTHER_LICENSE = re.compile(r"licensed under the (?:apache|mit|bsd|mozilla)\b|permission is hereby granted, free of charge", re.I)
# Says that the build in the App Store is under the terms of Apple. The source stays under the GPL.
STORE_TERMS = "LICENSE-APPSTORE.md"
SOURCE_CODE = (".swift", ".c", ".h", ".m", ".py", ".sh", ".js", ".cjs", ".mjs", ".ts", ".css")
ESCAPED_BREAK = re.compile(r"(?<!KEY-----)\\n")
ESCAPED_SPACE = re.compile(r"(?<!KEY-----)\\[nrt]")
PICTURE = re.compile(r"data:image/[a-z+]+;base64,([A-Za-z0-9+/]{80,}={0,2})")
READABLE_BINARY = re.compile(rb"\x89PNG|\xff\xd8\xff|GIF8|RIFF....WEBP|....ftyp|icns", re.S)
# What the release branch leaves out besides the files that branch-files.json does not list.
DEVELOPMENT = re.compile(r"\bclaude\.md\b|\bclaude code\b|\bcodex\b|\banthropic\b|\bsub-?agents?\b|\bclaude/"
                         r"|\bfable\b|\bsonnet\b|\bopus \d"
                         r"|^\s*#(?:else)?if\b.*\b(?:DEBUG|COPYFROST_[A-Z_]+)\b", re.I | re.M)


def git(*arguments, data=None):
    return subprocess.run(["git", *arguments], input=data, stdout=subprocess.PIPE, check=True).stdout


def output(*command):
    try:
        done = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    except OSError:
        return ""
    return done.stdout.decode("utf-8", "replace").strip() if done.returncode == 0 else ""


# What only this Mac knows

@functools.lru_cache(maxsize=None)
def git_folder():
    return Path(output("git", "rev-parse", "--path-format=absolute", "--git-common-dir"))


@functools.lru_cache(maxsize=None)
def private():
    """The private words and paths from the Keychain. Without them nothing passes on a Mac that had them."""
    done = subprocess.run(["security", "find-generic-password", *KEYCHAIN, "-w"],
                          stdout=subprocess.PIPE, stderr=subprocess.DEVNULL) if sys.platform == "darwin" else None
    if done and done.returncode == 0:
        return json.loads(base64.b64decode(done.stdout))
    # 44 means that there is no such entry. Anything else is a locked or broken Keychain.
    if done and done.returncode != 44 or (git_folder() / "commit-check" / "private").exists():
        sys.exit("Stopped: the list of private words in the Keychain can't be read. Unlock the login keychain, "
                 "or store the list again with: check_commits.py private")
    return {}


def store_private():
    lines = [line.strip() for line in sys.stdin.read().splitlines() if line.strip()]
    # github.com/client is an address in a text, docs/client is a place in the repository.
    is_path = re.compile(r"(?!\w+://)(?!\w[\w-]*\.\w[\w.-]*/).*/")
    kept = {"words": [line for line in lines if not is_path.match(line)],
            "paths": [line[2:] if line.startswith("./") else line.lstrip("/") for line in lines if is_path.match(line)]}
    short = [number for number, line in enumerate(lines, 1) if not is_path.match(line) and len(line) < 4]
    value = base64.b64encode(json.dumps(kept).encode()).decode()
    if short or len(value) > 3800:
        sys.exit("Nothing stored. " + ("Words need 4 letters or more, see line %s." % ", ".join(map(str, short)) if short
                                       else "The list is too long for one Keychain entry."))
    # Through standard input, so the list never shows up among the running commands.
    command = " ".join(["add-generic-password", "-U", *(json.dumps(part) for part in KEYCHAIN), "-w", value])
    subprocess.run(["security", "-i"], input=command.encode() + b"\n", check=True, stdout=subprocess.DEVNULL)
    private.cache_clear()
    if private() != kept:
        sys.exit("The Keychain did not keep the list.")
    remember_list()
    print("%d private words and %d paths are in the Keychain." % (len(kept["words"]), len(kept["paths"])))
    return 0


def remember_list():
    """From now on a missing list stops every commit here."""
    marker = git_folder() / "commit-check" / "private"
    marker.parent.mkdir(exist_ok=True)
    marker.write_text("The list of private words is in the Keychain.\n")


@functools.lru_cache(maxsize=None)
def words():
    """Names of the person and the Mac, and the words from the Keychain."""
    found = list(private().get("words", ()))
    account = pwd.getpwuid(os.getuid())
    found += [account.pw_name, account.pw_gecos.split(",")[0], output("git", "config", "--global", "user.name")]
    found += [output("scutil", "--get", name) for name in ("ComputerName", "LocalHostName")]
    found += [mail for mail in (output("git", "config", "--global", "user.email"),) if "@" in mail]
    found.append(zone()[0])
    public = {login.lower() for login in NOREPLY.findall(output("git", "config", "user.email"))}
    found = {word.strip().lower() for word in found} - public - PLACEHOLDER_USERS
    return [word_pattern(word) for word in sorted(found) if len(word) > 3 and not NOREPLY.fullmatch(word)]


def word_pattern(word):
    """Match a word however its parts are joined: blue heron, blue-heron, Blue_Heron, blue%20heron."""
    parts = [part for part in re.split(r"[\s._@-]+", word) if part]
    return parts[0], re.compile(r"(?<![a-z0-9])" + r"(?:[\s._@+/*-]|%[24]0|&nbsp;|&#(?:32|64);)*".join(map(re.escape, parts)) + r"(?![a-z0-9])")


@functools.lru_cache(maxsize=None)
def zone():
    """Name of the time zone of this Mac, and its offsets and short names in summer and winter. Empty in UTC."""
    link = os.path.realpath("/etc/localtime").split("zoneinfo/")[-1]
    before, now = os.environ.get("TZ"), time.time()
    try:
        os.environ["TZ"] = ":/etc/localtime"
        time.tzset()
        moments = [time.localtime(now + days * 86400) for days in (0, 182)]
        offsets = {time.strftime("%z", moment) for moment in moments} - {"+0000"}
        names = {time.strftime("%Z", moment) for moment in moments} - {"UTC", "GMT"}
    finally:
        os.environ.pop("TZ")
        if before is not None:
            os.environ["TZ"] = before
        time.tzset()
    if not offsets:
        return "", [], []
    return link if "/" in link else "", sorted(offsets), sorted(name for name in names if name.isalpha())


@functools.lru_cache(maxsize=None)
def zone_pattern():
    """A clock time or a count of seconds, then the offset or the short name of the zone."""
    _, offsets, names = zone()
    if not offsets:
        return None
    ends = [re.escape(offset[:3]) + ":?" + offset[3:] for offset in offsets] + [r"\s" + name for name in names]
    return re.compile(r"(?:\d:\d\d(?::\d\d(?:\.\d+)?)?(?:\s?[AP]M)?(?:\s\d{4})?|\b1\d{9})\s?(?:" + "|".join(ends) + r")\b")


@functools.lru_cache(maxsize=None)
def home():
    """The home path, and the same with hyphens as some tools write it in folder names."""
    path = os.environ.get("HOME", "").rstrip("/") or "\0"
    return re.compile(re.escape(path) + r"(?![A-Za-z0-9_-]|\.[A-Za-z0-9])"), re.sub(r"[^a-z0-9]", "-", path.lower())


# One text

def secrets(text):
    """Yield (line number, name) for every key or token in a text."""
    lowered = text.lower()
    for name, hints, pattern in SECRETS:
        if not any(hint in lowered for hint in hints):
            continue
        for match in pattern.finditer(text):
            end = text.find("\n", match.end())
            line = text[text.rfind("\n", 0, match.start()) + 1:end if end >= 0 else None]
            sample = hashlib.sha256(match.group().encode("utf-8", "replace")).hexdigest()[:16]
            if (name == "private key" or not FAKE.search(match.group())) and MARKER not in line and sample not in SAMPLES:
                yield text.count("\n", 0, match.start()) + 1, name


def private_email(text):
    if "@" not in text:
        return False
    return any(not SAFE_EMAIL.search(mail) for mail in EMAIL.findall(COPYRIGHT.sub("", text.replace("\\u003c", "<"))))


def problems(line):
    """Name what is wrong with one line, without repeating the value."""
    # In "a\\nb" the letter n would hide the start of b.
    line = ESCAPED_SPACE.sub(" ", line)
    lowered, found = line.lower(), []
    path, folder = home()
    if path.search(line) or folder in lowered:
        found.append("home path")
    if any(first in lowered and pattern.search(lowered) for first, pattern in words()):
        found.append("private word")
    if zone_pattern() and zone_pattern().search(line):
        found.append("time zone")
    if AI_TRAILER.search(line):
        found.append("AI trailer")
    if any(not one.strip("()").startswith("GPL-3.0") for tag in LICENSE_TAG.findall(line) for one in re.split(r"\s+(?:OR|AND|WITH)\s+", tag)):
        found.append("another license")
    if MARKER in line:
        return found
    if ("/users/" in lowered or "/home/" in lowered) and any(
            user.rstrip(".").lower() not in PLACEHOLDER_USERS for user in HOME_USER.findall(line)):
        found.append("home path")
    if private_email(line):
        found.append("email address")
    return found + sorted({name for _, name in secrets(line)})


def picture_notes(data):
    """Return the text that a PNG or JPEG carries beside the picture. Part of it can be compressed."""
    notes, position = [], 8
    while data.startswith(b"\x89PNG") and position + 8 <= len(data):
        size, kind = int.from_bytes(data[position:position + 4], "big"), data[position + 4:position + 8]
        chunk = data[position + 8:position + 8 + size]
        position += size + 12
        if kind in (b"tEXt", b"zTXt", b"iTXt", b"iCCP", b"eXIf"):
            notes.append(chunk)
            start = chunk.find(b"\x78")
            while start >= 0 and kind in (b"zTXt", b"iTXt", b"iCCP"):
                try:
                    notes.append(zlib.decompressobj().decompress(chunk[start:], 1 << 20))
                    break
                except zlib.error:
                    start = chunk.find(b"\x78", start + 1)
    position = 2
    while data.startswith(b"\xff\xd8") and data[position:position + 1] == b"\xff" and data[position + 1] != 0xDA:
        size = int.from_bytes(data[position + 2:position + 4], "big")
        if data[position + 1] == 0xFE or 0xE1 <= data[position + 1] <= 0xEF:
            notes.append(data[position + 4:position + 2 + size])
        position += 2 + size
    return notes


def has_place(notes, data):
    """Say if a picture or a movie tells where it was taken."""
    for note in notes:
        start = note.find(b"Exif\0\0") + 6 if b"Exif\0\0" in note else 0
        order = {b"II": "little", b"MM": "big"}.get(note[start:start + 2])
        if order:
            first = start + int.from_bytes(note[start + 4:start + 8], order)
            count = int.from_bytes(note[first:first + 2], order)
            if any(int.from_bytes(note[first + 2 + 12 * n:first + 4 + 12 * n], order) == 0x8825 for n in range(count)):
                return True
        if b"GPSLatitude" in note:
            return True
    return b"\xa9xyz" in data or b"com.apple.quicktime.location" in data


def binary_problems(data):
    """Check the readable parts of a picture or a movie. Other binary files can hide anything, so they stop."""
    def strings(part):
        # Without the zero bytes, text in UTF-16 is readable too.
        views = (part, part.replace(b"\0", b""))
        return "\n".join(run.decode() for view in views for run in re.findall(rb"[ -~]{6,}", view)).replace(MARKER, "")

    notes = picture_notes(data)
    # Random bytes can look like an address, so only the notes are searched for those.
    found = {*problems(strings(data))} - {"email address"} | {*problems(strings(b"\n".join(notes)))}
    if not READABLE_BINARY.match(data):
        found.add(UNREADABLE)
    if has_place(notes, data):
        found.add("place where a picture was taken")
    return sorted(found)


def content_problems(data, seen):
    """Yield (line number, name) for the content of a file. A binary file has line 0.

    A line in SEEN was checked before. Versions of a file share most lines, so that saves nearly all the work.
    """
    if b"\0" in data[:8000]:
        yield from ((0, name) for name in binary_problems(data))
        return
    for number, line in enumerate(data.decode("utf-8", "replace").split("\n"), 1):
        # A file packed into one long string still has its lines. A key keeps the line after its header.
        for part in ESCAPED_BREAK.split(line) if len(line) > 4000 else (line,):
            if part in seen:
                continue
            seen.add(part)
            yield from ((number, name) for name in problems(part))
            for picture in PICTURE.findall(part) if "base64," in part else ():
                yield from ((number, name + " in a picture") for name in
                            binary_problems(base64.b64decode(picture + "=" * (-len(picture) % 4))))


# Files and commits

@functools.lru_cache(maxsize=None)
def allowed(branch):
    """The paths of a branch. The list is on dev, so main and site take it from there."""
    for place in (":", "HEAD:", "refs/heads/dev:", "refs/remotes/origin/dev:"):
        text = output("git", "show", place + FILES)
        if text:
            return json.loads(text)[branch]
    return None


def matches(path, rules):
    return any(path == rule or (rule.endswith("/") and path.startswith(rule)) for rule in rules)


def path_problems(path, branch):
    found = [name + " in the file name" for name in problems(path)]
    if SECRET_FILE.search(path):
        found.append("file that usually holds secrets")
    # APFS takes Docs/Plan and docs/plan for the same folder.
    if path.endswith(".pyc") or any((path.lower() + "/").startswith(rule.lower().rstrip("/") + "/")
                                    for rule in private().get("paths", ())):
        found.append("private file")
    elif allowed(branch) is not None and not matches(path, allowed(branch)):
        found.append("new path, not listed for %s" % branch)
    return found


def is_gpl(text):
    return hashlib.sha256(b" ".join(text.split())).hexdigest() == GPL


def file_problems(files, branch):
    """Return (place, line number, name) for (path, mode, object id) entries."""
    files = sorted(files)
    found = [(path, 0, name) for path in sorted({path for path, _, _ in files}) for name in path_problems(path, branch)]
    found += [(path, 0, "submodule") for path, mode, _ in files if mode == "160000"]
    blobs = [(path, blob) for path, mode, blob in files if mode != "160000"]
    if len(blobs) < 500:
        return found + blob_problems(blobs, branch)
    # A whole history. The versions of a file stay together, because they share most lines.
    workers = min(6, os.cpu_count() or 1)
    paths = sorted({path for path, _ in blobs})
    parts = [{*paths[number::workers * 4]} for number in range(workers * 4)]
    with concurrent.futures.ProcessPoolExecutor(workers) as pool:
        for part in pool.map(blob_problems, [[entry for entry in blobs if entry[0] in part] for part in parts],
                             [branch] * len(parts)):
            found += part
    return found


def blob_problems(entries, branch):
    found, blobs, lines = [], set(), set()
    process = subprocess.Popen(["git", "cat-file", "--batch"], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
    with process:
        for path, blob in entries:
            if blob in blobs:
                continue
            blobs.add(blob)
            process.stdin.write(blob.encode() + b"\n")
            process.stdin.flush()
            data = process.stdout.read(int(process.stdout.readline().split()[2]) + 1)[:-1]
            problems_here = content_problems(data, lines)
            # Nobody can read a font, so the web site may only have those that the list names one by one.
            if branch == "site" and path.endswith(".woff2") and data[:4] == b"wOF2" and path in (allowed(branch) or ()):
                problems_here = [entry for entry in problems_here if entry[1] != UNREADABLE]
            found += [(path, number, name) for number, name in problems_here]
            if re.search(r"(?:^|/)(?:LICENSE|LICENCE|COPYING)[^/]*$", path) and path != STORE_TERMS and not is_gpl(data):
                found.append((path, 0, "not the GNU GPL version 3"))
            if path.endswith(SOURCE_CODE) and OTHER_LICENSE.search(data[:3000].decode("utf-8", "replace")):
                found.append((path, 0, "another license"))
            if branch != "dev" and path != "LICENSE" and b"\0" not in data[:8000]:
                text = data.decode("utf-8", "replace")
                found += [(path, text.count("\n", 0, match.start()) + 1, "development detail")
                          for match in DEVELOPMENT.finditer(text)]
        process.stdin.close()
    return found


def identity_problems(role, identity):
    name, mail, offset = IDENTITY.fullmatch(identity).groups()
    login = NOREPLY.fullmatch(mail)
    if re.search(r"\b" + AI + r"\b", name, re.I):
        yield role + " that is an AI tool"
    if any(pattern.search(identity.lower()) for _, pattern in words()):
        yield "private word in the " + role
    if not login and identity.split(">")[0] != "GitHub <noreply@github.com":
        yield role + " without a GitHub noreply address"
    elif login and login.group(1).lower() != name.lower():
        yield role + " name that is not the GitHub login"
    if offset != "+0000":
        yield role + " time zone"


def message_problems(text):
    return [(number, name) for number, line in enumerate(text.splitlines(), 1)
            for name in problems(line) + ["AI tool in the name of a branch"] * bool(AI_BRANCH.search(line))]


def commit_problems(revisions, branch):
    """Yield the findings of every commit that `git rev-list` prints for these revisions."""
    commits = []
    log = git("log", "-z", "--format=%H%n%an <%ae> %ad%n%cn <%ce> %cd%n%B", "--date=raw", *revisions)
    for record in filter(None, log.split(b"\0")):
        commit, author, committer, message = (record.decode("utf-8", "replace") + "\n\n\n").split("\n", 3)
        commits.append(commit)
        for role, identity in (("author", author), ("committer", committer)):
            yield from ((commit[:9], 0, name) for name in identity_problems(role, identity))
        yield from (("%s message" % commit[:9], number, name) for number, name in message_problems(message))
    if not commits:
        return
    # A merge of a signed tag copies the tag with its author into the commit.
    headers = git("cat-file", "--batch", data="\n".join(commits).encode() + b"\n")
    position = 0
    for commit in commits:
        start = headers.index(b"\n", position) + 1
        size = int(headers[position:start].split()[2])
        names = {line.split(b" ", 1)[0] for line in headers[start:start + size].split(b"\n\n", 1)[0].split(b"\n")}
        if b"mergetag" in names:
            yield commit[:9], 0, "signed tag inside a merge, merge the commit instead of the tag"
        elif names - {b"tree", b"parent", b"author", b"committer", b"gpgsig", b""}:
            yield commit[:9], 0, "unusual header in the commit"
        position = start + size + 1
    # Every commit has to carry the license itself, a later one can't add it.
    kinds = git("cat-file", "--batch-check=%(objectname)", data="".join(
        "%s:LICENSE\n" % commit for commit in commits).encode()).decode().splitlines()
    good = {blob for blob in set(kinds) if " " not in blob and is_gpl(git("cat-file", "blob", blob))}
    yield from ((commit[:9], 0, "no GNU GPL version 3 in LICENSE") for commit, blob in zip(commits, kinds) if blob not in good)
    raw = git("log", "-m", "-z", "--raw", "--no-abbrev", "--no-renames", "--diff-filter=d", "--format=", *revisions)
    fields = [field for field in os.fsdecode(raw).split("\0") if field]
    files, position = set(), 0
    while position + 1 < len(fields):
        _, mode, _, blob, _ = fields[position].strip().lstrip(":").split(" ")
        files.add((fields[position + 1], mode, blob))
        position += 2
    yield from file_problems(files, branch)


def report(found, title):
    found = sorted(set(found))
    if not found:
        return 0
    print(title, file=sys.stderr)
    for place, number, name in found[:60]:
        print("  %s%s  %s" % (place, ":%d" % number if number else "", name), file=sys.stderr)
    if len(found) > 60:
        print("  and %d more" % (len(found) - 60), file=sys.stderr)
    names = " ".join(name for _, _, name in found)
    for part, advice in (
            ("time zone", "Time zone of a commit: run the same git command with TZ=UTC in front of it. An older author "
                          "date needs git commit --amend --date=now as well."),
            ("noreply", "Address: git config user.email ID+LOGIN@users.noreply.github.com and user.name LOGIN."),
            ("home path", "Home path in code: use $HOME, Path.home() or a path relative to the project."),
            ("not listed", "New path: if everybody may read it, add it to %s." % FILES),
            ("key", "Key or token: remove it. If it was real, revoke it.")):
        if part in names:
            print(advice, file=sys.stderr)
    if any(name in names for name in ("email address", "key", "token", "password")):
        print("A made-up value passes with `%s` on its line." % MARKER, file=sys.stderr)
    return 1


# Hooks

def is_public_line():
    """Say if this worktree is on dev or a branch made from it. Older branches are never published."""
    return subprocess.run(["git", "cat-file", "-e", "HEAD:" + SCRIPT], stderr=subprocess.DEVNULL).returncode == 0


def staged_files():
    raw = os.fsdecode(git("diff", "--cached", "--raw", "--no-abbrev", "--no-renames", "--diff-filter=d", "-z")).split("\0")
    entries = [entry.lstrip(":").split(" ") for entry in raw[::2] if entry]
    return [(path, entry[1], entry[3]) for path, entry in zip(raw[1::2], entries)]


def shorten_documents():
    """Write ~ for the home path in staged documents. Return the paths and whether the index has them."""
    pattern = home()[0]
    # `git commit FILE` works on a throwaway index. A change there would leave the real one behind.
    partial = "next-index" in os.environ.get("GIT_INDEX_FILE", "")
    root, changed = Path(output("git", "rev-parse", "--show-toplevel")), []

    def shorten(data):
        return pattern.sub("~", data.decode("utf-8", "surrogateescape")).encode("utf-8", "surrogateescape")

    for path, mode, blob in staged_files():
        if not path.lower().endswith(DOCUMENTS) or mode not in ("100644", "100755"):
            continue
        data = git("cat-file", "blob", blob)
        if shorten(data) == data:
            continue
        changed.append(path)
        if not partial:
            blob = git("hash-object", "-w", "--stdin", data=shorten(data)).decode().strip()
            git("update-index", "--cacheinfo", "%s,%s,%s" % (mode, blob, path))
        file = root / path
        # The working copy can hold further edits, so it gets the same replacement and nothing else.
        if file.is_file() and not file.is_symlink():
            file.write_bytes(shorten(file.read_bytes()))
    return changed, partial


def check_staged():
    if not is_public_line():
        return 0
    changed, partial = shorten_documents()
    for path in changed:
        print("Shortened the home path in " + path, file=sys.stderr)
    if changed and partial:
        print("Commit stopped once so that git picks up the change. Run the same command again.", file=sys.stderr)
        return 1
    found = [("this commit", 0, name) for role in ("author", "committer") for name in
             identity_problems(role, git("var", "GIT_%s_IDENT" % role.upper()).decode("utf-8", "replace").strip())]
    found += file_problems(staged_files(), "dev")
    return report(found, "Commit stopped:")


def check_message(file):
    if not is_public_line():
        return 0
    file = Path(file)
    # `git commit -v` adds the change below this line, git cuts it off itself.
    text = re.split(r"(?m)^# -+ >8 -+$", file.read_text("utf-8"))[0]
    clean = AI_BRANCH.sub("", home()[0].sub("~", AI_TRAILER.sub("", text)))
    if clean != text:
        file.write_text(clean.rstrip() + "\n", "utf-8")
        print("Cleaned the commit message.", file=sys.stderr)
    clean = "\n".join("" if line.startswith("#") else line for line in clean.splitlines())
    return report([("commit message", *found) for found in message_problems(clean)], "Commit stopped:")


def checked(branch):
    """The commits of a branch that passed before. Their history needs no second look."""
    file = git_folder() / "commit-check" / branch
    commits = file.read_text().split() if file.exists() else []
    kinds = git("cat-file", "--batch-check=%(objecttype)", data="".join(commit + "\n" for commit in commits).encode())
    return [commit for commit, kind in zip(commits, kinds.decode().splitlines()) if kind == "commit"]


def check_move(commit, branch, public=None):
    """Check what COMMIT brings to a branch, and remember it when it is fine. PUBLIC is what GitHub has."""
    known = checked(branch) if public is None else public
    found = list(commit_problems([commit, "--not", *known], branch)) if commit not in known else []
    if not found and commit not in known:
        file = git_folder() / "commit-check" / branch
        file.parent.mkdir(exist_ok=True)
        file.write_text("\n".join([commit, *checked(branch)[:9]]) + "\n")
    return found


def is_none(commit):
    return not commit.strip("0")


def gate():
    result = 0
    for line in sys.stdin.read().splitlines():
        _, new, ref = line.split(" ", 2)
        # On a Mac refs/heads/Dev is the same file as refs/heads/dev.
        branch = BRANCHES.get(ref.lower())
        if branch and not is_none(new):
            result |= report(check_move(new, branch), "%s stays where it is:" % branch)
    return result


def check_push():
    result = 0
    for line in sys.stdin.read().splitlines():
        _, commit, ref, before = line.rsplit(" ", 3)
        if is_none(commit):
            continue
        if ref in BRANCHES:
            # Not the list of checked commits: the private words or this script can be newer than that.
            found = check_move(commit, BRANCHES[ref], [before] if output("git", "cat-file", "-t", before) == "commit" else [])
        elif re.fullmatch(r"refs/tags/v\d+(?:\.\d+)*(?:-(?:alpha|beta|rc)\.?\d*)?", ref) and git("cat-file", "-t", commit) == b"commit\n":
            found = check_move(commit, "main")
        else:
            found = [(ref, 0, "only dev, main, site and plain tags like v1.0 on main are public")]
        result |= report(found, "Nothing was pushed:")
    return result


def check_branch(branch, ref):
    result = report(commit_problems([ref], branch), "Not fit for %s:" % branch)
    if not result:
        print("%s: %s commits are clean." % (ref, output("git", "rev-list", "--count", ref)))
    return result


def install():
    folder = Path(output("git", "rev-parse", "--path-format=absolute", "--git-path", "hooks"))
    run = 'exec /usr/bin/python3 -I "$(dirname "$0")/check_commits.py" '
    hooks = {
        "pre-commit": run + "staged", "pre-merge-commit": run + "staged", "commit-msg": run + 'message "$1"',
        "pre-push": run + "push",
        "reference-transaction": '[ "$1" = prepared ] || exit 0\nmoves=$(cat)\ncase "$moves" in\n'
                                 "*refs/heads/[dD][eE][vV]*|*refs/heads/[mM][aA][iI][nN]*|*refs/heads/[sS][iI][tT][eE]*) ;;\n*) exit 0 ;;\nesac\n"
                                 "printf '%s\\n' \"$moves\" | " + run + "gate"}
    for name in hooks:
        file = folder / name
        if file.exists() and HOOK_NOTE not in file.read_text("utf-8", "replace"):
            print("%s already exists and is not ours. Nothing installed." % file, file=sys.stderr)
            return 1
    folder.mkdir(parents=True, exist_ok=True)
    # A copy, because a worktree on an older branch does not have this script.
    shutil.copyfile(__file__, folder / "check_commits.py")
    for name, command in hooks.items():
        file = folder / name
        file.write_text("#!/bin/sh\n%s\n%s\n" % (HOOK_NOTE, command.replace("| exec", "|")), "utf-8")
        file.chmod(0o755)
    print("Installed in %s" % folder)
    identity = git("var", "GIT_AUTHOR_IDENT").decode("utf-8", "replace").strip()
    report([("git config", 0, name) for name in identity_problems("author", identity[:-5] + "+0000")],
           "Commits will stop until this is set:")
    print("Commit with TZ=UTC git commit, so that your time zone stays private.")
    if private():
        remember_list()
    else:
        print("No private words are stored yet. See the private command in %s." % SCRIPT)
    return 0


if __name__ == "__main__":
    commands = {"install": install, "staged": check_staged, "message": check_message, "gate": gate,
                "push": check_push, "branch": check_branch, "private": store_private}
    if len(sys.argv) < 2 or sys.argv[1] not in commands:
        sys.exit(__doc__)
    sys.exit(commands[sys.argv[1]](*sys.argv[2:] if sys.argv[1] in ("message", "branch") else ()))
