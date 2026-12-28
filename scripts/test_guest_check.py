# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later
"""python3 -B scripts/test_guest_check.py checks the guest check without a VM."""

import json
import os
from pathlib import Path
import re
import runpy
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import guest_check

PRODUCT = "work/.build/arm64-apple-macosx/debug/CopyFrostCore.build/old.o"


class BuildFolderTests(unittest.TestCase):
    """The real scripts run in a temp folder. Only the checks that need the VM are left out."""

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.job = Path(folder.name)
        (self.job / "results").mkdir()
        (self.job / "work/.build/checkouts/GRDB.swift").mkdir(parents=True)
        for name in ("ISOLATED", "CLAIM"):
            change = mock.patch.object(guest_check, name, "")
            change.start()
            self.addCleanup(change.stop)

    def shell(self, script):
        # A disk with room, so that no folder is removed on a full one.
        prelude = "set -eu; df() { echo 'disk 0 0 99999'; }; cd \"$G\"\n"
        result = subprocess.run(["/bin/bash", "-c", prelude + script], env=os.environ | {"G": str(self.job)},
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def switch(self, tree):
        self.shell(f"tree={tree}\n" + guest_check.SWAP)

    def build(self, tree, log):
        """One package build that leaves its product behind and ends with this log line."""
        self.switch(tree)
        self.start(log)

    def start(self, log, **options):
        (self.job / "work/inputs.sha256").write_text("inputs")
        manifest = guest_check.hashlib.sha256(b"inputs").hexdigest()
        self.shell(guest_check.start_script("run", manifest, **options)
                   + f"mkdir -p \"$G/{Path(PRODUCT).parent}\"; touch \"$G/{PRODUCT}\"\n"
                   + f"echo '{log}' > \"$R/log\"\n" + guest_check.BUILT)

    def product_stays(self):
        return (self.job / PRODUCT).exists()

    def test_a_finished_build_is_kept(self):
        self.build("one", "Build complete!")
        self.switch("one")
        self.assertTrue(self.product_stays())

    def test_a_failed_build_is_cleared_for_the_next_run_of_the_same_tree(self):
        self.build("one", "error: no such module")
        self.switch("one")
        self.assertFalse(self.product_stays())

    def test_a_failed_build_is_cleared_after_another_tree_was_built(self):
        self.build("two", "Build complete!")
        self.build("one", "error: no such module")
        self.build("two", "Build complete!")
        self.switch("one")
        self.assertFalse(self.product_stays())
        self.switch("two")
        self.assertTrue(self.product_stays(), "the finished build of the other tree is kept")

    def test_a_new_tree_does_not_start_from_a_failed_build(self):
        self.build("one", "error: no such module")
        self.switch("new")
        self.assertFalse(self.product_stays())

    def test_a_flags_run_leaves_the_marker_as_it_was(self):
        sent = []

        def guest(script, *_, **__):
            sent.append(script)
            return subprocess.CompletedProcess([], 0, b"", b"")

        with tempfile.TemporaryDirectory() as out, mock.patch.object(guest_check, "guest", guest), \
                mock.patch.object(guest_check, "stage", lambda tree: ("0" * 64, ("abc", False))), \
                mock.patch("builtins.print"), self.assertRaises(SystemExit):
            guest_check.flags(mock.Mock(case="release", system="swiftpm", lines=5), Path(out), "run")
        self.assertEqual(len(sent), 1)
        self.assertNotIn("unfinished", sent[0])


class SelectionTests(unittest.TestCase):
    def run_ui(self, only, ran):
        """What run_ui makes of a run in which these tests passed."""
        with tempfile.TemporaryDirectory() as folder:
            out = Path(folder)

            def fetch(*_):
                (out / "summary.json").write_text(json.dumps(dict(totalTestCount=len(ran), passedTests=len(ran))))
                cases = [dict(nodeType="Test Case", nodeIdentifier=f"{name}()") for name in ran]
                (out / "tests.json").write_text(json.dumps(dict(testNodes=[dict(nodeType="Test Plan", children=cases)])))

            with mock.patch.object(guest_check, "fetch", fetch), \
                    mock.patch.object(guest_check, "guest", lambda *_, **__: subprocess.CompletedProcess([], 0, b"", b"")):
                passed, _, lines = guest_check.run_ui(out, "run", "0" * 64, only, False)
            return passed, lines

    def test_a_misspelled_class_fails_beside_a_real_one(self):
        passed, lines = self.run_ui(["PanelTests", "PanleTests"], ["PanelTests/testOne", "PanelTests/testTwo"])
        self.assertFalse(passed)
        self.assertEqual(lines, ["Asked for but did not run: PanleTests"])

    def test_a_misspelled_test_fails_beside_a_class(self):
        passed, lines = self.run_ui(["PanelTests", "MenuTests/testTow"], ["PanelTests/testOne", "MenuTests/testTwo"])
        self.assertFalse(passed)
        self.assertEqual(lines, ["Asked for but did not run: MenuTests/testTow"])

    def test_a_class_and_a_test_that_ran_pass(self):
        self.assertEqual(self.run_ui(["PanelTests", "MenuTests/testTwo"], ["PanelTests/testOne", "MenuTests/testTwo"]), (True, []))


class StagedScriptTests(unittest.TestCase):
    """The guest gets a copy of the tree with only the files that stage-guest.py lists."""

    def test_every_script_that_runs_in_the_copied_tree_is_staged(self):
        used = set()
        for name in ("guest_check.py", "verify-guest.py"):
            source = (ROOT / "scripts" / name).read_text(encoding="utf-8")
            used |= set(re.findall(r"python3 (?:-\w )*(scripts/[\w-]+\.py)", source))
            used |= set(re.findall(r'(?:"-\w", "|"\./)(scripts/[\w-]+\.(?:py|sh))"', source))
            used |= {"scripts/" + file for file in re.findall(r'with_name\("([\w-]+\.py)"\)', source)}
        # One of each way to run or load, so that a changed way of writing it can't empty the list.
        for name in ("verify-guest.py", "check_translations.py", "test_native_ui_result.py", "test-native-ui.sh"):
            self.assertIn("scripts/" + name, used)
        staged = runpy.run_path(str(ROOT / "scripts/stage-guest.py"))["FILES"]
        self.assertEqual(sorted(used - set(staged)), [])


if __name__ == "__main__":
    unittest.main()
