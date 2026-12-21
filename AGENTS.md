# CopyNest

Read `CLAUDE.md` for the Swift project rules, privacy model and build targets. Use `docs/engineering/copynest-delivery.md` for an assigned change and `docs/engineering/copynest-tart.md` for tests. The brief and handoff forms live in `docs/prompts/copynest-delivery.md`.

- Work on scoped branches from Swift `main`. Preserve the user's uncommitted changes. The `rust` branch is separate. Its product notes may inform a scoped acceptance case. Do not mix histories or change the visual design.
- Keep clipboard capture and policy in CopyNestCore, native views in CopyNestUI and application wiring in CopyNestApp. Preserve macOS 15 compatibility and all three community exclusion markers. A protected write must include its metadata. Never log clipboard contents.
- Supported UI languages are English (en), German (de), Japanese (ja), French (fr), Spanish (es), Simplified Chinese (zh-Hans), Korean (ko) and Russian (ru). Develop and review in English by default. Translate only the specific surfaces and languages the user explicitly requests. The wizard translations in the design do not expand future work to every language.
- For assigned implementation steps use `copynest-step`. The manager owns integration, shared state and the guest queue. Curators own isolated tasks. Match reviewed and tested inputs. Only delegate when authorized. Status or planning requests do not start an implementation team.
- Use `copynest-tart` and `scripts/copynest-vm start` for an authorized run. This starts only the CopyNest guest, headless. Keep the host, clean base and other project's guest out of development execution. Stop only the guest started by this job.
- Require actual Swift package test counts and desktop evidence for UI claims. Record unresolved signing, hardware and platform checks separately. Preserve the MIT notices for GRDB and KeyboardShortcuts.
- Do not infer publication authority from a handoff. Preserve held work and report missing evidence. Ask the owner only through the interactive UI for decisions or approvals that are genuinely needed.
