# Copyright (C) 2026 CopyNest.
# SPDX-License-Identifier: GPL-3.0-or-later

import json
import sys


def cases(nodes, bundle=None):
    for node in nodes:
        if node["nodeType"] == "UI test bundle":
            yield from cases(node.get("children", []), node["name"])
        elif node["nodeType"] == "Test Case":
            yield bundle, node
        else:
            yield from cases(node.get("children", []), bundle)


def passed(summary, tests):
    counts = dict(totalTestCount=1, passedTests=1, failedTests=0, skippedTests=0)
    if any(summary.get(key) != value for key, value in counts.items()):
        return False
    executed = list(cases(tests.get("testNodes", [])))
    if len(executed) != 1:
        return False
    bundle, case = executed[0]
    return (bundle == "CopyNestNativeUITests"
            and case.get("nodeIdentifier") in {
                "HistoryPanelSmokeTests/testKeyboardSearchAndEscape",
                "HistoryPanelSmokeTests/testKeyboardSearchAndEscape()",
            }
            and case.get("result") == "Passed")


if __name__ == "__main__":
    with open(sys.argv[1]) as summary, open(sys.argv[2]) as tests:
        if not passed(json.load(summary), json.load(tests)):
            sys.exit("Expected the named keyboard test to pass once with zero failures and skips.")
