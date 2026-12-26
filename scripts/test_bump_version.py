# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later
"""python3 -B scripts/test_bump_version.py checks how the version is raised."""

import json
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import bump_version
from bump_version import NOTES, PLISTS


class BumpTests(unittest.TestCase):
    """Work on copies of the real files, so a change of their layout shows up here."""

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.base = Path(folder.name)
        for path in (*PLISTS, NOTES, "scripts/bump_version.py"):
            (self.base / path).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / path, self.base / path)
        for path in PLISTS:
            self.set(path, "1.2.3", "7")
        self.notes({"1.2.3": {"features": ["Something new"], "fixes": []}})
        self.git("init", "-q", "-b", "dev")
        self.git("config", "user.name", "tester")
        self.git("config", "user.email", "tester@users.noreply.github.com")
        self.save()

    def set(self, path, version, build):
        file = self.base / path
        info = plistlib.loads(file.read_bytes())
        info.update(CFBundleShortVersionString=version, CFBundleVersion=build)
        file.write_bytes(plistlib.dumps(info))

    def notes(self, versions=None):
        if versions is not None:
            (self.base / NOTES).write_text(json.dumps({"versions": versions}))
        return json.loads((self.base / NOTES).read_text())["versions"]

    def git(self, *args):
        subprocess.run(["git", "-C", str(self.base), *args], env={**os.environ, "TZ": "UTC"}, check=True, capture_output=True)

    def save(self, tag=None):
        self.git("add", "-A")
        self.git("commit", "-q", "--allow-empty", "-m", "Change")
        if tag:
            self.git("tag", tag)

    def run_script(self, *args, code=0):
        done = subprocess.run([sys.executable, "-B", str(self.base / "scripts/bump_version.py"), *args], capture_output=True, text=True)
        self.assertEqual(done.returncode, code, done.stdout + done.stderr)
        return done.stdout + done.stderr

    def versions(self):
        found = [plistlib.loads((self.base / path).read_bytes()) for path in PLISTS]
        return [(info["CFBundleShortVersionString"], info["CFBundleVersion"]) for info in found]

    def test_each_part_raises_both_files_and_the_build(self):
        for part, version, build in (("patch", "1.2.4", "8"), ("minor", "1.3.0", "9"), ("major", "2.0.0", "10"), ("build", "2.0.0", "11")):
            self.run_script(part)
            self.assertEqual(self.versions(), [(version, build)] * 2, part)

    def test_an_exact_version_has_to_be_higher(self):
        for part in ("1.2.3", "1.2.2", "0.9.9"):
            self.assertIn("not higher", self.run_script(part, code=1))
        self.assertEqual(self.versions(), [("1.2.3", "7")] * 2)
        self.run_script("1.10.0")
        self.assertEqual(self.versions(), [("1.10.0", "8")] * 2)
        self.assertEqual(list(self.notes()), ["1.10.0", "1.2.3"])

    def test_only_the_two_numbers_change_in_the_real_files(self):
        for path in PLISTS:
            shutil.copyfile(ROOT / path, self.base / path)
        self.run_script("minor")
        for path in PLISTS:
            before, after = ((folder / path).read_text().splitlines() for folder in (ROOT, self.base))
            self.assertEqual(len(before), len(after))
            self.assertEqual(sum(one != other for one, other in zip(before, after)), 2, path)

    def test_the_new_version_gets_empty_notes_on_top(self):
        self.run_script("patch")
        self.assertEqual(list(self.notes()), ["1.2.4", "1.2.3"])
        self.assertEqual((self.notes()["1.2.4"]["features"], self.notes()["1.2.4"]["fixes"]), ([], []))

    def test_a_second_bump_drops_the_notes_nobody_wrote(self):
        self.run_script("patch")
        self.run_script("minor")
        self.assertEqual(list(self.notes()), ["1.3.0", "1.2.3"])

    def test_a_build_bump_keeps_the_notes(self):
        before = (self.base / NOTES).read_bytes()
        self.run_script("build")
        self.assertEqual((self.base / NOTES).read_bytes(), before)

    def test_different_or_unreadable_versions_change_nothing(self):
        for version, build in (("1.2.2", "7"), ("1.2.3", "6"), ("1.2", "7"), ("1.2.3", "1a")):
            self.set(PLISTS[1], version, build)
            before = [(self.base / path).read_bytes() for path in (*PLISTS, NOTES)]
            self.run_script("patch", code=1)
            self.assertEqual([(self.base / path).read_bytes() for path in (*PLISTS, NOTES)], before)

    def test_a_wrong_part_changes_nothing(self):
        for args in ((), ("huge",), ("1.3",), ("v1.3.0",), ("patch", "minor")):
            self.run_script(*args, code=1)
        self.assertEqual(self.versions(), [("1.2.3", "7")] * 2)

    def test_a_release_needs_notes(self):
        self.assertIn("ready", self.run_script("check"))
        self.run_script("patch")
        self.save()
        self.assertIn("no text for 1.2.4", self.run_script("check", code=1))
        self.notes({"1.2.4": {"features": [], "fixes": [{"title": "A fix", "text": "It works again."}]}})
        self.save()
        self.run_script("check")

    def test_blank_notes_do_not_count(self):
        self.notes({"1.2.3": {"features": ["  "], "fixes": [{"title": "Title only", "text": ""}]}})
        self.save()
        self.run_script("check", code=1)

    def test_a_released_version_can_not_go_out_again(self):
        self.save(tag="v1.2.3")
        self.assertIn("already released", self.run_script("check", code=1))
        self.run_script("build")
        self.save()
        self.run_script("check")

    def test_a_version_below_the_last_release_stops(self):
        self.save(tag="v1.2.3")
        for path in PLISTS:
            self.set(path, "1.1.0", "8")
        self.notes({"1.1.0": {"features": ["Old"], "fixes": []}})
        self.save()
        self.assertIn("already released", self.run_script("check", code=1))


if __name__ == "__main__":
    unittest.main()
