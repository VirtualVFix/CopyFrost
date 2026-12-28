# CopyFrost: secure clipboard manager for macOS.
# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later
"""A screen without a native picture must never be shown as an ordinary pair."""
import contextlib
import io
import json
from pathlib import Path
import re
import sys
import tempfile
import unittest

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).parent))
import refresh

PAIR = dict(design="example", native="history:before:n")
BOTH = {tone + "-history-before": None for tone in refresh.TONES}


class NativePictureTests(unittest.TestCase):
    def test_pair_needs_both_appearances(self):
        self.assertEqual(refresh.screen_status(PAIR, BOTH), "pair")
        self.assertEqual(refresh.screen_status(PAIR, {}), "waiting")
        self.assertEqual(refresh.screen_status(PAIR, {"light-history-before": None}), "waiting")

    def test_one_sided_rows(self):
        self.assertEqual(refresh.screen_status(dict(design="example", native=""), {}), "unpaired")
        self.assertEqual(refresh.screen_status(dict(design="", native="history:before:n"), BOTH), "native")
        self.assertEqual(refresh.screen_status(dict(design="", native="history:before:n"), {}), "waiting")

    def test_a_test_host_window_is_not_a_native_picture(self):
        row = dict(design="example", native="history:showsave:n")
        pictures = {tone + "-history-showsave": None for tone in refresh.TONES}
        self.assertEqual(refresh.screen_status(row, pictures), "waiting")

    def test_every_export_host_variant_is_listed(self):
        script = (refresh.ROOT / "scripts/guest/shots.sh").read_text()
        variants = set(re.findall(r"^\s*([\w-]+)\) flag=\(--paper-flow export\)", script, re.M))
        self.assertTrue(variants)
        self.assertLessEqual(variants, refresh.HOST_WINDOWS)

    def test_pictures_up_to_the_old_run_are_marked_as_older(self):
        self.assertTrue(refresh.older_build("7bb4de4"))
        self.assertTrue(refresh.older_build("aeb4814+edits"))
        self.assertTrue(refresh.older_build("d90a7a0"), "A commit from before the rename")
        self.assertFalse(refresh.older_build("d9b34e6"))

    def test_the_user_guide_needs_every_picture_from_one_clean_and_recent_build(self):
        rows = refresh.readme_rows()
        names = [refresh.native_names(row)[tone] for row in rows for tone in refresh.TONES]
        script = (refresh.ROOT / "scripts/guest/shots.sh").read_text()
        for variant in {row["native"].split(":")[1] for row in rows} - {"before"}:
            self.assertRegex(script, rf"(?m)^ +{variant}\) ")
        shots = {name: (Path(name + ".png"), "d9b34e6", "run") for name in names}
        self.assertEqual(refresh.readme_commit(shots), "d9b34e6")
        def refused(changes):
            with self.assertRaises(SystemExit) as stop:
                refresh.readme_commit({name: shot for name, shot in {**shots, **changes}.items() if shot})
            return str(stop.exception)
        self.assertIn(names[-1], refused({names[-1]: None}))
        self.assertIn("8906e12", refused({names[0]: (Path("x.png"), "8906e12", "run")}))
        self.assertIn("edits", refused({name: (Path("x.png"), "d9b34e6+edits", "run") for name in names}))
        self.assertIn("older", refused({name: (Path("x.png"), "7bb4de4", "run") for name in names}))

    def test_the_design_page_shows_every_studio_picture_with_its_address(self):
        page = (refresh.UI / "README.md").read_text(encoding="utf-8")
        pictures = {f"{name}-{tone}.webp" for name in ("studio", *refresh.STUDIO) for tone in refresh.TONES}
        self.assertEqual({path.name for path in (refresh.UI / "assets/studio").iterdir()}, pictures)
        self.assertEqual(set(re.findall(r"assets/studio/([\w-]+\.webp)", page)), pictures)
        cells = re.findall(r"assets/studio/(\w+)-light\.webp\"[^|]*?`#([\w-]+)`", page)
        self.assertEqual(dict(cells), refresh.STUDIO)

    def test_four_screens_are_compared_in_every_language_of_the_app(self):
        catalog = json.loads((refresh.ROOT / "Sources/CopyFrostApp/Resources/Localizable.xcstrings").read_text(encoding="utf-8"))
        spoken = {language for text in catalog["strings"].values() for language in text.get("localizations", {})} - {"en"}
        self.assertEqual(set(refresh.LANGUAGES), spoken)
        rows = {row["id"]: row for row in refresh.scenes()}
        for language, name in refresh.LANGUAGES.items():
            for screen in refresh.LANGUAGE_SCREENS:
                row, english = rows[f"{language}-{screen}"], rows[screen]
                # The design stays in English, so only the app picture is a new one.
                self.assertEqual([row[k] for k in ("base", "design", "click", "native", "language")],
                                 [screen, english["design"], english["click"], english["native"], language])
                self.assertTrue(english["design"] and english["native"])
                self.assertIn(name, row["title"])
        self.assertEqual({row["language"] for row in rows.values()}, {"", *refresh.LANGUAGES})
        self.assertEqual(refresh.scenes("languages"), [row for row in refresh.scenes() if row["language"]])
        self.assertEqual([row["id"] for row in refresh.scenes("menu,ja-menu")], ["menu", "ja-menu"])

    def test_a_language_never_borrows_a_picture_of_another_one(self):
        with tempfile.TemporaryDirectory() as folder:
            runs = []
            for language in ("", "de"):
                run = Path(folder) / ("run" + language)
                (run / "shots").mkdir(parents=True)
                (run / "shots/receipt").write_text("light-history-before x\ndark-history-before x\n")
                result = dict(commit="d9b34e6", uncommitted=False, **(dict(language=language) if language else {}))
                (run / "result.json").write_text(json.dumps(result))
                runs.append(run)
            rows = {row["id"]: row for row in refresh.scenes("history,de-history,ja-history")}
            pictures = refresh.native_images(runs)
            self.assertEqual(len(pictures), 4)
            self.assertEqual(pictures[refresh.native_names(rows["history"])["dark"]][2], "run")
            self.assertEqual(pictures[refresh.native_names(rows["de-history"])["dark"]][2], "runde")
            self.assertEqual(refresh.screen_status(rows["de-history"], pictures), "pair")
            self.assertEqual(refresh.screen_status(rows["ja-history"], pictures), "waiting")

    def test_every_language_gets_a_job_of_its_own(self):
        rows = refresh.scenes("history,menu,de-history,de-menu,ja-menu")
        with contextlib.redirect_stdout(io.StringIO()) as printed:
            refresh.shoot(rows, Path("/nowhere"), 10, Path("/tree"), True)
        jobs = printed.getvalue().splitlines()
        self.assertEqual([(" --language de " in job, " --language ja " in job, job.count(":history:"), job.count(":media-menu:"))
                          for job in jobs], [(False, False, 2, 2), (True, False, 2, 2), (False, True, 0, 2)])
        self.assertNotIn("--language", jobs[0])

    def test_a_step_clicks_or_fills(self):
        self.assertEqual(refresh.design_step('[data-do="x"]'), ('[data-do="x"]', None))
        self.assertEqual(refresh.design_step('[data-bind="name"] := Row spacing'), ('[data-bind="name"]', "Row spacing"))

    def test_settings_pictures_show_the_whole_window(self):
        folder = refresh.WORK / "design"
        if not folder.is_dir():
            self.skipTest("No design pictures: run refresh.py design first")
        def size(name):
            data = (folder / (name + ".png")).read_bytes()
            return int.from_bytes(data[16:20], "big"), int.from_bytes(data[20:24], "big")
        width, height = size("light-general-0")
        # A tall sheet can reach past the window, so the picture may only be higher.
        cut = [row["id"] for row in refresh.scenes() if row["design"] and not row["language"] and row["native"].startswith("settings-")
               for tone in refresh.TONES
               if size(f"{tone}-{row['id']}")[0] != width or size(f"{tone}-{row['id']}")[1] < height]
        self.assertEqual(cut, [])


if __name__ == "__main__":
    unittest.main()
