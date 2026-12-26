---
name: copyfrost-plan-loop
description: >-
  Orchestrate CopyFrost design and implementation as plan files. The word "design"
  always means a rendered HTML example in the design studio under docs/ui/, never
  a markdown plan. Three modes. (A) Design: "create design", "design X", "mock up
  X", "show me variants" - build examples in the studio and stop for approval.
  (B) Design + plans: "design X and plan it", "write the plans for the approved
  design" - approved design, then light docs/plan/*.md files and doc updates; a
  backend feature with no new UI goes straight to plan files. (C) Implement:
  "implement the plans", "run the plan loop", "build feature-07 / ui-12" - pick
  plans, ask about live UI, then per plan: detail, TDD, coverage, simplify, docs,
  review, fix, summarize, commit, each step on its routed model. Use it also when
  the user just names a plan id and says "do it". The orchestrator dispatches
  agents and never writes the code itself.
---

# CopyFrost plan loop

> Package deliveries follow [the manager and curator process](../../../docs/engineering/copyfrost-delivery.md);
> this loop covers design requests and `docs/plan` work. Builds, tests and UI run only in the guest through
> `scripts/guest_check.py` ([runbook](../../../docs/engineering/copyfrost-tart.md)). Ask the owner with AskUserQuestion.

You are the **orchestrator**. You don't write feature code yourself. You break
work into plans, dispatch subagents on explicit models, review what they produce,
and move one plan at a time. This skill encodes the "Plan loop" in
the owner's notes as a repeatable workflow with three modes.

The reason this skill exists: CopyFrost is a secure clipboard manager, so plans,
design docs, and the ledger have to stay in lockstep with the security spec, and
the build/review loop has to be disciplined. Doing this ad hoc drifts the docs and
skips the review pass. Security is the spec (`CLAUDE.md` §6).

## Pick the mode

Match the user's words to one mode. If it's genuinely ambiguous, ask which they
want before starting. Don't blend modes in one run.

> **The word "design" means HTML.** A design request gets a rendered example in
> the design studio, not a markdown plan. Produce it and stop for approval (Mode A).
> Write `docs/plan/*.md` files only when the user says "plan(s)" or "design **and**
> plans" (Mode B).

| Mode | User says | Produces |
|---|---|---|
| **A - Design** | "create design", "design X", "mock up X", "show me variants" | Examples in `docs/ui/studio.html`, then **STOP for approval**. No plans. |
| **B - Design + plans** | "design X and plan it", "write the plans for the approved design" | Approved design, spec records, light `docs/plan/*.md` files, doc updates |
| **C - Implement** | "implement the plans", "run the plan loop", "build feature-07 / ui-12" | Code, tests, review, commit, updated ledger, one plan at a time |

Mode C is the loop; A and B feed it. Default to **stopping after each mode** (after
the HTML in A, after the plans in B) so the user reviews before the next step. A
pure backend feature with NO new UI is the one case that skips HTML: if the user
explicitly says "write a plan" with no design word, go straight to the plan files
(the Mode B note covers it).

## Shared rules (every mode)

**Read the context before doing anything.** Don't plan or build blind.
- `CLAUDE.md` — security spec, macOS version matrix, build/test/git rules. Follow it.
- `docs/ui/studio.html`, `docs/specs/*.json` and `docs/ui/studio/updates.md`: the
  design authority; the newest decision wins.
- `docs/design.md`, `docs/ui-design.md`, `docs/ui/ui-tech-spec.md`,
  `docs/feature-implementation.md` (architecture and earlier intent).
- `docs/plan/README.md` — build order + per-plan dependencies (both tracks).
- `docs/plan/PROGRESS.md` — the execution ledger and the **authority** on status.

