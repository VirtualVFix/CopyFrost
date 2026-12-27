# Build and test CopyFrost

**Related**:

> [README](../README.md): what CopyFrost is  
> [Local history](engineering/local-history.md): what the app keeps and when it removes it  
> [Developer README](https://github.com/VirtualVFix/CopyFrost/blob/dev/README.md): design, specifications and the development workflow, on the dev branch

You need a Mac and a few free tools to build CopyFrost. An Apple Developer account is only needed for a signed app.

## Links
- [Xcode](https://developer.apple.com/xcode/)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)

## What you need
| Tool | Version |
|---|---|
| macOS | 15.6 or later, because Xcode 26.3 needs it. The app itself runs on macOS 15. |
| Xcode | 26.3 is the version it's tested with. The packages need Swift tools 6.1 or later. |
| XcodeGen | 2.46.0 is the version it's tested with. Install it with `brew install xcodegen`. |

## Get the source
```sh
git clone https://github.com/VirtualVFix/CopyFrost.git
cd CopyFrost
```

## Run the tests
```sh
make test
```

The tests use made-up data and a clipboard and database of their own. `make build` compiles the code without testing it, and `make help` lists all commands.

## Build the app
| Command | Result |
|---|---|
| `make app-release` | The Release app, without a signature unless `.env` has your team ID. Good for checking that everything compiles. |
| `make app-signed DEVELOPMENT_TEAM=YOUR_TEAM_ID` | The signed app in its sandbox |
| `make run-app-signed DEVELOPMENT_TEAM=YOUR_TEAM_ID` | The same, and opens it |
| `make open` | Creates the Xcode project and opens it. Use the **CopyFrost** scheme. To sign there, choose your team under **Signing & Capabilities**. |

The signed app is at `.build/CopyFrostSigned/Build/Products/Release/CopyFrost.app`. To save typing, copy `.env.example` to `.env`, remove the `#` before `DEVELOPMENT_TEAM` and put your team ID there. Git ignores that file.

Without a signature the Secure Enclave can't protect the key, so the app keeps it in the Keychain only. Custom transforms, which run in a separate sandboxed service, don't work either. This version has no way to create them, so that matters only if you have some already.

## Use VS Code
1. Install the **Swift** extension (`swiftlang.swift-vscode`). It brings the LLDB debugger with it.
2. Open the CopyFrost folder. The extension reads `Package.swift` and shows the tests in the Testing sidebar.
3. Run the `make` commands from this page in the terminal of VS Code.

The [`dev` branch](https://github.com/VirtualVFix/CopyFrost/blob/dev/README.md) has ready tasks and debug settings for VS Code.

## Try it safely
- Use a second macOS account or a virtual machine, and made-up data.
- Keep the same signing team. A build with another team may not be able to read the history of the one before.
- Keep `Package.resolved`, so you build with the tested versions of the libraries.

## Where the code is
| Path | What it does |
|---|---|
| [Sources/CopyFrostCore](../Sources/CopyFrostCore) | Saves copies, recognizes secrets, encrypts, stores, searches and transforms |
| [Sources/CopyFrostUI](../Sources/CopyFrostUI) | The menu, History, previews, setup and Settings |
| [Sources/CopyFrostApp](../Sources/CopyFrostApp) | Starts the app and connects the parts |
| [Sources/CopyFrostTransformService](../Sources/CopyFrostTransformService) | The sandboxed service for custom transforms |
| [Tests](../Tests) | The package tests |
| [project.yml](../project.yml) | The source of the Xcode project. Edit this file and not the generated project. |

This branch is made from `dev` for each version, so changes start there. The [developer README](https://github.com/VirtualVFix/CopyFrost/blob/dev/README.md) explains how.
