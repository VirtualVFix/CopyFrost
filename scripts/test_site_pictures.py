# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later
"""python3 -B scripts/test_site_pictures.py tests the pictures of the web site, without the test Mac."""

import contextlib
import importlib.util
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("site_pictures", ROOT / "scripts/site_pictures.py")
pictures = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pictures)

HEAD = "# A comment\nname,scene,tones,paste,language\n"
GOOD = "one,history:before:n,both,on,\n"


def row(scene="history:before:n", tones="dark", paste="on", language=""):
    return dict(name=scene, scene=scene, tones=tones, paste=paste, language=language)


class SitePictureTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.work = Path(folder.name).resolve()
        self.asked, self.lost = [], set()

    def test_the_list(self):
        lines = [line for line in pictures.LIST.read_text("utf-8").splitlines() if line and not line.startswith("#")]
        self.assertEqual(len(pictures.rows()), len(lines) - 1)
        listed = self.work / "list.csv"
        with mock.patch.object(pictures, "LIST", listed):
            listed.write_text(HEAD + GOOD + GOOD.replace("one", "two"), "utf-8")
            self.assertEqual([found["name"] for found in pictures.rows(["two"])], ["two"])
            for text, names, message in (
                    (GOOD + GOOD, (), "repeats a name"),
                    (GOOD.replace(",on,", ",yes,"), (), "Wrong line.*one"),
                    (GOOD.replace("both", "all"), (), "Wrong line.*one"),
                    (GOOD.replace("before:n", "before"), (), "Wrong line.*one"),
                    (GOOD, ("one", "nothing"), "Not in site-pictures.csv: nothing$")):
                listed.write_text(HEAD + text, "utf-8")
                with self.subTest(text=text, names=names), self.assertRaisesRegex(SystemExit, message):
                    pictures.rows(names)

    def test_the_name_in_the_test_mac(self):
        self.assertEqual(pictures.taken("dark:history:tidy:n"), "dark-history-tidy")
        self.assertEqual(pictures.taken("dark:history:tidy:n:de"), "dark-history-tidy-de")

    def test_where_an_original_is(self):
        for paste, language, folder in (("on", "", "paste-on"), ("off", "", "paste-off"), ("on", "de", "paste-on-de"), ("off", "ja", "paste-off-ja")):
            path = pictures.original(self.work, row(paste=paste, language=language), "light")
            self.assertEqual(path, self.work / folder / "light-history-before.png")

    def test_adding_commits_keeps_the_older_ones(self):
        self.assertEqual(pictures.commits(self.work), {})
        pictures.commits(self.work, {"a.png": "111"})
        pictures.commits(self.work, {"b.png": "222"})
        self.assertEqual(pictures.commits(self.work), {"a.png": "111", "b.png": "222"})

    def run_guest(self, command, **_):
        """Stands in for guest_check.py shots. Each picture holds the scene it was asked for."""
        out = Path(command[command.index("--out") + 1])
        scenes = [word for word in command[command.index("--out") + 2:] if word != "--paste"]
        self.asked.append((scenes, "--paste" in command))
        (out / "shots").mkdir(parents=True)
        receipt = []
        for scene in set(scenes) - self.lost:
            parts = scene.split(":")
            name = "-".join(parts[:3] + parts[4:])
            (out / "shots" / (name + ".png")).write_text(scene)
            receipt.append(name + " 1 2 3\n")
        (out / "shots/receipt").write_text("".join(receipt))
        return mock.Mock(stderr="")

    def shoot(self, wanted):
        with mock.patch.object(pictures.subprocess, "run", self.run_guest), \
                mock.patch.object(pictures, "stamp", return_value="abc123"), contextlib.redirect_stdout(io.StringIO()):
            pictures.shoot(self.work, wanted)

    def test_shoot_takes_only_what_is_missing(self):
        wanted = [row(tones="both"), row(paste="off"), row("history:tidy:n", language="de")]
        (self.work / "paste-on").mkdir()
        (self.work / "paste-on/light-history-before.png").write_text("old")
        self.shoot(wanted)
        self.assertEqual(self.asked, [(["dark:history:before:n", "dark:history:tidy:n:de"], True), (["dark:history:before:n"], False)])
        new = {"paste-on/dark-history-before.png": "dark:history:before:n",
               "paste-on-de/dark-history-tidy.png": "dark:history:tidy:n:de",
               "paste-off/dark-history-before.png": "dark:history:before:n"}
        self.assertEqual({name: (self.work / name).read_text() for name in new}, new)
        self.assertEqual((self.work / "paste-on/light-history-before.png").read_text(), "old")
        self.assertEqual(json.loads((self.work / "taken.json").read_text()), dict.fromkeys(new, "abc123"))
        self.asked.clear()
        self.shoot(wanted)
        self.assertEqual(self.asked, [])

    def test_shoot_names_a_picture_that_never_comes(self):
        self.lost = {"dark:history:gone:n"}
        with self.assertRaisesRegex(SystemExit, "^No picture for: dark:history:gone:n$"):
            self.shoot([row("history:gone:n"), row()])
        self.assertTrue((self.work / "paste-on/dark-history-before.png").is_file())
        self.assertEqual(list(pictures.commits(self.work)), ["paste-on/dark-history-before.png"])


if __name__ == "__main__":
    unittest.main()
