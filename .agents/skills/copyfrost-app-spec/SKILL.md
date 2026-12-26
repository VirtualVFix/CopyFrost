---
name: copyfrost-app-spec
description: Create, update, correct or audit CopyFrost whole-app and component specifications, data flows, lifecycle diagrams, privacy boundaries, and source-to-test traceability. Use for behavior documentation and gap analysis across Swift targets.
---

Read AGENTS.md, CLAUDE.md and docs/engineering/spec-maintenance.md. Choose the app brief in docs/prompts/spec-maintenance.md. Keep read-only requests read-only.

1. For a whole-app pass run the inventory command. Reconcile Package.swift, application entry points, Core domains, UI, services and tests with docs/design.md, docs/components/README.md and docs/feature-implementation.md. Label uncovered areas. A file count cannot establish feature coverage.
2. For each affected capability trace the initiating event through the actual Swift call chain to state, persistence, index, notifications and visible output where applicable. Include defaults, migration, ownership, permissions, lock changes, invalidation, ordering, retries, rollback and terminal states. Distinguish Debug fixtures, Release, OS and hardware constraints. Use synthetic examples only.
3. Identify the proposed outcome, current behavior and tested evidence separately. For a correction capture the smallest counterexample. Check sibling paths and the opposite condition. For instance, count rollover, expiry, manual deletion and a failed storage write have different triggers and safety rules.
4. Maintain stable IDs in docs/specs, the relevant component or overview and the source/test anchors. Diagram decisions and failure exits. Link affected UI records and ask for copyfrost-ui-spec only when UI work is in scope. Never silently turn a design gap into a product edit.
5. Check references, snapshot freshness and relevant behavior per the guide. Report coverage by capability, findings with exact evidence, unverified states and any stale translations. A test declaration establishes a test exists. Only a matching authorized run establishes its result.

After completing a spec update, use the interactive review choice in docs/prompts/spec-review.md once for the whole change. Every app review includes copyfrost-spec-review automatically. Only an explicit real-app comparison calls for copyfrost-native-review and the separate guest procedure.
