# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Fetch the recorded instruments that the songs play, about 390 MB.

python3 -I samples.py [FOLDER]    FOLDER is website/music/samples if it isn't given

Each file comes from a fixed commit on GitHub and is compared with its checksum. Files that are there already
stay, so the same command goes on after a break. README.md has the license of each instrument.
"""

from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
from pathlib import Path
import re
import sys
import urllib.parse
import urllib.request

PIANO = ("sfzinstruments/SalamanderGrandPiano", "3382bf9496bba2486f5ab0de55a264d1dfc38404")
ORCHESTRA = ("sgossner/VSCO-2-CE", "52ceb8232052f43e60090dbdccc6eff7d0252ac2")
# The folder on GitHub, our name for the instrument, and what the names of its files have to contain.
PICK = (
    ("Strings/Harp/", "harp", ""), ("Percussion/Marimba/", "marimba", ""), ("Strings/Violin Section/susVib/", "violins", "_v1"),
    ("Strings/Viola Section/susvib/", "violas", "_v1_1"), ("Strings/Cello Section/susvib/", "cellos", "_v1_1"),
    ("Strings/Solo Contrabass/Pizz/", "bass", "_v1_rr1"), ("Keys/Upright Nr1/", "upright", "_(?:pp|mf)_RR1"),
    ("Woodwinds/Clarinet/susLong/", "clarinet", "_v1_"), ("Woodwinds/Flute/susNV/", "flute", "_v1_"),
)


def read(address):
    for attempt in range(4):
        try:
            with urllib.request.urlopen(address, timeout=60) as reply:
                return reply.read()
        except OSError as error:
            last = error
    raise last


def files(source):
    listing = json.loads(read("https://api.github.com/repos/%s/git/trees/%s?recursive=1" % source))
    return [entry for entry in listing["tree"] if entry["type"] == "blob"]


def wanted():
    """Our name for each file, where it comes from, and its entry in the list of GitHub."""
    for entry in files(PIANO):
        # Four of the sixteen strengths of the piano are enough.
        if match := re.search(r"/([A-G]#?\d)v([2468])\.flac$", entry["path"]):
            yield "grand/%s_v%s.flac" % match.groups(), PIANO, entry
    for entry in files(ORCHESTRA):
        for folder, name, part in PICK:
            file = entry["path"].removeprefix(folder)
            if file != entry["path"] and "/" not in file and file.lower().endswith(".wav") and re.search(part, file):
                yield "%s/%s" % (name, file), ORCHESTRA, entry


def fetch(job):
    file, (repository, commit), entry = job
    if file.is_file() and file.stat().st_size == entry["size"]:
        return None
    try:
        data = read("https://raw.githubusercontent.com/%s/%s/%s" % (repository, commit, urllib.parse.quote(entry["path"])))
    except OSError as error:
        return "%s: %s" % (file.name, error)
    if hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest() != entry["sha"]:
        return file.name + ": wrong checksum"
    file.parent.mkdir(parents=True, exist_ok=True)
    file.write_bytes(data)
    return None


def main(folder=Path(__file__).resolve().parent / "samples"):
    jobs = [(Path(folder) / name, source, entry) for name, source, entry in wanted()]
    print("%d files, %d MB in %s" % (len(jobs), sum(entry["size"] for _, _, entry in jobs) / 1e6, folder), flush=True)
    with ThreadPoolExecutor(8) as pool:
        failed = [text for text in pool.map(fetch, jobs) if text]
    print("\n".join(failed) if failed else "complete")
    return bool(failed)


if __name__ == "__main__":
    sys.exit(main(*sys.argv[1:2]))
