#!/usr/bin/env python3
# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Tests for check_commits.py. Every key, name and address here is made up."""

import base64
import json
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import unittest
import zlib

HERE = Path(__file__).resolve().parent
KEY = "ghp_" + "a1B2c3D4e5F6" * 3
# Stands in for the Keychain, so the tests never touch the real one.
SECURITY = """#!/usr/bin/python3 -I
import os, shlex, sys
store = os.environ["HOME"] + "/keychain"
if sys.argv[1] == "-i":
    open(store, "w").write(shlex.split(sys.stdin.read())[-1])
elif os.path.exists(store):
    print(open(store).read())
else:
    sys.exit(44)
"""
TRAILER = "Co-Authored-By: Claude Opus <noreply@anthropic.com>"  # private-data: ok


class CheckTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        base = Path(folder.name).resolve()
        # A home folder of its own, so nothing on the real Mac can change a result.
        self.home, self.root = base / "Users" / "ann.lee", base / "project"
        self.home.mkdir(parents=True)
        tools = base / "tools"
        tools.mkdir()
        (tools / "security").write_text(SECURITY)
        (tools / "security").chmod(0o755)
        self.env = {"PATH": "%s:%s" % (tools, os.environ["PATH"]), "HOME": str(self.home), "TZ": "UTC", "GIT_CONFIG_NOSYSTEM": "1"}
        self.git("config", "--global", "init.defaultBranch", "dev", cwd=base)
        self.git("config", "--global", "user.name", "Ann Private Lee", cwd=base)
        self.git("init", "-q", str(self.root), cwd=base)
        self.git("config", "user.name", "Heron")
        self.git("config", "user.email", "123+Heron@users.noreply.github.com")
        (self.root / "scripts").mkdir()
        for name in ("check_commits.py", "branch-files.json"):
            shutil.copy(HERE / name, self.root / "scripts" / name)
        shutil.copy(HERE.parent / "LICENSE", self.root / "LICENSE")
        self.git("add", "-A")
        self.git("commit", "-qm", "Start")
        self.check("install")
        self.assertIn("1 private words and 1 paths", self.check("private", data="grey otter\n\ndocs/plan/secret/\n"))

    def run_in(self, *command, ok=True, cwd=None, data=None, **env):
        done = subprocess.run(command, cwd=cwd or self.root, env={**self.env, **env}, input=data, text=True,
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        if ok is not None:
            self.assertEqual(done.returncode == 0, ok, done.stdout)
        return done.stdout.strip()

    def git(self, *arguments, **options):
        return self.run_in("git", *arguments, **options)

    def check(self, *arguments, **options):
        return self.run_in(sys.executable, "-I", "scripts/check_commits.py", *arguments, **options)

    def write(self, path, text):
        file = self.root / path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_bytes(text if isinstance(text, bytes) else text.encode())
        self.git("add", "-f", path)

    def commit(self, path, text, *options, message="Change", **more):
        self.write(path, text)
        return self.git("commit", "-m", message, *options, **more)

    def stopped(self, reason, path, text, **more):
        """The commit stops with the reason, with --no-verify too, and never shows the value."""
        before = self.git("rev-parse", "dev")
        for options in ((), ("--no-verify",)):
            shown = self.commit(path, text, *options, ok=False, **more)
            self.assertIn(reason, shown)
            self.assertEqual(self.git("rev-parse", "dev"), before)
        self.git("reset", "-q", "--hard")
        return shown

    def test_a_clean_commit_passes(self):
        self.commit("TODO.md", "Write to ann@example.com, see https://github.com/Heron/app\n")
        self.assertEqual(self.git("rev-list", "--count", "dev"), "2")
        self.assertIn("2 commits are clean", self.check("branch", "dev", "dev"))

    def test_the_script_names_nobody(self):
        """The check must pass its own rules on the Mac of the owner, with the words listed there."""
        self.commit("scripts/copy.py", (HERE / "check_commits.py").read_text())

    def test_keys_and_addresses_stop(self):
        self.assertNotIn(KEY, self.stopped("GitHub token", "TODO.md", f"token {KEY}\n"))
        self.assertNotIn("ann@", self.stopped("email address", "TODO.md", "ann@lee-family.org\n"))  # private-data: ok
        self.stopped("private key", "TODO.md", "-----BEGIN RSA " + "PRIVATE KEY-----\n")
        self.stopped("file that usually holds secrets", "scripts/.env", "A=1\n")

    def test_a_file_packed_into_one_line(self):
        filler = "\\n".join("line %d" % number for number in range(900))
        self.commit("docs/ui/a.js", '"%s"\n' % filler)
        self.stopped("private word", "docs/ui/a.js", '"%s\\ngrey otter\\n%s"\n' % (filler, filler))
        self.stopped("private key", "docs/ui/a.js", '"%s\\n-----BEGIN %s KEY-----\\n%s"\n' % (filler, "PRIVATE", "Ab1/" * 10))

    def test_a_made_up_value_passes_but_a_private_one_never(self):
        self.commit("TODO.md", f"{KEY} private-data: ok\n")
        self.stopped("private word", "TODO.md", "grey otter private-data: ok\n")
        self.stopped("home path", "Makefile", f"{self.home}/x private-data: ok\n")

    def test_the_author_of_a_library_keeps_the_address(self):
        self.commit("NOTICE", "Copyright (c) Bo Li <bo@li-family.org> (https://li-family.org)\n")  # private-data: ok
        self.stopped("email address", "NOTICE", "Copyright (c) Bo Li\nbo@li-family.org\n")  # private-data: ok

    def test_names_come_from_the_mac_and_from_the_private_list(self):
        self.stopped("private word", "TODO.md", "ann_private-lee\n")
        self.stopped("private word", "TODO.md", "Grey-Otter\n")
        self.stopped("private word in the file name", "docs/plan/grey_otter.md", "x\n")
        self.commit("TODO.md", "greyotters and Heron are fine\n")

    def test_an_unreadable_keychain_stops_everything(self):
        (self.home / "keychain").unlink()
        self.write("TODO.md", "a\n")
        for options in ((), ("--no-verify",)):
            self.assertIn("can't be read", self.git("commit", "-m", "a", *options, ok=False))
        self.check("private", data="grey otter\n")
        self.git("commit", "-m", "a")

    def test_home_paths(self):
        self.commit("TODO.md", f"See {self.home}/notes.\n")
        self.assertEqual(self.git("show", "dev:TODO.md"), "See ~/notes.")
        self.assertEqual((self.root / "TODO.md").read_text(), "See ~/notes.\n")
        self.stopped("home path", "Makefile", f"{self.home}/notes\n")
        self.stopped("home path", "Makefile", re.sub("[^A-Za-z0-9]", "-", str(self.home)) + "\n")
        self.stopped("home path", "Makefile", "/Users/" + "somebody/x\n")

    def test_private_and_unlisted_paths(self):
        self.stopped("private file", "docs/plan/secret/a.md", "x\n")
        self.stopped("new path, not listed for dev", "research/a.md", "x\n")

    def test_licenses(self):
        self.stopped("not the GNU GPL version 3", "LICENSE", "Apache License\n")
        self.stopped("another license", "Makefile", "# SPDX-License-Identifier: " + "Apache-2.0\n")
        self.git("rm", "-q", "LICENSE")
        self.assertIn("no GNU GPL version 3 in LICENSE", self.git("commit", "-m", "Drop it", ok=False))

    def test_trailers(self):
        self.commit("TODO.md", "a\n", message=f"Fix {self.home}/x\n\nWhy.\n\n{TRAILER}\nClaude-Session: https://claude.ai/" + "code/x")
        self.assertEqual(self.git("log", "-1", "--format=%B"), "Fix ~/x\n\nWhy.")
        self.write("TODO.md", "b\n")
        self.assertIn("AI trailer", self.git("commit", "--no-verify", "-m", f"b\n\n{TRAILER}", ok=False))
        self.git("reset", "-q", "--hard")
        self.stopped("AI trailer", "TODO.md", TRAILER + "\n")
        self.stopped("AI trailer", "TODO.md", "see https://claude.ai/" + "code/session_1\n")

    def test_a_merged_branch_loses_its_tool_prefix(self):
        self.commit("TODO.md", "a\n", message="Merge branch 'claude/history' into claude/spec\n\nSee docs/claude/x.")
        self.assertIn("Merge branch 'history' into spec\n\nSee docs/claude/x.", self.git("log", "-1", "--format=%B"))
        self.write("TODO.md", "b\n")
        self.assertIn("name of a branch", self.git("commit", "--no-verify", "-m", "Merge branch 'codex/a'", ok=False))

    def test_messages(self):
        for text in ("Tell bo@li-family.org", "Ask the grey otter"):  # private-data: ok
            self.write("TODO.md", text[:2])
            for options in ((), ("--no-verify",)):
                self.assertIn("message", self.git("commit", "-m", text, *options, ok=False))
            self.git("reset", "-q", "--hard")

    def test_identity(self):
        self.stopped("without a GitHub noreply address", "TODO.md", "a\n", GIT_AUTHOR_EMAIL="ann@lee-family.org")  # private-data: ok
        self.stopped("not the GitHub login", "TODO.md", "a\n", GIT_AUTHOR_NAME="Ann Private Lee")
        self.assertIn("TZ=UTC", self.stopped("author time zone", "TODO.md", "a\n", TZ="Asia/Tokyo"))

    def test_every_way_to_move_a_branch(self):
        """A dirty commit from an older branch can't reach dev or main by any command."""
        self.git("checkout", "-q", "--orphan", "old")
        self.git("rm", "-rqf", ".")
        self.write("LICENSE", (HERE.parent / "LICENSE").read_bytes())
        self.write("TODO.md", "grey otter\n")
        # Without the script on its branch the early checks stay quiet, only the gate is left.
        self.git("commit", "-qm", "Old work")
        old = self.git("rev-parse", "HEAD")
        self.git("checkout", "-q", "dev")
        before = self.git("rev-parse", "dev")
        for command in (["merge", "--allow-unrelated-histories", "-X", "ours", "-m", "Merge", "old"],
                        ["merge", "--no-verify", "--allow-unrelated-histories", "-X", "ours", "-m", "Merge", "old"],
                        ["reset", "--hard", old], ["update-ref", "refs/heads/dev", old], ["update-ref", "refs/heads/Dev", old],
                        ["fetch", "-q", ".", "+old:refs/heads/main"], ["branch", "main", old],
                        ["push", "-q", ".", "+old:refs/heads/main"]):
            self.assertRegex(self.git(*command, ok=False), "Commit stopped|stays where it is|Nothing was pushed", command)
            self.git("merge", "--abort", ok=None)
            self.git("reset", "-q", "--hard", before)
            self.assertEqual(self.git("rev-parse", "dev"), before, command)
            self.assertEqual(self.git("branch", "--list", "main"), "", command)

    def test_a_renamed_branch_gets_no_further(self):
        """git asks no hook about a rename or a copy, so the next commit and the push have to stop."""
        remote = self.root.parent / "remote.git"
        self.git("init", "-q", "--bare", str(remote))
        self.git("checkout", "-qb", "claude/a")
        self.commit("TODO.md", "grey otter\n", "--no-verify")
        self.git("branch", "-D", "dev")
        self.git("branch", "-m", "claude/a", "dev")
        self.assertIn("private word", self.git("push", str(remote), "dev", ok=False))
        self.write("TODO.md", "clean\n")
        self.assertIn("dev stays where it is", self.git("commit", "-m", "Next", ok=False))

    def test_merges_and_rebases_of_clean_work_pass(self):
        self.git("checkout", "-qb", "claude/a")
        self.commit("TODO.md", "a\n")
        self.git("checkout", "-q", "dev")
        self.commit("NOTICE", "n\n")
        self.git("merge", "-q", "--no-edit", "claude/a")
        self.git("checkout", "-qb", "claude/b", "dev~1")
        self.commit("Makefile", "b:\n")
        self.git("rebase", "-q", "dev")
        self.git("checkout", "-q", "dev")
        self.git("merge", "-q", "claude/b")
        self.assertIn("clean", self.check("branch", "dev", "dev"))

    def test_a_deleted_value_stays_found(self):
        """Work on a side branch that adds a key and removes it again still has it in its history."""
        self.git("checkout", "-qb", "claude/a")
        self.commit("TODO.md", f"{KEY}\n", "--no-verify")
        self.commit("TODO.md", "clean\n")
        self.git("checkout", "-q", "dev")
        self.assertIn("GitHub token", self.git("merge", "claude/a", ok=False))

    def test_pushes(self):
        remote = self.root.parent / "remote.git"
        self.git("init", "-q", "--bare", str(remote))
        self.git("remote", "add", "origin", str(remote))
        self.git("push", "-q", "origin", "dev")
        self.git("checkout", "-qb", "claude/a")
        self.assertIn("only dev, main", self.git("push", "origin", "claude/a", ok=False))
        self.assertIn("only dev, main", self.git("push", "origin", "--all", ok=False))
        self.commit("TODO.md", "grey otter\n", "--no-verify")
        self.assertIn("private word", self.git("push", "origin", "claude/a:dev", ok=False))
        self.git("tag", "-am", "One", "v1.0", "dev")
        self.assertIn("plain tags", self.git("push", "origin", "v1.0", ok=False))

    def test_main_takes_no_development_files_or_details(self):
        self.git("checkout", "-q", "--orphan", "main")
        self.assertIn("not listed for main", self.git("commit", "-m", "One", ok=False))
        self.git("rm", "-rqf", "--cached", "scripts")
        self.commit("Sources/A.swift", "let a = 1\n")
        for text in ("#if DEBUG\n#endif\n", "#if canImport(AppKit) && COPYFROST_LOGS\n#endif\n", "// see CLAUDE.md\n", "// Fable review\n"):
            self.write("Sources/A.swift", text)
            self.assertIn("development detail", self.git("commit", "-m", "Two", ok=False))
        self.commit("Sources/A.swift", 'let apps = ["claude", "chatgpt"]\n')

    def test_the_web_site_has_its_own_list_and_named_fonts(self):
        names = json.loads((self.root / "scripts/branch-files.json").read_text())
        names["site"].append("fonts/ice.woff2")
        self.commit("scripts/branch-files.json", json.dumps(names))
        self.git("checkout", "-q", "--orphan", "site")
        self.assertIn("not listed for site", self.git("commit", "-m", "One", ok=False))
        self.git("rm", "-rqf", "--cached", "scripts")
        self.commit("index.html", "<p>Hello</p>\n")
        for path, text, reason in (("Sources/A.swift", "let a = 1\n", "not listed for site"), ("index.html", "grey otter\n", "private word"),
                                   ("index.html", "<!-- see CLAUDE.md -->\n", "development detail"),
                                   ("media/a.woff2", b"wOF2\0\1", "can't be checked"), ("fonts/ice.woff2", b"PK\3\4\0", "can't be checked")):
            self.write(path, text)
            self.assertIn(reason, self.git("commit", "-m", "Two", ok=False))
            self.git("reset", "-q", "--hard")
        self.commit("fonts/ice.woff2", b"wOF2\0\1")
        self.assertIn("2 commits are clean", self.check_from_dev("branch", "site", "site"))
        remote = self.root.parent / "remote.git"
        self.git("init", "-q", "--bare", str(remote))
        self.git("push", "-q", str(remote), "site")

    def check_from_dev(self, *arguments):
        self.git("checkout", "-qf", "dev")
        return self.check(*arguments)

    def test_pictures(self):
        def png(note):
            def chunk(kind, data):
                return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
            return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", b"\0" * 13) + chunk(b"zTXt", b"Note\0\0" + zlib.compress(note)) + chunk(b"IEND", b"")
        clean, dirty = png(b"nothing to see"), png(b"made by the grey otter")
        self.commit("docs/ui/a.png", clean)
        self.stopped("private word", "docs/ui/a.png", dirty)
        self.stopped("private word in a picture", "docs/ui/a.html",
                     b'<img src="data:image/png;base64,' + base64.b64encode(dirty) + b'">\n')

    def findings(self, lines, before=""):
        """What the script says about single lines, without a commit for each."""
        code = ("import importlib.util as u, json, sys; s = u.spec_from_file_location('c', sys.argv[1]); c = u.module_from_spec(s); "
                "s.loader.exec_module(c); %s\nprint(json.dumps([c.problems(line) for line in json.load(sys.stdin)]))" % before)
        return json.loads(self.run_in(sys.executable, "-B", "-c", code, str(HERE / "check_commits.py"), data=json.dumps(lines)))

    def all_get(self, name, lines, **more):
        for line, found in zip(lines, self.findings(lines, **more)):
            self.assertIn(name, found, line)

    def all_pass(self, lines, **more):
        for line, found in zip(lines, self.findings(lines, **more)):
            self.assertEqual(found, [], line)

    def test_the_time_zone_of_the_mac(self):
        zone = "c.zone = lambda: ('Europe/Lisbon', ['+0100', '+0700'], ['WEST'])"
        self.all_get("time zone", ["at 2026-01-02T03:04:05+01:00", "03:04:05 +0700", "3:04 PM WEST", "1790000000 +0100"], before=zone)
        self.all_pass(["at 03:04 +0200", "the WEST side", "+0100", "2026-01-02T03:04:05Z"], before=zone)

    def test_values_after_an_escaped_break(self):
        self.all_get("GitHub token", ['"a\\n%s"' % KEY, '"a\\t%s"' % KEY])
        self.all_get("private word", ['"a\\ngrey otter"'])
        self.all_get("email address", ['"a\\nann@' + 'lee-family.org"'])

    def test_every_form_of_a_private_key(self):
        head, body = "-----BEGIN %s KEY-----", "Ab1/" * 10
        self.all_get("private key", [head % "PRIVATE", "key: |  " + head % "OPENSSH PRIVATE", '"' + head % "EC PRIVATE" + "\\n" + body,
                                     head % "PRIVATE" + " " + body, "b3BlbnNzaC1rZXkt" + "djEAAAAABG5vbmUAAAAEbm9uZQAAAAAAAAAB"])

    def test_ai_marks(self):
        self.all_get("AI trailer", ["Made with " + "Cursor", "Generated with " + "[Claude Code](x)",
                                    "Co-Authored-By: " + "claude[bot] <a@users.noreply.github.com>",
                                    "Co-authored-by: " + "GPT-5 <a@users.noreply.github.com>",
                                    "https://chatgpt.com/" + "share/1 private-data: ok", "Codex-" + "Session: 1", "Assisted-by: " + "Fable",
                                    "Written by " + "Claude"])
        self.all_pass(["Paste text generated by Codex into the panel", "The text cursor is made with care", "Icons for Claude and ChatGPT"])

    def test_license_tags(self):
        tag = "// SPDX-License-Identifier: "
        self.all_get("another license", [tag + "GPL-3.0-or-later OR " + "Apache-2.0", tag + "(MIT AND " + "GPL-3.0-only)",
                                         tag + "MIT" + " private-data: ok"])
        self.all_pass([tag + "GPL-3.0-or-later", tag + "(GPL-3.0-only)"])
        for text in ("Licensed under " + "the Apache License, Version 2.0", "Permission is hereby " + "granted, free of charge"):
            self.stopped("another license", "Sources/A.swift", "// %s\nlet a = 1\n" % text)
        self.commit("Sources/CREDITS.txt", "Permission is hereby " + "granted, free of charge\n")
        self.stopped("not the GNU GPL version 3", "Sources/Tool/LICENSE.md", "Do what you want\n")
        self.commit("LICENSE-APPSTORE.md", "The App Store version is under the terms of Apple.\n")

    def test_other_ways_to_write_a_word_or_a_team(self):
        self.all_get("private word", ["grey%20otter", "?q=grey+otter", "grey&nbsp;otter", "grey/otter", "**grey** otter"])
        self.all_get("Apple team ID", ["DEVELOPMENT_TEAM[sdk=macosx*] = A1B2" + "C3D4E5", "TeamIdentifier=A1B2" + "C3D4E5",
                                       "Developer ID Application: Somebody (A1B2" + "C3D4E5)"])

    def test_names_of_secret_files(self):
        for name in (".envrc", "prod.env", ".npmrc", "id_rsa.bak", "secrets.json", "history.db", "a.sqlite-wal", ".DS_Store",
                     "xcuserdata/a/b.plist"):
            self.write("scripts/" + name, "x\n")
        shown = self.git("commit", "-m", "Change", ok=False)
        self.assertEqual(shown.count("file that usually holds secrets"), 9, shown)

    def test_harmless_lines_pass(self):
        self.all_pass(["/Users/" + "alice/x private-data: ok", "https://site.example/home/page", "icon@2x.gif", "/Users/" + "you/x",
                       "privateKey = SecureEnclaveKeyFactory2026()", "password: String", "git@github.com:Heron/app.git"])

    def test_the_list_of_private_words(self):
        self.assertIn("line 2", self.check("private", data="grey otter\nab\n", ok=False))
        self.assertIn("too long", self.check("private", data="".join("word number %d\n" % n for n in range(400)), ok=False))
        self.stopped("private word", "TODO.md", "grey otter\n")
        shown = self.check("private", data="github.com/otter-inc\n./docs/ui/deal\n/docs/plan/late.md\n")
        self.assertIn("1 private words and 2 paths", shown)
        self.assertNotIn("otter", shown)
        self.stopped("private word", "TODO.md", "see https://github.com/otter-inc\n")
        self.stopped("private file", "docs/ui/deal/a.md", "x\n")
        self.stopped("private file", "docs/plan/late.md", "x\n")
        self.commit("docs/ui/dealer.md", "x\n")

    def test_no_variable_turns_the_check_off(self):
        for name in ("CI", "GITHUB_ACTIONS"):
            self.stopped("private word", "TODO.md", "ann_private-lee\n", **{name: "1"})

    def test_a_push_checks_again_after_a_new_private_word(self):
        remote = self.root.parent / "remote.git"
        self.git("init", "-q", "--bare", str(remote))
        self.commit("TODO.md", "blue heron\n")
        self.check("private", data="blue heron\n")
        self.assertIn("private word", self.git("push", str(remote), "dev", ok=False))
        self.assertEqual(self.git("--git-dir", str(remote), "branch"), "")

    def test_a_replaced_commit_hides_nothing(self):
        remote = self.root.parent / "remote.git"
        self.git("init", "-q", "--bare", str(remote))
        clean = self.git("rev-parse", "dev")
        self.git("checkout", "-qb", "claude/a")
        self.commit("TODO.md", "grey otter\n", "--no-verify")
        self.git("replace", "claude/a", clean)
        self.assertIn("private word", self.git("push", str(remote), "claude/a:dev", ok=False))
        self.git("checkout", "-q", "--detach")
        self.assertIn("private word", self.git("update-ref", "refs/heads/dev", "claude/a", ok=False))

    def test_a_merged_tag_brings_no_author(self):
        self.git("checkout", "-qb", "claude/a")
        self.commit("TODO.md", "a\n")
        key = str(self.home / "signing")
        self.run_in("ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-f", key)
        self.git("-c", "gpg.format=ssh", "-c", "user.signingkey=" + key, "tag", "-sm", "One", "one",
                 GIT_COMMITTER_EMAIL="ann@lee-family.org")  # private-data: ok
        self.git("checkout", "-q", "dev")
        self.assertIn("signed tag", self.git("merge", "--no-ff", "-m", "Merge", "one", ok=False))
        self.git("merge", "--abort", ok=None)
        self.git("reset", "-q", "--hard")
        self.git("merge", "--no-ff", "-m", "Merge", "one^{commit}")

    def test_names_of_tags(self):
        remote = self.root.parent / "remote.git"
        self.git("init", "-q", "--bare", str(remote))
        for name in ("v1-grey-otter", "v", "version1"):
            self.git("tag", name, "dev")
            self.assertIn("plain tags", self.git("push", str(remote), name, ok=False))

    def test_more_identities(self):
        self.stopped("without a GitHub noreply address", "TODO.md", "a\n", GIT_COMMITTER_NAME="Ann Lee", GIT_COMMITTER_EMAIL="noreply@github.com")
        self.stopped("AI tool", "TODO.md", "a\n", GIT_AUTHOR_NAME="Claude", GIT_AUTHOR_EMAIL="1+Claude@users.noreply.github.com")
        self.stopped("private word in the author", "TODO.md", "a\n", GIT_AUTHOR_NAME="Grey-Otter",
                     GIT_AUTHOR_EMAIL="1+Grey-Otter@users.noreply.github.com")

    def test_a_commit_that_shows_the_change_in_the_editor(self):
        self.write("TODO.md", "/Users/" + "alice private-data: ok\n")
        self.git("commit", "-v", "-m", "Add a sample", "-e", GIT_EDITOR="true")
        self.assertEqual(self.git("log", "-1", "--format=%B"), "Add a sample")

    def test_files_that_nobody_can_read(self):
        self.stopped("can't be checked", "docs/ui/a.zip", b"PK\3\4\0\0\0\0")

        def jpeg(kind, note):
            return b"\xff\xd8\xff" + bytes([kind]) + struct.pack(">H", len(note) + 2) + note + b"\xff\xda\0\0\xff\xd9"
        gps = b"Exif\0\0MM\0*\0\0\0\x08" + struct.pack(">HHHII", 1, 0x8825, 4, 1, 26) + b"\0" * 8
        self.commit("docs/ui/a.jpg", jpeg(0xFE, b"nothing to see\0"))
        self.stopped("email address", "docs/ui/a.jpg", jpeg(0xFE, b"by ann@" + b"lee-family.org\0"))
        self.stopped("private word", "docs/ui/a.jpg", jpeg(0xE1, "grey otter".encode("utf-16-le")))
        self.stopped("place where a picture was taken", "docs/ui/a.jpg", jpeg(0xE1, gps))

    def test_older_branches_are_left_alone(self):
        self.git("checkout", "-q", "--orphan", "older")
        self.git("rm", "-rqf", ".")
        self.commit("anything.txt", "grey otter\n", TZ="Asia/Tokyo")

    def test_install_keeps_a_foreign_hook(self):
        hook = self.root / ".git" / "hooks" / "pre-commit"
        hook.write_text("#!/bin/sh\n")
        self.assertIn("is not ours", self.check("install", ok=False))
        self.assertEqual(hook.read_text(), "#!/bin/sh\n")


if __name__ == "__main__":
    unittest.main()
