# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later
"""python3 -B scripts/test_docs.py checks links and format of the documents on dev.

The pages of the release branch are checked in test_build_main.py, where they have their final place.
"""

import json
import os
from pathlib import Path
import re
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]
# Pages that are made on this Mac and never committed.
LOCAL = re.compile(r"docs/ui/(?:activities|compare)[\w-]*\.html")
# docs/archive keeps old documents as they were. The readme of the branch site is written for its place there.
SKIPPED = ("docs/archive/", "docs/release/", "website/page/README.template.md")


def git(*args):
    return subprocess.run(["git", "-C", str(ROOT), *args], stdout=subprocess.PIPE, check=True, text=True).stdout


def prose(text):
    """The text without code, where a link or a mark is only an example."""
    return re.sub(r"`[^`\n]*`", "", re.sub(r"^```.*?^```", "", text, flags=re.M | re.S))


class DocumentTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        # New files count, deleted ones don't.
        listed = git("ls-files", "--cached", "--others", "--exclude-standard").splitlines()
        cls.files = {path for path in listed if (ROOT / path).is_file()}
        cls.folders = {os.path.dirname(path) for path in cls.files}
        cls.folders |= {str(parent) for folder in cls.folders for parent in Path(folder).parents}
        cls.pages = {path: prose((ROOT / path).read_text(encoding="utf-8"))
                     for path in sorted(cls.files) if path.endswith(".md") and not path.startswith(SKIPPED)}

    def test_every_link_leads_somewhere(self):
        dead = []
        for path, text in self.pages.items():
            links = re.findall(r"\]\((?!https?:|mailto:|#)([^)\s]+)", text)
            links += re.findall(r"\b(?:src|srcset|href)=\"(?!https?:|#)([^\"]+)", text)
            for link in links:
                target = os.path.normpath(os.path.join(os.path.dirname(path), re.split("[#?]", link)[0]))
                if target not in self.files and target not in self.folders and not LOCAL.fullmatch(target):
                    dead.append("%s links to %s" % (path, link))
        self.assertEqual(dead, [])

    def test_links_between_the_branches_lead_somewhere(self):
        main = json.loads((ROOT / "scripts/branch-files.json").read_text())["main"]
        shipped = {path.removeprefix("docs/release/") for path in self.files
                   if path.startswith("docs/release/") or any(path == rule or path.startswith(rule) for rule in main)}
        dead = []
        for path in self.files:
            if path.endswith(".md") and not path.startswith("docs/archive/"):
                for branch, target in re.findall(r"github\.com/VirtualVFix/CopyFrost/(?:blob|tree)/(dev|main)/([\w./-]*[\w-])",
                                                 (ROOT / path).read_text(encoding="utf-8")):
                    known = self.files | self.folders if branch == "dev" else shipped
                    if target not in known:
                        dead.append("%s links to %s on %s" % (path, target, branch))
        self.assertEqual(dead, [])

    def test_no_marks_of_a_notes_app(self):
        found = ["%s: %s" % (path, match[0]) for path, text in self.pages.items()
                 for match in re.finditer(r"\[\[[a-z0-9-]+\]\]|^#[a-z]+/[a-z-]+.*$|^\*(?:Generated|Prompt): .*$", text, re.M)]
        self.assertEqual(found, [])

    def test_related_pages_stand_on_lines_of_their_own(self):
        """GitHub joins the lines of a quote unless a line ends in two spaces."""
        joined = []
        for path in sorted(self.files):
            if path.endswith(".md") and not path.startswith("docs/archive/"):
                text = prose((ROOT / path).read_text(encoding="utf-8"))
                joined += ["%s: %s" % (path, line) for line in re.findall(r"^(> .*(?<!  ))\n(?=> \[)", text, re.M)]
        self.assertEqual(joined, [])

    def test_the_index_names_every_guide(self):
        index = self.pages["docs/README.md"] + self.pages["docs/components/README.md"]
        for path in ("docs/features-copyfrost.md", "docs/engineering/code-structure.md", "docs/engineering/ai-workflow.md",
                     *(path for path in self.pages if path.startswith("docs/components/") and not path.endswith("README.md"))):
            self.assertIn(os.path.basename(path), index, path)

    def test_the_workflow_page_names_every_agent_and_skill(self):
        text = (ROOT / "docs/engineering/ai-workflow.md").read_text(encoding="utf-8")
        for path in self.files:
            name = re.fullmatch(r"\.claude/(?:agents/([\w-]+)\.md|skills/([\w-]+)/SKILL\.md)", path)
            if name:
                self.assertIn("`%s`" % (name[1] or name[2]), text)

    def test_every_agent_has_a_model_and_a_codex_twin(self):
        claude = {Path(path).stem for path in self.files if path.startswith(".claude/agents/")}
        codex = {Path(path).stem for path in self.files if path.startswith(".codex/agents/")}
        self.assertEqual(claude, codex)
        delivery = (ROOT / "docs/engineering/copyfrost-delivery.md").read_text(encoding="utf-8")
        self.assertEqual([name for name in sorted(claude) if not re.search(r"^\|.*`%s`.*\|$" % name, delivery, re.M)], [])

    def test_the_feature_page_names_every_flag(self):
        text = (ROOT / "docs/features-copyfrost.md").read_text(encoding="utf-8")
        defaults = dict(re.findall(r"^(COPYFROST_[A-Z_]+)=(\w*)$", (ROOT / ".env.example").read_text(), re.M))
        shown = dict(re.findall(r"^\| `(COPYFROST_[A-Z_]+)` \|[^|]*\| (Yes|No|Never) \|$", text, re.M))
        self.assertEqual(set(shown), set(defaults))
        self.assertEqual({flag for flag, value in shown.items() if value == "Yes"},
                         {flag for flag, value in defaults.items() if value == "1"})

    def test_there_is_no_contributing_guide(self):
        self.assertEqual([path for path in self.files if "contributing" in path.lower()], [])
        self.assertIn("docs/release/", json.loads((ROOT / "scripts/branch-files.json").read_text())["dev"])


if __name__ == "__main__":
    unittest.main()
