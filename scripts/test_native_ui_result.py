# Copyright (C) 2026 CopyNest.
# SPDX-License-Identifier: GPL-3.0-or-later

import re
import unittest
from pathlib import Path

from native_ui_result import identifiers, passed


class NativeUIResultTests(unittest.TestCase):
    def setUp(self):
        self.summary = dict(totalTestCount=1, passedTests=1, failedTests=0, skippedTests=0)
        self.case = dict(nodeType="Test Case", result="Passed",
                         nodeIdentifier="HistoryPanelSmokeTests/testKeyboardSearchAndEscape()")
        self.bundle = dict(nodeType="UI test bundle", name="CopyNestNativeUITests",
                           children=[self.case])
        self.tests = {"testNodes": [{"nodeType": "Test Plan", "children": [self.bundle]}]}

    def test_design_suite_uses_every_declared_case_once(self):
        names = identifiers(paper=True)
        self.assertEqual(len(names), 70)
        tests_dir = Path(__file__).resolve().parents[1] / "UITests"
        declared = [source.stem + "/" + test for source in tests_dir.glob("*Tests.swift")
                    if source.stem.startswith(("PaperNest", "CopyFrost"))
                    for test in re.findall(r"^    func (test[A-Za-z0-9_]+)\(", source.read_text(), re.M)]
        self.assertEqual(sorted(declared), sorted(names))
        self.assertEqual(len(set(names)), len(names))
        summary = {**self.summary, "passedTests": len(names), "totalTestCount": len(names)}
        rows = [{**self.case, "nodeIdentifier": name + "()"} for name in names]
        self.bundle["children"] = rows
        self.assertTrue(passed(summary, self.tests, paper=True))
        self.assertFalse(passed(summary, self.tests, extended=True))
        self.bundle["children"] = rows[1:] + [rows[-1]]
        self.assertFalse(passed(summary, self.tests, paper=True))
        self.bundle["children"] = rows[:-1] + [{**rows[-1], "result": "Skipped"}]
        self.assertFalse(passed(summary, self.tests, paper=True))

    def test_one_passing_case(self):
        self.assertTrue(passed(self.summary, self.tests))

    def test_extended_requires_exact_distinct_cases_in_any_order(self):
        names = identifiers(True)
        self.assertEqual(len(names), 97)
        self.assertEqual(len(set(names)), len(names))
        self.assertEqual(identifiers(False), ["HistoryPanelSmokeTests/testKeyboardSearchAndEscape"])
        self.assertIn(identifiers(False)[0], names)
        cases = [{**self.case, "nodeIdentifier": name + ("()" if i % 2 else "")}
                 for i, name in enumerate(reversed(names))]
        summary = {**self.summary, "passedTests": len(names), "totalTestCount": len(names)}
        self.bundle["children"] = cases
        self.assertTrue(passed(summary, self.tests, extended=True))
        self.assertFalse(passed(summary, self.tests))
        self.assertFalse(passed(self.summary, self.tests, extended=True))
        for bad in [cases[:-1], cases + [cases[0]], cases[:-1] + [cases[0]],
                    cases[:-1] + [{**cases[-1], "result": "Skipped"}],
                    cases[:-1] + [{**cases[-1], "nodeIdentifier": "Other/testExtra"}]]:
            self.bundle["children"] = bad
            self.assertFalse(passed(summary, self.tests, extended=True))
        self.bundle["children"] = cases
        self.bundle["name"] = "CopyNestUITests"
        self.assertFalse(passed(summary, self.tests, extended=True))

    def test_rejects_malformed_and_contradictory_evidence(self):
        for tree in [None, {}, {"testNodes": {}}, {"testNodes": [None]}, {"testNodes": [{}]}]:
            self.assertFalse(passed(self.summary, tree))
        for field, value in [("passedTests", True), ("failedTests", False),
                             ("result", "Failed"), ("expectedFailures", 1)]:
            self.assertFalse(passed({**self.summary, field: value}, self.tests))
        self.assertFalse(passed(self.summary, self.tests, extended=True))
        self.case["children"] = [dict(self.case)]
        self.assertFalse(passed(self.summary, self.tests))

    def test_summary_requires_all_counts(self):
        for field, value in (("totalTestCount", 0), ("passedTests", 0),
                             ("failedTests", 1), ("skippedTests", 1)):
            with self.subTest(field=field):
                self.assertFalse(passed({**self.summary, field: value}, self.tests))
                incomplete = self.summary.copy()
                del incomplete[field]
                self.assertFalse(passed(incomplete, self.tests))

    def test_name_in_diagnostic_is_not_an_execution(self):
        self.case["nodeType"] = "Failure Message"
        self.assertFalse(passed(self.summary, self.tests))

    def test_empty_or_duplicate_execution(self):
        for cases in ([], [self.case, self.case]):
            self.bundle["children"] = cases
            self.assertFalse(passed(self.summary, self.tests))

    def test_wrong_bundle_or_case(self):
        self.bundle["name"] = "CopyNestUITests"
        self.assertFalse(passed(self.summary, self.tests))
        self.bundle["name"] = "CopyNestNativeUITests"
        self.case["nodeIdentifier"] = "AnotherClass/testKeyboardSearchAndEscape()"
        self.assertFalse(passed(self.summary, self.tests))

    def test_case_result_must_confirm_summary(self):
        for result in ("Skipped", "Failed", "Expected Failure"):
            self.case["result"] = result
            self.assertFalse(passed(self.summary, self.tests))


if __name__ == "__main__":
    unittest.main()
