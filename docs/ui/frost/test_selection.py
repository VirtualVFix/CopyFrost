# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Negative controls for the offline comparison receipt checker. No app or guest access."""
from pathlib import Path
import copy
import json
import runpy
import tempfile
import unittest

verify = runpy.run_path(str(Path(__file__).with_name("verify.py")))


class DesktopSelectionTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name).resolve()
        (self.root / "rechecks").mkdir()
        self.methods = ["SampleTests/testFirst", "SampleTests/testSecond", "OtherTests/testAnother"]
        self.inputs = ("a" * 64, "b" * 64, "c" * 64)

    def group(self, identifier, methods, *, family="paper", failed=False):
        manifest, host, executable = self.inputs
        names = {name: "Passed" for name in methods}
        if failed:
            names[methods[0]] = "Failed"
        return dict(id=identifier, cases=names, manifest=manifest, family=family,
                    system=family == "system", bundle="CopyFrostNativeUITests", host=host,
                    executable=executable, expectedFailures=0, exit=65 if failed else 0,
                    summary=dict(totalTestCount=len(names), passedTests=len(names) - int(failed),
                                 failedTests=int(failed), skippedTests=0),
                    outputSHA="d" * 64, testTreeSHA="e" * 64, summarySHA="f" * 64)

    def save(self, data):
        file = self.root / "rechecks" / ("xcresult-" + data["id"] + ".json")
        file.write_text(json.dumps(data), encoding="utf-8")

    def record(self, family="paper"):
        first = self.group("frost-a", self.methods[:2], family=family)
        second = self.group("frost-b", self.methods[2:], family=family)
        for group in (first, second):
            self.save(group)
        return dict(cases=self.methods, selections=[first, second], earlierAttempts=[])

    def check(self, record, family="paper"):
        return verify["verify_desktop_selections"](self.root, record, family, *self.inputs)

    def test_exact_membership_and_attachment_provenance(self):
        for suite in ("paper", "extended", "system"):
            with self.subTest(suite=suite):
                actual = self.check(self.record(suite), suite)
                self.assertEqual(actual, dict(zip(self.methods, ["frost-a", "frost-a", "frost-b"])))

    def test_whole_failed_group_stays_in_the_ledger(self):
        data = self.record()
        self.save(self.group("frost-prior", self.methods[:2], failed=True))
        data["earlierAttempts"].append("frost-prior")
        self.assertEqual(len(self.check(data)), 3)
        self.save(self.group("frost-prior", self.methods[1:], failed=True))
        with self.assertRaises(ValueError):
            self.check(data)

    def test_duplicate_missing_and_extra_cases(self):
        for names in (self.methods[1:], ["OtherTests/testUnexpected"], self.methods[2:] + ["OtherTests/testExtra"]):
            with self.subTest(names=names):
                data = self.record()
                other = self.group("frost-b", names)
                self.save(other)
                data["selections"][1] = other
                with self.assertRaises(ValueError):
                    self.check(data)

    def test_group_and_source_must_match(self):
        for key, value in (("family", "system"), ("system", True), ("host", "a" * 64), ("manifest", "c" * 64),
                           ("executable", "b" * 64), ("testTreeSHA", ""), ("bundle", "AnotherBundle"),
                           ("expectedFailures", 1), ("exit", 65)):
            with self.subTest(key=key):
                data = self.record()
                group = data["selections"][1]
                group[key] = value
                self.save(group)
                with self.assertRaises(ValueError):
                    self.check(data)

    def test_receipt_replacement_is_rejected(self):
        data = self.record()
        changed = copy.deepcopy(data["selections"][0])
        changed["summarySHA"] = "a" * 64
        self.save(changed)
        with self.assertRaises(ValueError):
            self.check(data)

    def test_failure_skip_and_invalid_total_cannot_pass(self):
        for result in ("Failed", "Skipped", "Passed"):
            with self.subTest(result=result):
                data = self.record()
                part = data["selections"][1]
                part["cases"][self.methods[-1]] = result
                part["summary"].update(passedTests=0, failedTests=int(result == "Failed"),
                                       skippedTests=int(result == "Skipped"))
                self.save(part)
                with self.assertRaises(ValueError):
                    self.check(data)


