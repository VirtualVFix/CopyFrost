#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later

import argparse
import json
import os
import re
import subprocess
import sys
import time


def herdr(*args):
    result = subprocess.run(
        ["herdr", *args], capture_output=True, text=True, check=True, timeout=8
    )
    return result.stdout


def blocked_agents(workspace, excluded_pane):
    agents = json.loads(herdr("agent", "list"))["result"]["agents"]
    for agent in agents:
        pane = agent.get("pane_id", "")
        if (
            agent.get("workspace_id") == workspace
            and agent.get("agent_status") == "blocked"
            and pane != excluded_pane
            and re.fullmatch(re.escape(workspace) + r":p[a-zA-Z0-9]+", pane)
        ):
            yield pane, agent["state_change_seq"]


def main():
    parser = argparse.ArgumentParser(description="Watch one Herdr workspace for blocked agents.")
    parser.add_argument("--workspace", required=True)
    parser.add_argument("--exclude-pane")
    parser.add_argument("--once", action="store_true", help="Print blocked pane IDs without alerting.")
    args = parser.parse_args()
    if os.environ.get("HERDR_ENV") != "1":
        parser.error("run inside Herdr")
    if not re.fullmatch(r"w[a-zA-Z0-9]+", args.workspace):
        parser.error("provide a Herdr workspace ID")

    if not args.once:
        print(f"Watching Herdr workspace {args.workspace}. Press Ctrl-C to stop.", flush=True)
    alerted = set()
    last_error = None
    while True:
        try:
            blocked = set(blocked_agents(args.workspace, args.exclude_pane))
            if args.once:
                print(json.dumps(sorted(blocked)))
                return 0
            alerted.intersection_update(blocked)
            for entry in sorted(blocked - alerted):
                pane, _ = entry
                herdr(
                    "notification", "show", "Herdr permission guard",
                    "--body", f"{pane} is waiting for input. Open that pane to review the request.",
                    "--sound", "request",
                )
                alerted.add(entry)
                print(f"{pane} is waiting for input.", flush=True)
            last_error = None
        except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as error:
            error_type = type(error).__name__
            if error_type != last_error:
                print(f"Herdr check failed ({error_type}).", file=sys.stderr, flush=True)
            last_error = error_type
            if args.once:
                return 1
        time.sleep(5)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(0)