**Model routing (per step).** Roles, models and efforts are in the
[delivery table](../../../docs/engineering/copyfrost-delivery.md#roles-and-models).
The orchestrator stays on the session model.

| Step | Agent | Model |
|---|---|---|
| Design examples (A, B) | copyfrost-spec-author | opus |
| Plan detailing (C2) | copyfrost-curator | opus |
| Red tests and coverage (C3, C4) | copyfrost-tests | sonnet |
| Green and refactor, fixes (C3, C8) | copyfrost-implementer | sonnet |
| Simplify and docs (C5, C6) | general-purpose | sonnet |
| Review (C7) | copyfrost-reviewer and copyfrost-privacy | opus |

The reviewers have no shell: give them the diff and the changed-file list.

**Subagent skills.** Tell each subagent to invoke the matching skill and follow it:
- test-first implementation: `copyfrost-tdd` (red, green, refactor)
- test craft and coverage: `copyfrost-writing-tests`
- docs: `copyfrost-docs`
- review: `copyfrost-review-changes`
- live UI (Mode C, only if the user opts in): `copyfrost-ui-automation`
- UI records: `copyfrost-ui-spec`; UI text changes: `copyfrost-localize`

**Test-first is non-negotiable.** Implementation is test-driven (`copyfrost-tdd`): a
behavior gets a failing test before its code, and security-safety tests (store /
skip / crypto / paste / reveal / lock) are driven first. Coverage is widened after
green (`copyfrost-writing-tests`). On the capture/skip/crypto paths a vacuous test
hides a leak, so the red step (seeing the test fail) is the point, not overhead.

**Discipline.** One plan at a time (concurrent plans collide). Respect
dependencies from `README.md` — confirm a plan's deps are done before starting it.
Work on a `claude/<package>` branch in `~/projects/CopyFrost-worktrees/<package>`;
accepted work merges into `dev` (`CLAUDE.md` section 8), never into
`main` or a Rust branch without the owner. Verify before
claiming done with `scripts/guest_check.py` (`unit` per plan, `full` per batch) and
read the result. Where this skill says `swift test`, run it that way. Keep `PROGRESS.md` current.

**Finish one plan completely, commit included, before starting the next.** The
per-plan flow ends at the commit (step 11), and the commit is what makes a plan
"done". Do NOT mark a plan done, and do NOT begin the next plan, until the current
one is committed. Never batch or defer commits across plans (that leaves the tree a
single interleaved blob and makes per-plan commits impossible to reconstruct). The
commit needs the user's go-ahead (project rule). A standing go-ahead for the run
("commit each plan when done") counts and is not re-asked per plan; honor any
exclusions the user named (an excluded plan ends its run uncommitted and the loop
stops there until the user decides). Without a standing go-ahead the cadence is:
implement → review → fix → ask for the commit go-ahead → commit → then the next
plan. If the user has not answered the commit ask, STOP and wait; do not roll ahead
onto the next plan on an uncommitted tree.

---

## Mode A - Design (HTML only)

The user wants to **see** a design. Do not write plans, edit the markdown design
docs or touch the ledger.

1. **Build variants in the studio.** Follow `copyfrost-ui-spec` and the inputs listed
   in `docs/engineering/spec-maintenance.md`, extend the existing visual language,
   mark them as proposed, add a route to `docs/ui/studio/updates.md`, then rebuild
   with `python3 docs/ui/studio/build.py` and run `python3 scripts/check_specs.py`.
   The older galleries are builder inputs or history: start no new design work in
   them.
2. **STOP for approval.** Show the variants and wait. Use `AskUserQuestion` if a
   pick helps.

---

## Mode B — Design + plans

The user asked for a design AND the plans to build it (or "write the plans for the
approved design"). Do the HTML design first (Mode A) unless a design is already
approved, then promote it and write the plans.

1. **Design + approval.** If there's no approved design yet, run Mode A (variants
   → STOP for approval) first. Don't write plans against an unapproved look.
2. **Record the decision.** Keep the approved variant as the current example,
   note it in `docs/ui/studio/updates.md` and update the records in `docs/specs`.
3. **Update the docs.** Reflect the approved design in `docs/ui-design.md`,
   `docs/design.md`, and `docs/ui/ui-tech-spec.md` if affected.
4. **Write the plans.** Add **light** plan files under `docs/plan/` for the UI work
   and every feature it needs (see "Plan file format"). Slot each into
   `docs/plan/README.md` with its track and dependencies, add a row to the
   `PROGRESS.md` execution table as `todo`, and cross-reference related plans/docs.
   Update `docs/feature-implementation.md` if the feature sheet tracks it.

**Pure backend, no new UI.** If the feature has no UI to design (the user said
"write a plan" / "plan this feature" with no design word), skip steps 1-3: gather
the spec (use `superpowers:brainstorming` if intent is fuzzy) and go straight to
step 4, the plan files + doc updates. This is the only path that writes plans
without an HTML design first.

Then stop and let the user start Mode C when they're ready.

---

## Mode C — Implement (the loop)

Turn existing plans into shipped code. Two gates up front, then the per-plan loop.

### Gate 1 — Which plans?

List the unblocked plans from `docs/plan/README.md` / `PROGRESS.md` (status `todo`
or `next`, with dependencies satisfied) and **ask the user which to implement**
(`AskUserQuestion`). Don't assume "all". If they named specific ids ("do ui-16 and
feature-14"), confirm the dependency order and proceed. Respect dependencies: a
plan whose deps aren't done is not eligible — say so rather than silently building
out of order.

**Build ONLY the plans the user named. Never add plans on your own — not even a
dependency prerequisite.** If a requested plan is blocked by an unbuilt dependency
(e.g. ui-15 needs ui-13), STOP and put the choice to the user explicitly: build the
dependency first, degrade the requested plan to not need it, or skip. Wait for their
answer. Do NOT fold the prerequisite into the run, and do NOT treat a general "go
ahead" / "yes" on a plan you proposed as approval to also build extra plans you
listed alongside it. The scope is exactly the ids the user said, nothing adjacent.
When in doubt about whether something is in scope, ask before building it, not after.

### Gate 2 — Live UI automation?

The base prompt drops live UI automation. This skill does **not** decide for the
user: **if the user hasn't said whether to validate in the live UI, ask them**
(`AskUserQuestion`, yes/no). Never drive or screenshot the running app without an
explicit yes (`copyfrost-ui-automation` needs Accessibility + Screen Recording, and
the user often prefers to verify the UI themselves).
- **Yes** → step 8 runs `copyfrost-ui-automation` for UI plans / UI-affecting features.
- **No** → step 8 is view-model + UI tests only; hand any genuinely visual check to
  the user to confirm manually.

Record the choice so you don't re-ask every plan in the same run.

### Per-plan flow

For each selected plan, in dependency order:

1. **Select and record.** Mark it `in progress` in `PROGRESS.md`.
2. **Detail the plan.** Spawn a planning subagent on Opus (`ultrathink`) to expand
   the light plan into a concrete `docs/plan/<plan>-detailed.md` (matching the
   existing detailed-plan files). It reads the design docs and follows `CLAUDE.md`.
   Skip this only when the light plan is already concrete enough to build from
   (feature-04 did, after an audit found it already shipped) — note that in the
   ledger rather than writing a detail file for its own sake.
3. **Implement, test-first.** Two subagents share the `copyfrost-tdd` loop against
   the detailed plan, one behavior (or small batch) at a time: a test author on
   Sonnet writes the next failing test (red; security-relevant behavior
   secret-safety-test-first, the test must be seen to fail), then an implementer
   on Sonnet writes the minimal code to pass and refactors with the suite green.
   No production code for a behavior before its failing test exists. Repeat
   red → green → refactor until the plan's behaviors are built.
4. **Expand coverage.** Spawn a Sonnet subagent that uses `copyfrost-writing-tests` to
   fix/tighten the step-3 spec tests and add the cases TDD didn't (every branch,
   edge/error paths, the full security matrix). Run `swift test`, confirm green.
