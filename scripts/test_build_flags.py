# SPDX-License-Identifier: GPL-3.0-or-later
"""Build flag regressions. Reads the tree and dry-runs make in temporary folders, builds nothing."""
import contextlib
import importlib.util
import io
import json
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
RELEASE = {"COPYFROST_" + name for name in
           ("NEW_FILTER", "NEW_TRANSFORM", "FEEDBACK", "BUG_REPORT", "FEATURE_REQUEST", "LOGS", "AUTO_PASTE")}
# In Release without a value too.
DEFAULT = {"COPYFROST_AUTO_PASTE"}
DEBUG_ONLY = {"COPYFROST_TELEMETRY", "COPYFROST_CODE_TOOLS"}
FLAGS = RELEASE | DEBUG_ONLY
LOGS = {"COPYFROST_LOGS"}

DEBUG_LINE = "Optional features in this Debug build"
RELEASE_LINE = "Optional features in this Release build"
WARNING = "WARNING: not the default Release build"
REPORT = re.compile(f"(?:({WARNING}): ([^.]*)\\. )?({DEBUG_LINE}|{RELEASE_LINE}): ([^\"'\n]*)")
TARGETS = ("app", "app-release", "app-signed", "archive")


def read(name):
    return (ROOT / name).read_text("utf-8")


