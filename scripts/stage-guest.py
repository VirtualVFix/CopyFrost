# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later

"""Package only CopyFrost build and verification inputs. This never starts a guest."""

import argparse
import hashlib
from pathlib import Path
import re
import tarfile
from io import BytesIO

ROOT = Path(__file__).resolve().parents[1]
ROOTS = ("Sources", "Tests", "UITestHost", "UITests")
FILES = ("Package.swift", "Package.resolved", "project.yml", "LICENSE", "Makefile",
         "scripts/check-build-flags.py", "scripts/check-transform-app.py", "scripts/test_transform_app.py",
         "scripts/generate-project.sh",
         "scripts/test-native-ui.sh", "scripts/native_ui_result.py",
         "scripts/test_native_ui_result.py", "scripts/verify-guest.py",
         "scripts/check_translations.py")
SUFFIXES = {".swift", ".c", ".h", ".plist", ".entitlements", ".json", ".png",
            ".txt", ".xcprivacy", ".strings", ".xcstrings", ".icns"}


# Two original samples embedded in the design gallery. Only the test host packages them.
SAMPLES = {
    "UITestHost/Samples/EveningSail.jpg": "f863c4c7c85fd061aaa61876fdea08c2e989051b678226ef0bba510c83ef82a8",
    "UITestHost/Samples/EveningSail.mp4": "930439951f159aa2c232ca21f1b10a8448b41297994f725fd077928d8a64393d",
}


def inputs():
    names = list(FILES)
    for folder in ROOTS:
        directory = ROOT / folder
        if directory.is_symlink() or not directory.is_dir():
            raise SystemExit("Missing or linked input directory: " + folder)
        for path in directory.rglob("*"):
            if path.is_symlink():
                raise SystemExit("Linked input: " + str(path.relative_to(ROOT)))
            if path.is_dir() or path.name == ".DS_Store":
                continue
            if path.suffix not in SUFFIXES and path.relative_to(ROOT).as_posix() not in SAMPLES:
                raise SystemExit("Review additional file: " + str(path.relative_to(ROOT)))
            names.append(path.relative_to(ROOT).as_posix())
    if len(set(name.casefold() for name in names)) != len(names):
        raise SystemExit("Case-insensitive path collision.")
    for name in sorted(names):
        path = ROOT / name
        if (not re.fullmatch(r"[a-zA-Z0-9_][a-zA-Z0-9_+./@-]*", name) or "/." in name
                or path.resolve() != path or not path.is_file() or path.stat().st_size > 25_000_000):
            raise SystemExit("Review input: " + name)
        data = path.read_bytes()
        if name in SAMPLES and hashlib.sha256(data).hexdigest() != SAMPLES[name]:
            raise SystemExit("Review changed test sample: " + name)
        yield name, data


def add(archive, name, data):
    entry = tarfile.TarInfo(name)
    entry.size = len(data)
    entry.mode = 0o755 if name in ("scripts/test-native-ui.sh", "scripts/generate-project.sh") else 0o644
    archive.addfile(entry, BytesIO(data))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", nargs="?", type=Path, help="New .tar.gz path. Omit to inspect the manifest.")
    args = parser.parse_args()
    files = list(inputs())
    manifest = "".join(hashlib.sha256(data).hexdigest() + "  " + name + "\n"
                       for name, data in files).encode()
    if args.archive is None:
        print(manifest.decode(), end="")
        return
    with args.archive.open("xb") as stream:
        args.archive.chmod(0o600)
        with tarfile.open(fileobj=stream, mode="w:gz") as archive:
            for name, data in files:
                add(archive, name, data)
            add(archive, "inputs.sha256", manifest)
    print("Files", len(files))
    print("Input manifest SHA-256", hashlib.sha256(manifest).hexdigest())
    print("Archive SHA-256", hashlib.sha256(args.archive.read_bytes()).hexdigest())


if __name__ == "__main__":
    main()
