# Native macOS UI tests

The target already exists in `project.yml`. Regenerate the project with XcodeGen inside the verified guest. For the exact command, guard conditions and result checks, use [the native guest procedure](../../../../docs/engineering/copyfrost-tests.md).

- `Tests/CopyFrostUITests` contains SwiftPM library tests with injected state and no dependency on a live clipboard. Prefer these for logic and cancellation.
- `UITestHost/main.swift` hosts the production history panel over an ephemeral store and two synthetic rows. The separate `CopyFrostNativeUITests` target in `UITests/` drives it. It has a dedicated identifier, no product history and no live capture. Keep it outside the shipping app and archive.
- `scripts/test-native-ui.sh` selects a specific test and `scripts/native_ui_result.py` checks the result tree and summary. If coverage changes, update the selection and expected cases together. Test failure, missing results, zero passes or any skip must fail verification.
- Test the actual status item, permissions, vault, shortcuts and external paste destination separately via `copyfrost-ui-automation` in the headless guest. Never launch the app on the user's Mac for these checks.
