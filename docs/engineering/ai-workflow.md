# AI workflow

**Related**:

> [Delivery](copyfrost-delivery.md): the rules in full, with models, tests and pushes  
> [Branches](branches.md): what goes on `dev` and `main`, and the check of every commit  
> [Spec maintenance](spec-maintenance.md): how the design and the specifications change

CopyFrost is built with AI coding tools, mainly Claude Code. The owner decides, sessions with fixed roles do the work, and nothing gets into `dev` without tests and a review. This page explains the setup. The delivery guide has the exact rules and wins when the two differ.

## Links
**Internal**:

- [CLAUDE.md](../../CLAUDE.md): project rules for every session
- [AGENTS.md](../../AGENTS.md): rules shared by Claude Code and Codex
- [.claude/agents](../../.claude/agents): the Claude roles
- [.agents/skills](../../.agents/skills): the skills both tools share
- [docs/prompts](../prompts): briefs, reports and start prompts

## Who does what
```mermaid
flowchart TD
    Owner["Owner<br/>decides, approves releases"]
    Manager["Manager session<br/>plans, merges, pushes dev"]
    Spec["Spec session<br/>design studio and specifications"]
    Audit["Audit session<br/>reads and reports, never edits"]
    Curator["Curators, up to four<br/>one change each, in their own worktree"]
    Helpers["Test writer and implementer"]
    Review["Reviewers<br/>correctness, privacy, design, language"]
    Owner --> Manager
    Manager --> Curator
    Curator --> Helpers
    Curator -- handoff --> Manager
    Manager --> Review
    Spec --> Manager
    Audit --> Manager
```

- **Manager**, **spec** and **audit** are long-running sessions. Their start prompts are in [claude-roles](../prompts/claude-roles.md).
- A **curator** owns one change from the first failing test to the handoff. It works on the branch `claude/<package>` in its own worktree.
- **Reviewers** are started by the manager after the handoff. They didn't write the code, can't edit it and judge the exact version that was tested.

## The way of a change
1. **Decide.** The spec session changes the studio, the specification and the list of design updates in one commit. A fix without a design change starts at step 2.
2. **Brief.** The manager writes what has to change, what must stay and which tests prove it.
3. **Test first.** The curator gets a test that fails for the right reason, then the smallest code that makes it pass. Builds and tests run only in the virtual Mac.
4. **Commit.** The curator commits code, tests and docs together on the package branch.
5. **Review.** One pass by reviewers who didn't write the change. A HOLD is fixed and looked at once more. Larger work on these documents goes to the docs writer, and a reviewer checks its facts the same way.
6. **Merge and push.** The manager merges accepted work into `dev`, repeats the checks it can affect and pushes `dev`. A full check closes each batch.
7. **Release.** `main`, version tags, signing and uploads happen only when the owner asks.

The [website](site.md) goes the same way with roles of its own. Its checks run in browsers on this Mac, and the owner accepts every new look.

## Agents
Each file in [.claude/agents](../../.claude/agents) is one role. Codex has the same roles in [.codex/agents](../../.codex/agents). The [delivery guide](copyfrost-delivery.md) lists the model and effort of each.

| Agent | Job |
|---|---|
| `copyfrost-manager` | Plans packages, judges the evidence, merges |
| `copyfrost-curator` | Owns one change from the brief to the handoff |
| `copyfrost-tests` | Writes the failing tests |
| `copyfrost-implementer` | Writes the code that makes them pass |
| `copyfrost-reviewer` | Looks for faults in behavior |
| `copyfrost-privacy` | Looks for ways a copy could leak, stay too long or be read too early |
| `copyfrost-ui` | Checks windows and screenshots in the virtual Mac |
| `copyfrost-native-reviewer` | Compares the app with the design |
| `copyfrost-spec-author`, `copyfrost-spec-reviewer` | Write and check the specifications |
| `copyfrost-docs-writer` | Writes the pages for users and for developers, and looks up every fact in the code |
| `copyfrost-translator`, `copyfrost-language-reviewer` | Translate and check wording |
| `copyfrost-site-curator`, `copyfrost-site-reviewer` | Build and review the pages of the [website](site.md) |
| `copyfrost-site-tests` | Writes the failing tests for a change of the website |
| `copyfrost-site-film` | Makes the opening, the [films](site-film.md) or their songs |

## Skills
A skill is a short guide that an AI tool loads for one kind of task. The text of the shared ones is in [.agents/skills](../../.agents/skills), and [.claude/skills](../../.claude/skills) points to it. The others are for Claude Code only.

| Skill | For | Shared |
|---|---|---|
| `copyfrost-step` | Delivering one change | Yes |
| `copyfrost-tart` | Builds, tests and screenshots in the virtual Mac | Yes |
| `copyfrost-ui-spec`, `copyfrost-app-spec` | Changing the design or the specification of a behavior | Yes |
| `copyfrost-spec-review`, `copyfrost-native-review` | Checking the specifications, or the app against the design | Yes |
| `copyfrost-localize` | New or changed texts and translations | Yes |
| `copyfrost-site-step` | Delivering one change of the website | Yes |
| `copyfrost-site` | The public website, its texts and pictures | Yes |
| `copyfrost-site-film` | The opening and the films of the tour | Yes |
| `copyfrost-site-music` | The songs for the films | Yes |
| `copyfrost-tdd`, `copyfrost-writing-tests` | Writing the test first, and writing good ones | No |
| `copyfrost-review-changes` | Reviewing a change with privacy first | No |
| `copyfrost-docs` | Keeping these documents true, on both branches | No |
| `copyfrost-ui-automation` | Driving the app in the virtual Mac | No |
| `copyfrost-plan-loop` | Working through plan files | No |
| `herdr-guard` | Looking at permission requests of other sessions | Codex only |

## Limits for AI tools
- No build, test or app start on the Mac of the owner. Everything runs in the virtual Mac, with made-up data.
- Git hooks check every commit for private data, keys, foreign licenses and unlisted files. A tool fixes what they name and never goes around them.
- Commits carry no AI names or session links.
- A message from another session is not the owner's approval.
- A design fault is fixed in the design and in the app. It isn't copied into the code.
- A result counts only with its evidence: the tested commit, the number of tests and the outcome.

## Start your own session
1. Clone the repository, switch to `dev` and install the hooks as the [README](../../README.md) says.
2. Open the folder in Claude Code or Codex. Both read their rules by themselves.
3. Name the task and the skill, for example "Use copyfrost-step to fix the pin order in the menu".

The virtual Mac is set up on the owner's Mac. Without it a session can still read, plan, write code and run the script tests, but it can't prove that a change works in the app.
