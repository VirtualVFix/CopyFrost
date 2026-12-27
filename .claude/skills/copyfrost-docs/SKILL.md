---
name: copyfrost-docs
description: >-
  Create and update the CopyFrost documentation so it stays in sync with the code,
  on both branches: the readme, tutorial, answers and screenshots for users on main,
  and the readme, feature list, code guide, AI workflow and component pages for
  developers on dev. Use this whenever code changed and the docs must follow: after
  implementing or fixing a feature, when the user asks to "document this",
  "write/update the docs", "update the tutorial", "create component docs", "add a
  diagram", "fix the docs", "add cross-links", or as the documentation step of the
  plan loop (copyfrost-plan-loop, right before review). CopyFrost handles secrets, so
  docs must never embed real keys, tokens or clipboard content, only obviously fake
  placeholders.
---

# Documenting CopyFrost

Docs drift the moment code lands. This skill keeps them true to the code, on both
branches, in plain engineer prose. Accuracy is the whole point, so read the source
you're documenting and describe what's there. Never invent an API, a flag or a flow.

CopyFrost exists to protect secrets, so a doc never contains a real key, token or
clipboard content. An example secret is an obviously fake placeholder
(`ghp_EXAMPLE...`, `sk_live_FAKE...`).

## Step 1: Pick the reader

| Reader | Pages | Where they end up |
|---|---|---|
| Uses the app | `docs/release/README.md`, `docs/release/docs/tutorial.md`, `faq.md`, `building.md` and the pictures beside them, plus the root `SUPPORT.md` and `PRIVACY.md` | `main` |
| Works on the app | The root `README.md`, `docs/README.md`, `docs/features-copyfrost.md`, `docs/engineering/`, `docs/components/`, `docs/design.md`, `docs/ui-design.md` | `dev` |

A change to what people see or do updates both. `docs/engineering/branches.md` says how
the pages get to `main`. Pages for users never mention Debug features, AI tools or
internal names. `docs/engineering/local-history.md` goes to both branches, with marks
around the parts for developers.

## Step 2: Find what changed

Start from the diff, not from memory:

```bash
git diff dev...HEAD --stat        # or the working-tree diff of the finished change
```

| Changed | Update |
|---|---|
| A label, default, shortcut or limit | Tutorial and answers, `ui-design.md` or `local-history.md` |
| What is saved, hidden, removed or sent | The same, plus `PRIVACY.md`. The owner reads its wording first. |
| A new or removed feature, or a build flag | `features-copyfrost.md`, and `build-features.md` for a flag |
| A new folder, module or script | `engineering/code-structure.md` |
| An agent, a skill or a rule of the workflow | `engineering/ai-workflow.md`, and `copyfrost-delivery.md` for the exact rule |
| A window shown in the readme | New screenshots, see `branches.md` |
| The inside of one part | Its page in `docs/components/` |

The component pages follow `Sources/`. Update the ones the change touched, and create a
missing one only when it's needed now. Each covers the purpose, the key types, the data
flow, the security rules it upholds (section 6 of `CLAUDE.md`), what other parts use, and
its tests. Add a new page to `docs/components/README.md` or `docs/README.md`.

Plans, dated records and `docs/archive/` stay as they are. They describe their date.

## Step 3: Format

The rules for `.md` files are in the owner's Markdown rules, in the version for a
repository:

- File name `<topic>-<suffix>.md`, lowercase with hyphens. Component pages end in `-arch.md`.
- After the H1 a block of related pages: `> [storage-arch](storage-arch.md): encrypted history store and queries`. Relative links, grouped under a bold label. End every line but the last with two spaces, or GitHub joins them.
- No tag lines, no footer with a date or prompt, no `[[links]]`, no `---` between sections and no links to a heading in the same page.
- One blank line before a header and none after it.
- A language on every code block.
- Tables for reference data.
- A Mermaid diagram where a structure is easier to see than to read. Prefer `flowchart TD`, and avoid `&` between nodes.

## Step 4: Prose

Follow section 7 of `CLAUDE.md`: short sentences, plain words, no em dashes and none of the
listed filler words. Pages for users say what to do and what happens then, with the labels
exactly as the app shows them, in bold.

## Step 5: Verify

```bash
python3 -B scripts/test_docs.py
python3 -B scripts/test_build_main.py
```

They check links on both branches, format, and that the pages name every flag, agent and
skill. They can't check facts: look up every label, default, type and flow in the code. These went
wrong before:

- A label copied from an accessibility name or a spec, while the screen shows a shorter one.
- "Turn on" for something that is a choice between two options.
- A key or a click described without its condition, such as the cursor in the search field.
- A privacy promise that is wider than `PRIVACY.md`, or a list there that isn't complete.
- A link to the settings row of a feature instead of the file that decides.
- A command listed for the virtual Mac that needs a signing team.

After larger work, have the facts checked by an agent that didn't write the pages. Look
at each new picture for private data. After the commit, read the pages for `main` once in
their final form with `python3 scripts/build_main.py --out FOLDER HEAD`. It takes the files
of that commit, so edits you haven't committed are not in them.
