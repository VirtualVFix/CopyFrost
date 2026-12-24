# SPDX-License-Identifier: GPL-3.0-or-later
"""Review tool regressions. Use generated swatches, never product or desktop data."""
import contextlib
import io
import json
from pathlib import Path
import struct
import tempfile
import unittest
import zlib

from check_specs import check, coverage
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


if __name__ == "__main__":
    unittest.main()
