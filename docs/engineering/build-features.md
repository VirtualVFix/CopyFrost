# CopyFrost build feature specification

The [studio](../ui/studio.html#telemetry) simulates build configurations. The [flag list](../ui/studio/build-flags.json) defines the proposed conditions. These switches belong to the design tool and build configuration. They are never end-user preferences in CopyFrost.

| Feature | Proposed Swift condition | Default Release | Debug preview |
| --- | --- | --- | --- |
| New Filter | `COPYFROST_NEW_FILTER` | Excluded | Included |
| New Transform | `COPYFROST_NEW_TRANSFORM` | Excluded | Included |
| Send Feedback | `COPYFROST_FEEDBACK` | Excluded | Included |
| Report a Bug | `COPYFROST_BUG_REPORT` | Excluded | Included |
| Telemetry | `DEBUG && COPYFROST_TELEMETRY` | Forbidden | Included, collection off |
| Developer Code editor and tests | `DEBUG && COPYFROST_CODE_TOOLS` | Forbidden | Included when its editor is available |

Choose **Debug** or **Release** above the studio canvas. Toggle individual features, then choose **Apply preview**. Each profile remembers its choices for this page session. Applying changes resets the sample. Debug labels belong to Debug previews only. Suggest a Feature has no condition of its own. All three contact forms stay hidden in Release until the owner gives an address, and opting in to a form previews a build made after that. The forms hand the reviewed text to Mail or the browser, so no network entitlement is needed.

## Native implementation contract

Set explicit compilation conditions for each participating Swift target and build system. A missing flag excludes the corresponding capability. Use conditional compilation around the dedicated implementation and every entry point, including Settings search, menus, keyboard actions, command dispatch, deep links, setup and related views. Exclude feature-specific targets, resources, strings, form endpoints and dependencies from packaging when absent. Shared dependencies stay available to other included features.

Preserve saved definitions when authoring is absent. People can still edit, rename, disable and delete custom filters and transforms they already saved, so the editor stays in Release while every way to start a new one is excluded. Built-in filters and transforms, pinning and existing permitted actions remain usable. A disabled creator cannot start a new draft through a shortcut or indirect navigation. Code authoring requires Debug even with a creator enabled. Excluding bug reports also excludes their diagnostic attachment path. Telemetry totals never become attachments. A Debug build still requires a separate collection opt-in. Changing runtime defaults cannot restore an excluded capability.

## Required native evidence

For an authorized build, record the effective compiler conditions, input manifest and packaged product identity. Compare default Release, each of the four independent Release opt-ins, all four together, and Debug with each flag disabled. Confirm that forbidden Debug capabilities cannot be included in Release even when their individual condition is requested. Compare compiled sources, linked components, resource inventory and exposed actions. Check positive controls and alternate entry points in each case. Symbol stripping or a missing control alone cannot prove exclusion. Record an unresolved check until the relevant product build and behavior are verified. No native build is performed by the studio.
