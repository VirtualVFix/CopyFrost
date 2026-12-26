# SPDX-License-Identifier: GPL-3.0-or-later
"""Review tool regressions. Use generated swatches, never product or desktop data."""
import argparse
import contextlib
import io
import json
from pathlib import Path
import struct
import subprocess
import tempfile
import types
import unittest
from unittest import mock
import zlib

from check_specs import check, coverage
import guest_check
from review_native_ui import board, digest, packet


def swatch(rgb, width=2):
    def chunk(name, data):
        return struct.pack(">I", len(data)) + name + data + struct.pack(">I", zlib.crc32(name + data))
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, 2, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress((b"\0"+bytes(rgb)*width)*2)) + chunk(b"IEND", b""))


class ReviewChecks(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.base = Path(temporary.name)
        self.data = packet(["sample"], {"sample"}, "a"*64, "b"*64)
        self.data.update(syntheticReviewed=True, appExecutable="c"*64, appVersion="Sample", macOS="15")
        self.case = self.data["cases"][0]
        for case in self.data["cases"]:
            case.update(action="Open <review>", expected="Ready", result="pending", nativeScale=1)
            for key, rgb in (("design",(20,30,40)),("native",(25,30,40))):
                png = swatch(rgb)
                (self.base / case[key]).write_bytes(png)
                case[key+"SHA256"] = digest(png)

    def render(self):
        return board(self.data, self.base, {"sample"}, "a"*64, "b"*64)

    def test_synthetic_board_keeps_both_themes_and_does_not_infer_match(self):
        html = self.render()
        self.assertEqual(html.count("data:image/png;base64,"), 4)
        self.assertIn("Open &lt;review&gt;", html)
        self.assertIn("pending", html)
        self.assertNotIn("<script", html)

    def test_requires_matching_candidate_and_sanitized_evidence(self):
        for key, bad in [("candidate","old"),("studio","old"),("syntheticReviewed",False),("appExecutable","")]:
            with self.subTest(key=key):
                old = self.data[key]
                self.data[key] = bad
                with self.assertRaises(ValueError):
                    self.render()
                self.data[key] = old

    def test_rejects_replaced_images_and_reused_baseline(self):
        self.case.update(native=self.case["design"],nativeSHA256=self.case["designSHA256"])
        with self.assertRaisesRegex(ValueError, "Same capture"):
            self.render()
        self.case.update(nativeSHA256="0"*64)
        with self.assertRaisesRegex(ValueError, "Changed native"):
            self.render()

    def test_rejects_unsupported_pass(self):
        self.case.update(result="match")
        with self.assertRaisesRegex(ValueError, "observed"):
            self.render()
        self.case.update(observed="Example",nativeScale=2)
        with self.assertRaisesRegex(ValueError, "frame sizes"):
            self.render()

    def test_blocked_needs_reason_and_cannot_pass_as_screenshot(self):
        self.case.update(result="blocked")
        with self.assertRaisesRegex(ValueError, "blockers"):
            self.render()
        self.case.update(note="Permission unavailable")
        self.assertEqual(self.render().count("data:image/png;base64,"), 2)

    def test_duplicate_unlinked_and_removed_scenes(self):
        row = dict(id="ui.test", title="Example", current="A", target="B", example="X", invariant="Y",
                   related=[],scenes=["sample"], source=[["scripts/test_review_tools.py","class ReviewChecks"]],
                   tests=[],testGap="Example only")
        check([row])
        with self.assertRaises(ValueError):
            check([row, row])
        with self.assertRaises(ValueError):
            coverage([row], {"renamed"})
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(coverage([row], {"sample","new"}), {"new"})
        with self.assertRaises(ValueError):
            check([{**row, "related":["app.missing"]}])


class UnitSkips(unittest.TestCase):
    """A unit run passes only when every skipped test is one we expect. The VM is replaced by its output."""
    listed = "CopyFrostCoreTests.SecureEnclaveKeyWrapTests testWrappedBlobIsExpectedSize"
    other = "CopyFrostCoreTests.LuhnTests testValidNumber"

    def run_unit(self, output, filter="", off=()):
        args = types.SimpleNamespace(command="unit", filter=filter, release=False, tree=None, lines=40, off=off)
        done = subprocess.CompletedProcess([], 0, output.encode(), b"")
        with tempfile.TemporaryDirectory() as folder, \
                mock.patch.object(guest_check, "stage", return_value=("m" * 64, ("abc", False))), \
                mock.patch.object(guest_check, "start_script", return_value=""), \
                mock.patch.object(guest_check, "guest", return_value=done) as guest, \
                contextlib.redirect_stdout(io.StringIO()) as printed, self.assertRaises(SystemExit) as end:
            guest_check.unit(args, Path(folder), "sample")
        self.script = guest.call_args.args[0]
        return end.exception.code, printed.getvalue()

    @staticmethod
    def output(*skipped):
        lines = [f"Test Case '-[{name}]' skipped (0.001 seconds)." for name in skipped]
        lines.append(f"\t Executed 3 tests, with {len(skipped)} tests skipped and 0 failures (0 unexpected)")
        return "\n".join(lines)

    def test_a_filter_the_vm_would_refuse_never_joins_the_queue(self):
        self.assertEqual(guest_check.test_filter("SettingsTests|LuhnTests/testValid"), "SettingsTests|LuhnTests/testValid")
        for value in ["View.*Tests", "A;ls", "$(ls)", "A B"]:
            with self.assertRaises(argparse.ArgumentTypeError):
                guest_check.test_filter(value)

    def test_a_feature_can_be_left_out(self):
        self.run_unit(self.output(), off=["COPYFROST_AUTO_PASTE"])
        self.assertLess(self.script.index("export COPYFROST_AUTO_PASTE=0\n"), self.script.index("swift test"))
        self.run_unit(self.output())
        self.assertNotIn("COPYFROST_", self.script)
        self.assertEqual(guest_check.feature("COPYFROST_AUTO_PASTE"), "COPYFROST_AUTO_PASTE")
        for value in ["COPYFROST_AUTO_PAST", "COPYFROST_AUTO_PASTE=1", "PATH", "COPYFROST_MISSING"]:
            with self.assertRaises(argparse.ArgumentTypeError):
                guest_check.feature(value)

    def test_listed_skip_passes(self):
        code, printed = self.run_unit(self.output(self.listed))
        self.assertEqual(code, 0, printed)

    def test_unlisted_skip_fails_with_and_without_a_filter(self):
        for chosen in ("", "LuhnTests"):
            with self.subTest(filter=chosen):
                code, printed = self.run_unit(self.output(self.listed, self.other), chosen)
                self.assertEqual(code, 1, printed)
                self.assertIn("Skipped and not on the list: LuhnTests testValidNumber", printed)
                self.assertNotIn("on the list: SecureEnclave", printed)

    def test_skipped_swift_testing_case_fails(self):
        code, printed = self.run_unit(self.output() + "\n\u279c  Test sample() skipped.")
        self.assertEqual(code, 1, printed)
        self.assertIn("on the list: sample()", printed)

    def test_listed_names_still_exist(self):
        tests = Path(__file__).resolve().parents[1] / "Tests"
        for name, reason in guest_check.ALLOWED_SKIPS.items():
            suite, test = name.split()
            sources = [p.read_text() for p in tests.glob(f"*/{suite}.swift")]
            self.assertTrue(reason and any(f"func {test}()" in source for source in sources), name)


class FreshBuild(unittest.TestCase):
    """SwiftPM writes a module's Info.plist only while it plans, so a kept plan would look for the deleted one."""

    def test_removing_our_modules_also_removes_the_saved_plan(self):
        with tempfile.TemporaryDirectory() as folder:
            build = Path(folder) / "work/.build"
            debug = build / "arm64-apple-macosx/debug"
            gone = [debug / "CopyFrostCore.build/Info.plist", debug / "description.json",
                    debug / "plugin-tools-description.json", build / "debug.yaml", build / "plugin-tools.yaml",
                    Path(folder) / "dd/Build/Intermediates.noindex/CopyFrost.build/state"]
            kept = [debug / "GRDB.build/GRDB.o", build / "workspace-state.json"]
            for path in gone + kept:
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text("")
            subprocess.run(["/bin/bash", "-c", "set -eu; " + guest_check.FRESH], env={"G": folder}, check=True)
            subprocess.run(["/bin/bash", "-c", "set -eu; " + guest_check.FRESH], env={"G": folder}, check=True)
            self.assertEqual([p.name for p in gone if p.exists()], [])
            self.assertEqual([p.name for p in kept if not p.exists()], [])


if __name__ == "__main__":
    unittest.main()