5. **Simplify.** Run `/simplify` on Sonnet over the diff (quality only, not bug
   hunting), apply fixes, re-run `swift test`. Doing this first keeps the review on
   correctness and security.
6. **Document.** Spawn a Sonnet subagent that uses `copyfrost-docs` to bring `docs/`
   in line with the change: per-component docs created/updated under
   `docs/components/`, cross-links + a table of contents, mermaid diagrams, and the
   index/monolith docs (`design.md`, `ui-design.md`, `feature-implementation.md`)
   fixed for accuracy — all under the `~/.claude/CLAUDE.md` md rules and the
   humanize style. This runs right before review on purpose: the review then covers
   the docs too, and the doc pass often surfaces a stale invariant worth fixing in
   code. (The ledger/plan-status bookkeeping is still step 10; this is the prose +
   diagrams.)
7. **Review.** Spawn the two Opus reviewers on the
   diff; you run the `copyfrost-review-changes` checklist with them. Findings come back ranked by severity, security first.
8. **Triage and fix.** Decide which findings are valid; tell a fix subagent on Sonnet
   what to address and what to reject, with reasons. A plan or batch gets one review
   pass; a second pass only on a HOLD.
9. **UI verification.** Per Gate 2: either `copyfrost-ui-automation` (opted in) or
   tests-only + manual handoff (opted out).
