# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later
"""python3 -B scripts/test_build_main.py checks how the release branch is made."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import textwrap
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import build_main


def swift(text, on=()):
    return build_main.strip_swift(textwrap.dedent(text), on)


class ConditionTests(unittest.TestCase):
    def test_flags_are_off_and_other_conditions_stay(self):
        for text, want in {
            "DEBUG": False, "!DEBUG": True, "COPYFROST_LOGS": False, "DEBUG || COPYFROST_LOGS": False,
            "canImport(AppKit)": "canImport(AppKit)", "canImport(AppKit) && DEBUG": False,
            "canImport(AppKit) && !DEBUG": "canImport(AppKit)", "canImport(AppKit) || DEBUG": "canImport(AppKit)",
            "(DEBUG || os(macOS)) && canImport(AppKit)": "os(macOS) && canImport(AppKit)",
            "!(DEBUG && COPYFROST_CODE_TOOLS)": True,
            "(os(macOS) || os(iOS)) && canImport(AppKit)": "(os(macOS) || os(iOS)) && canImport(AppKit)",
        }.items():
            self.assertEqual(build_main.simplify(text), want, text)

    def test_a_shipped_feature_is_on(self):
        self.assertIs(build_main.simplify("COPYFROST_LOGS", {"COPYFROST_LOGS"}), True)
        self.assertIs(build_main.simplify("DEBUG && COPYFROST_LOGS", {"COPYFROST_LOGS"}), False)

    def test_an_unreadable_condition_stops_the_build(self):
        with self.assertRaises(ValueError):
            build_main.simplify("DEBUG == 1")


class SwiftTests(unittest.TestCase):
    def test_the_release_side_stays(self):
        self.assertEqual(swift("""\
            let a = 1
            #if DEBUG
            let b = 2
            #else
            let b = 3
            #endif
            """), "let a = 1\nlet b = 3\n")

    def test_debug_code_goes_with_its_comment_and_one_blank_line(self):
        self.assertEqual(swift("""\
            let a = 1

            // Only for developers.
            #if DEBUG
            let b = 2
            #endif

            let c = 3
            """), "let a = 1\n\nlet c = 3\n")

    def test_nested_and_chained_conditions(self):
        self.assertEqual(swift("""\
            #if canImport(AppKit)
            #if COPYFROST_LOGS
            logs()
            #elseif os(macOS)
            plain()
            #else
            none()
            #endif
            #endif
            """), "#if canImport(AppKit)\n#if os(macOS)\nplain()\n#else\nnone()\n#endif\n#endif\n")

    def test_a_shipped_feature_keeps_its_code_without_the_condition(self):
        self.assertEqual(swift("#if COPYFROST_LOGS\nlogs()\n#endif\n", {"COPYFROST_LOGS"}), "logs()\n")

    def test_broken_conditions_stop_the_build(self):
        for text in ("#if DEBUG\nlet a = 1\n", "let a = 1\n#endif\n"):
            with self.assertRaises(ValueError):
                build_main.strip_swift(text)

    def test_a_file_with_nothing_left_is_dropped(self):
        text = "// Copyright\n\nimport XCTest\n@testable import CopyFrostCore\n\n#if DEBUG\nlet a = 1\n#endif\n"
        self.assertIsNone(build_main.release_text("Sources/A.swift", text))
        self.assertIsNone(build_main.release_text("Tests/A.swift", "// Copyright\n// dev only >>>\nlet a = 1\n// <<< dev only\n"))


class MarkTests(unittest.TestCase):
    def test_marked_parts(self):
        self.assertEqual(build_main.release_text("Makefile", textwrap.dedent("""\
            # dev only >>>
            FLAGS := 1
            # <<< dev only
            # main only: TOOL := xcodebuild
            app:
            \tbuild
            \t$(SHOW) # dev only
            """)), "# main only: TOOL := xcodebuild\napp:\n\tbuild\n".replace("# main only: ", ""))
        self.assertEqual(build_main.release_text("README.md", "A\n\n<!-- dev only >>> -->\nB\n\n<!-- <<< dev only -->\n<!-- main only: C -->\n"),
                         "A\n\nC\n")

    def test_a_mark_without_its_partner_stops_the_build(self):
        for text in ("# dev only >>>\nA\n", "A\n# <<< dev only\n"):
            with self.assertRaises(ValueError):
                build_main.release_text("Makefile", text)


class RepositoryTests(unittest.TestCase):
    """The real files. This needs no Swift compiler."""

    def test_the_release_files_hold_no_development_code_or_dead_links(self):
        with tempfile.TemporaryDirectory() as folder:
            index = {**os.environ, "GIT_INDEX_FILE": folder + "/index", "TZ": "UTC"}
            def git(*args):
                return subprocess.run(["git", "-C", str(ROOT), *args], env=index, stdout=subprocess.PIPE, check=True, text=True).stdout.strip()
            git("read-tree", "HEAD")
            git("add", "-A")
            files = {path: data for path, _, data in build_main.release_files(git("write-tree"))}
        self.assertIn("Sources/CopyFrostApp/AppDelegate.swift", files)
        for path, data in files.items():
            if b"\0" in data[:8000] or path == "LICENSE":
                continue
            found = build_main.check_commits.DEVELOPMENT.search(data.decode())
            self.assertIsNone(found, "%s: %s" % (path, found and found[0]))
            if path.endswith(".md"):
                # An example of Markdown in code marks is not a link.
                text = build_main.re.sub(r"`[^`\n]+`", "", data.decode())
                links = build_main.re.findall(r"\]\((?!https?:|#)([^)#\s]+)", text)
                links += build_main.re.findall(r"\b(?:src|srcset|href)=\"(?!https?:|#)([^\"#]+)", text)
                for link in links:
                    target = os.path.normpath(os.path.join(os.path.dirname(path), link))
                    self.assertTrue(any(file == target or file.startswith(target + "/") for file in files), "%s links to %s" % (path, link))
        for path in ("Package.swift", "project.yml", "Makefile", ".env.example"):
            self.assertNotIn("COPYFROST_", files[path].decode(), path)
        listed = json.loads((ROOT / "scripts/branch-files.json").read_text())["main"]
        self.assertEqual([path for path in files if not build_main.check_commits.matches(path, listed)], [])
        self.assertEqual([path for path in files if path.startswith("docs/release/") or path == "CONTRIBUTING.md"], [])
        for path in ("README.md", "docs/tutorial.md", "docs/faq.md", "docs/building.md"):
            self.assertEqual(files[path], (ROOT / "docs/release" / path).read_bytes(), path)


class CommitTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.base = Path(folder.name)
        self.git("init", "-q", "-b", "dev")
        self.git("config", "user.name", "tester")
        self.git("config", "user.email", "tester@users.noreply.github.com")
        self.write("scripts/build_main.py", (ROOT / "scripts/build_main.py").read_text())
        self.write("scripts/check_commits.py", (ROOT / "scripts/check_commits.py").read_text())
        self.write("scripts/bump_version.py", (ROOT / "scripts/bump_version.py").read_text())
        self.write("scripts/branch-files.json", json.dumps({"dev": [""], "main": ["AGENTS.md", "README.md", "docs/guide.md", "Sources/"]}))
        self.write("README.md", "# For developers\n")
        self.write("docs/guide.md", "# Development guide\n")
        self.write("docs/release/README.md", "# For people who use the app\n")
        self.write("docs/release/docs/guide.md", "# User guide\n")
        self.write("docs/engineering/agents-main.md", "# Release\n")
        self.write("AGENTS.md", "# Development\n")
        self.write(".env.example", "COPYFROST_LOGS=1\nCOPYFROST_FEEDBACK=debug\n")
        for path in build_main.bump_version.PLISTS:
            self.write(path, "<plist><dict><key>CFBundleShortVersionString</key>"
                             "<string>1.2.0</string><key>CFBundleVersion</key><string>7</string></dict></plist>\n")
        self.write(build_main.bump_version.NOTES, '{"versions": {"1.2.0": {"features": ["New"], "fixes": []}}}\n')
        self.write("Sources/A.swift", "#if COPYFROST_LOGS\nlogs()\n#endif\n#if COPYFROST_FEEDBACK\nfeedback()\n#endif\n")
        self.save()

    def write(self, path, text):
        file = self.base / path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(text)

    def git(self, *args):
        done = subprocess.run(["git", "-C", str(self.base), *args], env={**os.environ, "TZ": "UTC"}, capture_output=True, text=True)
        self.assertEqual(done.returncode, 0, done.stderr)
        return done.stdout.strip()

    def save(self):
        self.git("add", "-A")
        self.git("commit", "-qm", "Change")

    def build(self, code=0):
        done = subprocess.run([sys.executable, "-B", str(self.base / "scripts/build_main.py"), "--commit"], cwd=self.base,
                              capture_output=True, text=True)
        self.assertEqual(done.returncode, code, done.stderr)
        return done.stdout + done.stderr

    def test_main_gets_one_commit_per_release_and_dev_stays(self):
        dev = self.git("rev-parse", "dev")
        self.assertIn("Version 1.2.0, build 7", self.build())
        self.assertEqual(self.git("log", "-1", "--format=%s", "main"), "Version 1.2.0")
        self.assertEqual(self.git("show", "main:AGENTS.md"), "# Release")
        self.assertEqual(self.git("show", "main:README.md"), "# For people who use the app")
        self.assertEqual(self.git("show", "main:docs/guide.md"), "# User guide")
        self.assertEqual(self.git("show", "main:Sources/A.swift"), "logs()")
        self.assertEqual(self.git("ls-tree", "-r", "--name-only", "main").splitlines(),
                         ["AGENTS.md", "README.md", "Sources/A.swift",
                          *sorted((*build_main.bump_version.PLISTS, build_main.bump_version.NOTES)), "docs/guide.md"])
        self.assertIn("already", self.build())
        self.write("Sources/B.swift", "let b = 1\n")
        self.save()
        self.build()
        self.assertEqual(self.git("rev-list", "--count", "main"), "2")
        self.assertEqual(self.git("log", "-1", "--format=%an %ae %ai", "main").split()[:2], ["tester", "tester@users.noreply.github.com"])
        self.assertTrue(self.git("log", "-1", "--format=%ai", "main").endswith("+0000"))
        self.assertEqual(self.git("rev-parse", "dev~1"), dev)
        self.assertEqual(self.git("status", "--porcelain"), "")

    def test_a_released_version_does_not_get_another_commit(self):
        self.build()
        self.git("tag", "v1.2.0", "main")
        self.assertIn("already", self.build())
        self.write("Sources/B.swift", "let b = 1\n")
        self.save()
        self.assertIn("v1.2.0 was already released", self.build(code=1))
        self.assertEqual(self.git("rev-list", "--count", "main"), "1")


if __name__ == "__main__":
    unittest.main()
