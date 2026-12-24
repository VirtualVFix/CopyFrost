---
name: copynest-spec-review
description: Audit CopyNest and CopyFrost specifications for errors, omissions and drift. Include automatically when reviewing the app. After spec updates use the owner’s interactive review choice.
---

Read AGENTS.md, CLAUDE.md, docs/engineering/spec-maintenance.md and docs/prompts/spec-review.md. Keep an audit read-only. Distinguish a requested fix from an assessment.

1. For a completed update ask the owner once using the interactive choice in the prompt pack unless already answered. For an app review include the specification review immediately. An explicit scope or decline takes priority. Do not recursively prompt after fixes made in an authorized review.
2. Identify the reviewed inputs including working tree edits. Trace the relevant domain via copynest-app-spec and any controls via copynest-ui-spec. Use the latest owner decision, studio/updates.md and copyfrost-notes.md to establish design intent. Preserve disagreements with current Swift as separate findings. Check migration from previous choices, especially consent, masks, exclusions and independent media settings.
3. Run python3 scripts/check_specs.py --review with jsdom available. If freshness fails, report the exact hook or changed input. Run the existing snapshot’s tests separately when useful and identify that baseline. For whole-app reviews also inspect --inventory. Linked scenes measure traceability only.
4. Reproduce changed workflows from their entry points. Cross Settings, Setup and Reset in one fixture before opening a fresh example. Check cancellation, permission changes and same-count replacements, plus one unaffected neighbor. Inspect actual action results and the inspector’s title, workflow, tree and redacted trace. Never use real clipboard data.
5. Give ranked evidence-backed findings following the prompt pack. Record missing review evidence independently. A passing DOM check does not establish Swift or visual parity. For explicitly requested real-app comparison use copynest-native-review. Delegate only when authorized.