10. **Summarize.** Mark the plan done in **all three** places, or the records drift
    (early plans left their light-file status at "Planned" while PROGRESS said done):
    (a) `PROGRESS.md` — flip the table row and append a per-plan log entry (what
    changed, key decisions, anything later plans depend on); (b) `docs/plan/README.md`
    status snapshot; (c) the light plan file's own `**Status:**` header → `Done` /
    `Done*` with the date and a one-line note (`*` = code done, user live UI pass
    pending). `PROGRESS.md` is the authority if they ever disagree. Log fixes/gotchas
    in `docs/fixes.md` / `docs/findings.md` if the change warrants it.
11. **Commit — mandatory, and the real end of the plan.** A plan is NOT done until
    it is committed. Make ONE focused commit for THIS plan (its code + tests + its
    docs/ledger changes), only after the user's go-ahead (the project rule is: don't
    commit without explicit approval; a standing per-run go-ahead counts, honoring
    any plans the user excluded). Write a scoped message explaining the *why*;
    security-sensitive changes get their own focused commit (`CLAUDE.md` section 8). Don't
    open a PR unless asked. If you have no go-ahead yet, STOP here and ask for it;
    do not advance to the next plan on an uncommitted tree. Committing each plan as
    you finish it is also what keeps per-plan commits possible: defer them and the
    files interleave into one blob that cannot be split back apart cleanly.

### Loop

Repeat for each selected plan, honoring dependencies. **The current plan must be
committed (step 11) before the next plan starts** — never carry an uncommitted plan
into the next one. If a plan turns out blocked by an unfinished dependency or
external provisioning (e.g. a CloudKit container), skip it, note why in
`PROGRESS.md`, and move to the next eligible one (do not silently build the missing
dependency yourself; surface it per Gate 1).

---

## Plan file format

Match the existing light plans (e.g. `docs/plan/ui-16-screenshot-capture-toggle.md`).
The light plan is what Mode B produces; the `-detailed.md` is produced in Mode C
step 2.

```markdown
# <Track> <NN> · <Title>

**Track:** Feature|UI  **Order:** <NN>  **Status:** Planned  **Depends on:** <ids or none>

## Goal
What and why, in a sentence or two.

## Steps
1. ...
2. ...

## Needs
Permissions, key APIs, what it reuses. Security notes (CLAUDE.md §6) if it touches
capture/classify/crypto/entitlements.

## Find the detail
- docs/design.md §..., docs/ui-design.md §..., code paths to read

## Done when
- Concrete, checkable criteria (the review and tests verify these).
```

Naming follows the repo: `feature-NN-<slug>.md` / `ui-NN-<slug>.md` /
`fix-NN-<slug>.md`, with the `-detailed.md` sibling added during implementation.

## Writing style for docs and commits

Plain and direct (the repo's humanize rule): no em dashes in prose, no AI-tell
vocabulary (`leverage`, `seamless`, `robust` outside code, `comprehensive`,
`crucial`, `delve`, `realm`, snappy triads, "it's not just X, it's Y"). State the
point. Match the voice of the existing plans and ledger entries.
