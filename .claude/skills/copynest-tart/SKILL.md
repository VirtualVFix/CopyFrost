---
name: copynest-tart
description: >-
  Run CopyNest or CopyFrost builds, unit tests, UI tests or screenshots in the headless Tart test Mac. Use for "run the tests", "build it", "check in the VM", guest status, native UI evidence or shutdown proof.
---

Read [the shared skill](../../../.agents/skills/copynest-tart/SKILL.md) and follow it. It is the single source for both tools.

Claude differences:

- Run `scripts/guest_check.py` with `unit --tree DIR --filter REGEX`, `build --tree DIR`, `ui --tree DIR --only Class[/test]`, `full --tree DIR` or `status`. It queues for the single VM by itself.
- Screenshot and interaction checks belong to the copynest-ui agent; see also the copynest-ui-automation skill.
- `scripts/copynest-vm` still calls `~/.codex/skills/macos-sandbox/scripts/vm`. That helper stays: it holds the slot lock shared with another project.
