# Build CopyFrost with the local transform service

The Release editor offers **Steps**. The **Code** editor and its tests are available only in Debug. Custom transform execution uses a separate sandboxed process. The app asks macOS to start it on demand for Run test or for an eligible custom transform. The helper can disappear between runs. It is local to the Mac running CopyFrost. It has no server, launch agent, network permission or separate installer. See [Apple’s XPC overview](https://developer.apple.com/documentation/XPC).

## Which build supports custom recipes?

| Entry point | What it produces | Custom recipes |
|---|---|---|
| `make run`, `make run-signed`, SwiftPM or the standalone VS Code launch profiles | A command-line executable. A local development signature can keep its identity stable. | Unavailable. No embedded service. |
| `make app` or `make app-release` with no team | A compilation check with signing disabled. | Unavailable. |
| `make run-app-local` | The Release app without a team, installed in `/Applications` and opened, to try a first start. It has no sandbox. `make reset-app-local` deletes its history, settings and key after a question. | Unavailable. |
| `make app-signed` | The Xcode Release app, checked against the selected Apple team. | Requires valid signing, the expected entitlements and a successful service connection. |
| `make run-app-signed` | The same build, followed by opening the checked bundle. | Verify with a sample below. |
| `make archive` | The signed Release archive for App Store Connect, with the same checks. | Same as `make app-signed`. |
| CopyFrostUITestHost | Synthetic interface fixtures with a separate bundle identifier. | The missing-service example is intentional. |

Built-in transforms such as Trim whitespace and URL decode run locally in the app. A service failure keeps a custom draft open, clears the current test result and prevents saving untested changes. The interpreter is never loaded into the main app as a fallback.

## Build and open the correct app

Use a development Mac provisioned for both identifiers. Keep the existing signing team and Keychain group when upgrading. A different signing identity may lack access to the existing encryption key. Verify in a disposable macOS account with sample data before opening an existing vault. Keep the previous app and a recoverable backup. Never accept a key reset just to test a transform.

1. Install Xcode, its command-line tools and XcodeGen. Select the Xcode installation and add the Apple Developer account to Xcode.
2. Use the same team for the application and service. The team must be able to sign the existing identifiers and the app’s Keychain group. For Xcode setup, see [assigning targets to a team](https://developer.apple.com/documentation/xcode/preparing-your-app-for-distribution).
3. Quit any standalone CopyFrostApp process and earlier copies of CopyFrost. From the project folder run this command, replacing the placeholder with your ten-character team ID.

```sh
make run-app-signed DEVELOPMENT_TEAM=YOUR_TEAM_ID
```

For a build without launching, use `make app-signed DEVELOPMENT_TEAM=YOUR_TEAM_ID`. You can store just the team ID as `DEVELOPMENT_TEAM=YOUR_TEAM_ID` in the ignored local `.env` file. Keep any existing preferences in that file. Do not put keys or certificates in the repository.

The target regenerates the Xcode project, builds and checks this product.

```text
.build/CopyFrostSigned/Build/Products/Release/CopyFrost.app
└── Contents
    └── XPCServices
        └── CopyFrostTransformService.xpc
```

In VS Code, choose **Tasks → Run Task → make: run-app-signed** after setting the local team. For the manual Xcode route, run `make project`, open `CopyFrost.xcodeproj`, and choose the same Team under **Signing & Capabilities** on **CopyFrost** and **CopyFrostTransformService**. Select the **CopyFrost** scheme and **My Mac**, then use **Product → Run**. Regenerating the project replaces manual project edits. The make targets pass the team as a build setting.

## Archive for the App Store

Archive with `make archive`, not with **Product → Archive**. Xcode does not read `.env`, so its archive would contain the default features and not the ones you chose.

1. Set `DEVELOPMENT_TEAM` and the feature flags in `.env`. See [build features](build-features.md).
2. Run `make archive`. It writes `.build/CopyFrostArchive/CopyFrost.xcarchive`.
3. Read the last line. It names the optional features inside the archive.
4. Open the archive in Xcode's Organizer and choose **Distribute App**.

## Verify the result

The check needs a custom transform, because built-in transforms never start the service. A default Release build has no **New transform**. Add it to the check build with `make run-app-signed COPYFROST_NEW_TRANSFORM=1 DEVELOPMENT_TEAM=YOUR_TEAM_ID`, or edit a custom transform that the Mac already holds.

Use **Settings → Transforms → Pinned → New transform**. Use **Steps**, give the draft a unique name and keep **Trim spaces** as the only step. Enter a sample with spaces on both sides of `hello`. Choose **Run test**. The result should be `hello`. Cancel to discard the example. Opening Settings by itself does not need to start the service.

For the Code editor, use the same signed Xcode targets with the Debug configuration. Code is labeled **Debug**. The filter editor’s code example evaluates a sample separately and cannot install a live filter program.

The static checker verifies the package layout, executable permissions and both signatures against the selected team and identifiers. It checks App Sandbox on every architecture, requires one Keychain group consistent with the signed app identifier, and checks the helper’s limited entitlement keys. It cannot determine whether an older installation used the same Keychain group. It neither looks up signing identities nor launches the app. To check a separate, already-built copy, run it against that bundle.

```sh
/usr/bin/python3 -I -B scripts/check-transform-app.py /path/to/CopyFrost.app YOUR_TEAM_ID
```

| What you see | Next check |
|---|---|
| Unavailable in this build | Confirm the launched program is the executable inside `CopyFrost.app`. A standalone executable cannot start an embedded XPC service. |
| Missing transform helper | Regenerate the project from the current `project.yml` and rebuild the entire app. Keep the service in `Contents/XPCServices`. |
| Signature or sandbox mismatch | In Xcode check the signing team and provisioning for both targets. Preserve App Sandbox and the original app Keychain group. The helper allows only sandboxing and the required signing identity metadata. |
| Helper did not respond | Try the same sample once after reopening the checked app. If it persists, record the app version, architecture, macOS version and error category. Omit clipboard contents, recipe source and signing credentials. |
| Recipe error with a line number | Review the indicated step or code. Changing the sample or source requires another successful test. |

Both peers enforce [XPC code signing requirements](https://developer.apple.com/documentation/foundation/nsxpcconnection/setcodesigningrequirement%28_%3A%29) before exchanging a recipe. A static pass cannot prove a real invocation. A signed-device run must still verify execution, timeout, cancellation, recovery and vault continuity. See the [device checklist](copyfrost-device-checks.md).