def load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), ROOT / "scripts" / (name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def project_settings():
    block = re.search(r"(?ms)^settings:\n(.*?)(?=^[^\s#])", read("project.yml"))[1]
    scopes, scope = {"base": {}, "configs": {}, "Debug": {}, "Release": {}}, None
    for line in block.splitlines():
        if not line.strip() or line.strip().startswith("#"):
            continue
        header = re.fullmatch(r"\s+(base|configs|Debug|Release):\s*", line)
        setting = re.fullmatch(r"""\s+(\w+):\s*(?:"(.*)"|'(.*)'|([^#"']*?))\s*(?:#.*)?""", line)
        if header:
            scope = header[1]
        elif setting and scope:
            scopes[scope][setting[1]] = next(value for value in setting.groups()[1:] if value is not None)
        else:
            # A skipped line could hide a setting and let a wrong build pass.
            raise AssertionError("unread project.yml line: " + line)
    return scopes


def resolve(scopes, configuration, overrides):
    values = scopes["base"] | scopes[configuration] | overrides
    text = values.get("SWIFT_ACTIVE_COMPILATION_CONDITIONS", "")
    # The pattern allows no "$" inside, so it always takes the innermost reference first.
    while found := re.search(r"\$\((\w+)\)", text):
        text = text[:found.start()] + values.get(found[1], "") + text[found.end():]
    return text.split()


def assignments(flags, value):
    return "".join(f"{flag}={value}\n" for flag in sorted(flags))


class ListChecks(unittest.TestCase):
    def test_every_list_holds_the_same_names(self):
        literals = re.findall(r'\[\s*(?:"COPYFROST_\w+"\s*,?\s*)+\]', read("Package.swift"))
        makefile = read("Makefile").replace("\\\n", " ")
        scopes = project_settings()
        checker = load("check-build-flags")
        studio = json.loads(read("docs/ui/studio/build-flags.json")).values()
        rows = [line for line in read("docs/engineering/build-features.md").splitlines()
                if re.search(r"\|\s*`(?:DEBUG && )?COPYFROST_\w+`\s*\|", line)]

        def make_list(name):
            found = re.search(rf"(?m)^{name}\s*:=(.*)$", makefile)
            return set(found[1].split()) if found else None

        def included(scope):
            return {value for key, value in scopes[scope].items() if re.fullmatch(r"INCLUDE_\w+_1", key)}

        def table(forbidden):
            return {re.search(r"COPYFROST_\w+", row)[0] for row in rows if ("Forbidden" in row) == forbidden}

        manifest = [set(re.findall(r"COPYFROST_\w+", literal)) for literal in literals]
        self.assertEqual(len(manifest), 3)
        lists = {
            "Package.swift": [manifest[0] | manifest[1], manifest[2]],
            "project.yml": [included("base"), included("Debug")],
            "Makefile": [make_list("RELEASE_FEATURES"), make_list("DEBUG_FEATURES")],
            "check-build-flags.py": [set(checker.OPTIONAL + checker.DEFAULT), set(checker.DEBUG_ONLY)],
            "build-flags.json": [{item["condition"] for item in studio if item["release"] is release}
                                 for release in (True, False)],
            "build-features.md": [table(False), table(True)],
        }
        for source, found in lists.items():
            with self.subTest(source=source):
                self.assertEqual(found, [RELEASE, DEBUG_ONLY])
        self.assertEqual(set(checker.FEATURES), FLAGS)

        defaults = {
            "Package.swift": manifest[1],
            "project.yml": {value for key, value in scopes["base"].items() if re.fullmatch(r"INCLUDE_\w+_", key)},
            "Makefile": make_list("DEFAULT_FEATURES"),
            "check-build-flags.py": set(checker.DEFAULT),
            "build-flags.json": {item["condition"] for item in studio if item.get("releaseDefault", False)},
            "build-features.md": {re.search(r"COPYFROST_\w+", row)[0] for row in rows
                                  if row.split("|")[3].strip() == "Included"},
        }
        for source, found in defaults.items():
            with self.subTest(source=source, list="in Release by default"):
                self.assertEqual(found, DEFAULT)

    def test_source_conditions_use_known_flags(self):
        used = {}
        for folder in ("Sources", "Tests", "UITestHost", "UITests"):
            for path in (ROOT / folder).rglob("*.swift"):
                for line in re.findall(r"(?m)^\s*#(?:if|elseif)\b(.*)$", path.read_text("utf-8")):
                    for name in re.findall(r"COPYFROST_\w+", line):
                        used[name] = str(path.relative_to(ROOT))
        self.assertTrue(used, "no flag conditions found")
        self.assertEqual({name: path for name, path in used.items() if name not in FLAGS}, {})

    def test_env_example_sets_only_the_flags(self):
        self.assertFalse((ROOT / "env.example").exists(), "env.example was replaced")
        text = read(".env.example")
        assigned = re.findall(r"(?m)^[ \t]*(?:export[ \t]+)?(\w+)[ \t]*[:?+]?=(.*)$", text)
        self.assertEqual(sorted(name for name, _ in assigned), sorted(FLAGS))
        for name, value in assigned:
            with self.subTest(name=name):
                self.assertEqual(value.split("#")[0].strip(), "1" if name in DEFAULT else "debug")
        team_ids = set(re.findall(r"\b(?=[A-Z]*\d)[A-Z0-9]{10}\b", text))
        self.assertEqual(team_ids - {"ABCDE12345", "XXXXXXXXXX"}, set())
        self.assertRegex(text, r"(?m)^#\s*DEVELOPMENT_TEAM=")

    def test_project_yml_resolves_every_case(self):
        scopes = project_settings()
        cases = list(load("check-build-flags").cases())
        for name, configuration, environment, expected in cases:
            with self.subTest(case=name):
                debug = {"DEBUG"} if configuration == "debug" else set()
                found = resolve(scopes, configuration.capitalize(), environment)
                self.assertEqual(sorted(found), sorted(expected | debug))
        known = {name: rest for name, *rest in cases}
        for configuration, expected in (("release", set()), ("debug", FLAGS)):
            with self.subTest(case=configuration + "+debug-value"):
                self.assertEqual(known.get(configuration + "+debug-value"),
                                 [configuration, dict.fromkeys(FLAGS, "debug"), expected])


class MakeChecks(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.base = Path(temporary.name).resolve()
        shutil.copyfile(ROOT / "Makefile", self.base / "Makefile")

    def run_make(self, arguments, settings):
        """settings is the text of .env: None copies the example, empty means no file."""
        env_file = self.base / ".env"
        env_file.unlink(missing_ok=True)
        if settings is None:
            shutil.copyfile(ROOT / ".env.example", env_file)
        elif settings:
            env_file.write_text(settings)
        return subprocess.run(["/usr/bin/make", *arguments], cwd=self.base, capture_output=True, text=True,
                              env={"PATH": "/usr/bin:/bin", "HOME": str(self.base)}, timeout=60)

    def dry(self, *arguments, settings=None):
        done = self.run_make(["-n", *arguments], settings)
        self.assertEqual(done.returncode, 0, done.stderr)
        return done.stdout.replace("\\\n", " ")

    def report(self, output):
        self.assertEqual(len(REPORT.findall(output)), 1, output)
        found = REPORT.search(output.strip().splitlines()[-1])
        self.assertIsNotNone(found, "the report is not the last line:\n" + output)
        names = set(found[4].split())
        if names == {"none"}:
            names = set()
        self.assertLessEqual(names, FLAGS, output)
        if found[3] == RELEASE_LINE:
            changes = " ".join(part for part in (
                " ".join(["added", *self.ordered(names - DEFAULT)]) if names - DEFAULT else "",
                " ".join(["left out", *self.ordered(DEFAULT - names)]) if DEFAULT - names else "") if part)
            self.assertEqual(found[2] or "", changes)
        else:
            self.assertIsNone(found[1], output)
        return found[3], names

    def ordered(self, names):
        return [name for name in load("check-build-flags").FEATURES if name in names]

    def xcodebuild(self, output):
        lines = [line for line in output.splitlines() if re.match(r"\s*(?:\S*/)?xcodebuild\s", line)]
        self.assertEqual(len(lines), 1, output)
        return shlex.split(lines[0])

    def test_example_file_parses_for_every_target(self):
        for target in TARGETS:
            with self.subTest(target=target):
                expected = (DEBUG_LINE, FLAGS) if target == "app" else (RELEASE_LINE, DEFAULT)
                self.assertEqual(self.report(self.dry(target)), expected)
        with self.subTest(target="build"):
            self.assertIsNone(REPORT.search(self.dry("build")))

    def test_printed_line(self):
        rows = (
            ("", "app", DEBUG_LINE, FLAGS),
            ("", "app-release", RELEASE_LINE, DEFAULT),
            (assignments(FLAGS, ""), "app", DEBUG_LINE, FLAGS),
            (assignments(FLAGS, ""), "app-release", RELEASE_LINE, DEFAULT),
            (assignments(FLAGS, "0"), "app", DEBUG_LINE, set()),
            (assignments(FLAGS, "0"), "app-release", RELEASE_LINE, set()),
            (assignments(FLAGS, "debug"), "archive", RELEASE_LINE, set()),
            (assignments(LOGS, "0"), "app", DEBUG_LINE, FLAGS - LOGS),
            (assignments(FLAGS, "1"), "app", DEBUG_LINE, FLAGS),
            (assignments(FLAGS, "1"), "app-release", RELEASE_LINE, RELEASE),
            (assignments(FLAGS, "1"), "app-signed", RELEASE_LINE, RELEASE),
            (assignments(FLAGS, "1"), "archive", RELEASE_LINE, RELEASE),
            (assignments(DEBUG_ONLY, "1"), "app-release", RELEASE_LINE, DEFAULT),
            (assignments(DEBUG_ONLY, "1"), "archive", RELEASE_LINE, DEFAULT),
            ("COPYFROST_LOGS=1 # note\n", "app-release", RELEASE_LINE, LOGS | DEFAULT),
            ("COPYFROST_LOGS=1   \n", "archive", RELEASE_LINE, LOGS | DEFAULT),
        )
        for settings, target, line, names in rows:
            with self.subTest(settings=settings, target=target):
                self.assertEqual(self.report(self.dry(target, settings=settings)), (line, names))

    def test_wrong_value_stops_make(self):
        rows = [("COPYFROST_LOGS", value, target, ())
                for value in ("yes", "1 0", '"1"') for target in (*TARGETS, "build")]
        rows += [("COPYFROST_TELEMETRY", "yes", "app-release", ()),
                 ("COPYFROST_LOGS", "debug", "app", ("COPYFROST_LOGS=yes",))]
        for flag, value, target, extra in rows:
            with self.subTest(flag=flag, value=value, target=target, extra=extra):
                done = self.run_make(["-n", target, *extra], f"{flag}={value}\n")
                self.assertNotEqual(done.returncode, 0, "make went on")
                self.assertIn(f"Set {flag} to debug, 1 or 0.", done.stderr)

    def test_unknown_name_stops_make(self):
        for settings, extra in (("COPYFROST_LOG=1\n", ()), (None, ("COPYFROST_LOG=1",))):
            for target in (*TARGETS, "build"):
                with self.subTest(target=target, extra=extra):
                    done = self.run_make(["-n", target, *extra], settings)
                    self.assertNotEqual(done.returncode, 0, "make went on")
                    self.assertRegex(done.stderr, r"\bCOPYFROST_LOG\b")

    def test_command_line_wins_over_the_file(self):
        for stored, given, names in (("0", "1", LOGS | DEFAULT), ("1", "0", DEFAULT)):
            with self.subTest(stored=stored, given=given):
                output = self.dry("app-release", "COPYFROST_LOGS=" + given, settings=assignments(LOGS, stored))
                self.assertEqual(self.report(output), (RELEASE_LINE, names))
                self.assertIn("COPYFROST_LOGS=" + given, self.xcodebuild(output))

    def test_xcodebuild_gets_the_stripped_value(self):
        for target in TARGETS:
            with self.subTest(target=target):
                output = self.dry(target, settings="COPYFROST_LOGS=1 # note\n")
                self.assertIn("COPYFROST_LOGS=1", self.xcodebuild(output))

    def test_archive_command(self):
        words = self.xcodebuild(self.dry("archive", "DEVELOPMENT_TEAM=ABCDE12345"))
        self.assertIn("archive", words)
        self.assertIn("-configuration", words)
        self.assertEqual(words[words.index("-configuration") + 1], "Release")
        self.assertIn("-archivePath", words)
        self.assertIn(".build", Path(words[words.index("-archivePath") + 1]).parts)

    def test_signed_targets_check_the_team_before_building(self):
        for target in ("app-signed", "archive"):
            with self.subTest(target=target):
                output = self.dry(target)
                check = output.find("[A-Z0-9]{10}")
                self.assertGreaterEqual(check, 0, output)
                self.assertLess(check, output.find("xcodebuild -project"), output)

    def test_recipes_get_the_stripped_value(self):
        with (self.base / "Makefile").open("a") as stream:
            stream.write("\nprobe:\n\t@printf '[%s]\\n' \"$$COPYFROST_LOGS\"\n")
        rows = (("1 # note", (), "1"), ("1   ", (), "1"), ("debug\t# note", (), "debug"),
                ("0", ("COPYFROST_LOGS=1",), "1"))
        for stored, extra, expected in rows:
            with self.subTest(stored=stored, extra=extra):
                # The only target that really runs: every other one stays behind -n.
                done = self.run_make(["probe", *extra], assignments(LOGS, stored))
                self.assertEqual((done.returncode, done.stdout), (0, f"[{expected}]\n"), done.stderr)


class ProductChecks(unittest.TestCase):
    def test_a_file_name_is_not_a_leftover_type(self):
        checker = load("check-build-flags")
        strings, types_always = checker.ALWAYS
        always = b"\0".join([*strings, *(name.encode() for name in types_always)])
        rows = (
            (b"", "/work/SupportFormView.swift.o", None),
            (b"/work/SupportFormView.o", "", None),
            (b"", "_$s10CopyFrostUI15SupportFormViewV /work/SupportFormView.swift.o", "contact form window"),
            (b"SupportFormView", "", "contact form window"),
            (b"LogsTab", "", "COPYFROST_LOGS is still in the product"),
        )
        with tempfile.TemporaryDirectory() as temporary:
            product = Path(temporary) / "CopyFrostApp"
            for data, symbols, problem in rows:
                with self.subTest(data=data, symbols=symbols), mock.patch.object(
                        checker.subprocess, "run", return_value=mock.Mock(stdout=symbols)), \
                        contextlib.redirect_stdout(io.StringIO()):
                    product.write_bytes(always + b"\0" + data + b"\0")
                    if problem:
                        with self.assertRaisesRegex(SystemExit, problem):
                            checker.check_product(product, "release", set())
                    else:
                        checker.check_product(product, "release", set())

    def test_both_builds_of_the_release_branch_hold_what_release_holds(self):
        """build_main.py takes the flags and their code out, so a Debug build of main has no more than Release."""
        checker = load("check-build-flags")
        rows = ((read("Package.swift"), "debug", FLAGS), (read("Package.swift"), "release", DEFAULT),
                ("let package = Package()", "debug", DEFAULT), ("let package = Package()", "release", DEFAULT))
        with tempfile.TemporaryDirectory() as temporary:
            tree = Path(temporary)
            for manifest, configuration, expected in rows:
                with self.subTest(configuration=configuration, expected=sorted(expected)):
                    (tree / "Package.swift").write_text(manifest)
                    with mock.patch.object(checker, "ROOT", tree), mock.patch.object(checker, "check_product") as check, \
                            mock.patch("sys.argv", ["check", "product", "CopyFrost.app", "--configuration", configuration]):
                        checker.main()
                    check.assert_called_once_with(Path("CopyFrost.app"), configuration, expected)


class StageChecks(unittest.TestCase):
    def test_environment_files_are_never_packed(self):
        stage = load("stage-guest")
        with tempfile.TemporaryDirectory() as temporary:
            tree = Path(temporary).resolve()
            stubs = [*stage.FILES, *(folder + "/Stub.swift" for folder in stage.ROOTS)]
            for name in (*stubs, ".env", ".env.local", "scripts/.env"):
                path = tree / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text("stub\n")
            with mock.patch.object(stage, "ROOT", tree):
                names = [name for name, _ in stage.inputs()]
                self.assertIn("Makefile", names)
                self.assertEqual([name for name in names if ".env" in name], [])
                # Inside a packed folder the whole archive is refused.
                (tree / "Sources/.env").write_text("stub\n")
                with self.assertRaisesRegex(SystemExit, r"\.env"):
                    list(stage.inputs())


if __name__ == "__main__":
    unittest.main()
