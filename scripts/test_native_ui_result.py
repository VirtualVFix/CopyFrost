# Copyright (C) 2026 CopyNest.
# SPDX-License-Identifier: GPL-3.0-or-later

import unittest

from native_ui_result import passed


class NativeUIResultTests(unittest.TestCase):
    def setUp(self):
        self.summary = dict(totalTestCount=1, passedTests=1, failedTests=0, skippedTests=0)
        self.case = dict(nodeType="Test Case", result="Passed",
                         nodeIdentifier="HistoryPanelSmokeTests/testKeyboardSearchAndEscape()")
        self.bundle = dict(nodeType="UI test bundle", name="CopyNestNativeUITests",
                           children=[self.case])
        self.tests = {"testNodes": [{"nodeType": "Test Plan", "children": [self.bundle]}]}

    def test_one_passing_case(self):
        self.assertTrue(passed(self.summary, self.tests))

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