class ComparisonViewportTests(unittest.TestCase):
    def test_short_timeline_and_exact_fit_need_no_scroll(self):
        for height in (766, 914):
            row = [356, 282, 1460, 914, height, 0, 0]
            verify["verify_scroll_coverage"]([row, row], "Logs")

    def test_long_timeline_requires_complete_coverage(self):
        start = [356, 282, 1460, 914, 2000, 0, 1086]
        middle = [*start[:5], 800, 1086]
        bottom = [*start[:5], 1086, 1086]
        verify["verify_scroll_coverage"]([start, middle, bottom], "Logs")
        for parts in ([], [start, bottom], [middle, bottom], [start, start], [start, middle]):
            with self.subTest(parts=parts), self.assertRaises(ValueError):
                verify["verify_scroll_coverage"](parts, "Logs")

    def test_impossible_scroll_positions_are_rejected(self):
        for value in ([-1, 0], [1, 0], [0, 5], [0], [False, 0]):
            with self.subTest(value=value), self.assertRaises(ValueError):
                verify["verify_scroll_coverage"]([[356, 282, 1460, 914, 766, *value]], "Logs")

    def test_regular_settings_allow_only_padding_outside_the_window(self):
        keyboard = [356, 214, 1460, 1074, 1132]
        verify["verify_settings_viewport"]([*keyboard, 26, 58], "History & editor")
        verify["verify_settings_viewport"]([356, 218, 1460, 1060, 1066, 0, 6], "Row actions")
        for offset in (0, 58):
            with self.subTest(offset=offset), self.assertRaises(ValueError):
                verify["verify_settings_viewport"]([*keyboard, offset, 58], "History & editor")


class SettingsComparisonTests(unittest.TestCase):
    def test_library_requires_same_preset_and_all_categories(self):
        board = dict(manifest="source", renderInput="model", frames={})
        proof = dict(manifest="source", source="model", windows=[])
        for key in ("now-sets", "now-filters", "now-transforms"):
            frame = board["frames"][key] = dict(matchedChoice=True, points={})
            for tone in verify["TONES"]:
                frame[tone + "Source"] = token = key + tone
                frame["points"][tone] = [908, 644]
                proof["windows"].append(dict(key=key, theme=tone, sha256=token, preset="basic",
                                             category="" if key == "now-sets" else "All", geometry=[908, 644]))
        check = verify["verify_library_samples"]
        check(proof, board)
        for field, change in (("preset", "video"), ("category", "Files & media"), ("sha256", "other")):
            with self.subTest(field=field), self.assertRaises(ValueError):
                altered = copy.deepcopy(proof)
                altered["windows"][-1][field] = change
                check(altered, board)
        with self.assertRaises(ValueError):
            check(dict(proof, windows=proof["windows"][:-1]), board)

    def test_contexts_require_matching_notice_layout_and_ignored_apps(self):
        board = dict(manifest="source", renderInput="model", frames={})
        proof = dict(manifest="source", source="model", observations=[])
        for key, native, count in (("extra-alerts-two", "native-notices-before", 2),
                                   ("extra-alerts-one", "native-notices-after", 1),
                                   ("now-preferences-capture-excluded", "native-settings-capture-settings3", 0)):
            left = board["frames"][key] = dict(matchedChoice=True, points={})
            right = board["frames"][native] = dict(points={})
            for tone in verify["TONES"]:
                size = [520, 560] if count else [908, 644]
                left["points"][tone] = right["points"][tone] = size
                left[tone + "Source"], right[tone + "Source"] = key + tone, native + tone
                sample = dict(layout="list", notices=count) if count else dict(layout="excluded", ignored=0)
                proof["observations"].append(dict(key=key, theme=tone, size=size, **sample,
                                                  design=key + tone, native=native + tone))
        check = verify["verify_matching_contexts"]
        check(proof, board)
        for index, field, value in ((0, "layout", "preview"), (1, "notices", 1), (-1, "ignored", 7)):
            with self.subTest(field=field), self.assertRaises(ValueError):
                altered = copy.deepcopy(proof)
                altered["observations"][index][field] = value
                check(altered, board)
        board["frames"]["extra-alerts-one"]["points"]["dark"] = [720, 560]
        with self.assertRaises(ValueError):
            check(proof, board)

    def test_transform_pinned_intro_and_single_creation_action(self):
        visits = ("pinned", "recipes", "format", "rules", "builtins", "pinned")
        proof = dict(source="model", measured={
            tone: [dict(state=key, barY=102.5, actionY=55.5, actionBottom=84, actionX=760,
                        hintRight=642, hintBottom=92, titleBottom=70, actions=1) if key == "pinned"
                   else dict(state=key, barY=86.5, actionY=131, actions=1) for key in visits]
            for tone in ("dk", "lt", "sd", "sl")})
        check = verify["verify_transform_tabs"]
        check(proof, "model")
        for field, change in (("barY", 86.5), ("actionBottom", 126), ("actionX", 290),
                              ("hintBottom", 155), ("hintBottom", 52), ("actions", 2)):
            with self.subTest(pane="pinned", field=field), self.assertRaises(ValueError):
                altered = copy.deepcopy(proof)
                altered["measured"]["lt"][-1][field] = change
                check(altered, "model")
        for field, change in (("barY", 95.5), ("actions", 0), ("actions", 2), ("actionY", 48)):
            with self.subTest(field=field), self.assertRaises(ValueError):
                altered = copy.deepcopy(proof)
                altered["measured"]["sd"][1][field] = change
                check(altered, "model")


if __name__ == "__main__":
    unittest.main()
