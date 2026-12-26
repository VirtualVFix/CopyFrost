# CopyFrost build feature specification

The [studio](../ui/studio.html#telemetry) simulates build configurations. The [flag list](../ui/studio/build-flags.json) defines the proposed conditions. These switches belong to the design tool and build configuration. They are never end-user preferences in CopyFrost.

| Feature | Proposed Swift condition | Default Release | Debug preview |
| --- | --- | --- | --- |
| New Filter | `COPYFROST_NEW_FILTER` | Excluded | Included |
| New Transform | `COPYFROST_NEW_TRANSFORM` | Excluded | Included |
| Send Feedback | `COPYFROST_FEEDBACK` | Excluded | Included |
| Report a Bug | `COPYFROST_BUG_REPORT` | Excluded | Included |
| Suggest a Feature | `COPYFROST_FEATURE_REQUEST` | Excluded | Included |
| Logs page in Settings | `COPYFROST_LOGS` | Excluded | Included |
| Automatic paste | `COPYFROST_AUTO_PASTE` | Included | Included |
| Telemetry | `DEBUG && COPYFROST_TELEMETRY` | Forbidden | Included, collection off |
| Developer Code editor and tests | `DEBUG && COPYFROST_CODE_TOOLS` | Forbidden | Included when its editor is available |

Choose **Debug** or **Release** above the studio canvas. Toggle individual features, then choose **Apply preview**. Each profile remembers its choices for this page session. Applying changes resets the sample. Debug labels belong to Debug previews only. All three contact forms stay hidden in Release until the owner gives an address, and opting in to a form previews a build made after that. The forms hand the reviewed text to Mail or the browser, so no network entitlement is needed.

## Choose the features of a build

Copy `.env.example` to `.env`. It lists all nine flags. The Makefile reads `.env` for every target.

| Value | Debug build | Release build |
| --- | --- | --- |
| `debug` or empty | Included | Excluded |
| `1` | Included | Included, but never Telemetry or the Code editor |
| `0` | Excluded | Excluded |

Automatic paste is the one feature that an empty value keeps in Release. The flag exists in case App Review rejects the key press. With `0` the app has no switch for it, no Accessibility row and no code that asks for the permission or presses a key, and every pick copies. The package tests pass in both forms, so repeat them with `scripts/guest_check.py unit --off COPYFROST_AUTO_PASTE` after a change to delivery. The native UI tests expect the default flags.

Any other value or an unknown `COPYFROST_` name stops make. For one build put the value after make, for example `make app-release COPYFROST_LOGS=1`. A value in front of `make` loses to `.env`.

Plain `swift build` and builds started inside Xcode do not read `.env` and use the defaults. Archive with `make archive`, see [the signed build](signed-build.md).

`make app`, `app-release`, `app-signed` and `archive` end with one line that names the optional features inside the build. A Release build that differs from the default starts that line with WARNING and says what was added or left out. Before a release, read the line and compare it with what the owner wants to ship.

## Rules for flags

- A new optional feature gets its own flag. Add it in the same change to `Package.swift`, `project.yml`, `Makefile`, `.env.example`, `scripts/check-build-flags.py`, `docs/ui/studio/build-flags.json` and the table above. `python3 -B scripts/test_build_flags.py` fails when a list is missing a name.
- `.env` is never committed, printed or sent anywhere. `.env.example` holds only defaults and placeholders.
- A Debug-only feature also stays behind `#if DEBUG` in the source.

## Native implementation contract

Set explicit compilation conditions for each participating Swift target and build system. A missing flag excludes the corresponding capability. Use conditional compilation around the dedicated implementation and every entry point, including Settings search, menus, keyboard actions, command dispatch, deep links, setup and related views. Exclude feature-specific targets, resources, strings, form endpoints and dependencies from packaging when absent. Shared dependencies stay available to other included features.

Preserve saved definitions when authoring is absent. People can still edit, rename, disable and delete custom filters and transforms they already saved, so the editor stays in Release while every way to start a new one is excluded. Built-in filters and transforms, pinning and existing permitted actions remain usable. A disabled creator cannot start a new draft through a shortcut or indirect navigation. Code authoring requires Debug even with a creator enabled. Excluding bug reports also excludes their diagnostic attachment path. Excluding Logs removes the Settings page, its search results and the links to it from notices. The app still writes its local log with the same limits, and a bug report can still attach a sample. Telemetry totals never become attachments. A Debug build still requires a separate collection opt-in. Changing runtime defaults cannot restore an excluded capability.

## Required native evidence

For an authorized build, record the effective compiler conditions, input manifest and packaged product identity. Compare default Release, each of the six independent Release opt-ins, all six together, Release without automatic paste, and Debug with each flag disabled. Confirm that forbidden Debug capabilities cannot be included in Release even when their individual condition is requested. Compare compiled sources, linked components, resource inventory and exposed actions. Check positive controls and alternate entry points in each case. Symbol stripping or a missing control alone cannot prove exclusion. Record an unresolved check until the relevant product build and behavior are verified. No native build is performed by the studio.
