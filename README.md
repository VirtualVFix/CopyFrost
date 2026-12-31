# CopyFrost for developers

**Visit <https://virtualvfix.github.io/CopyFrost/>**

[![Branch: dev](https://img.shields.io/badge/branch-dev-8957e5?logo=git&logoColor=white)](docs/engineering/branches.md)
[![Version](https://img.shields.io/badge/dynamic/xml?url=https%3A%2F%2Fraw.githubusercontent.com%2FVirtualVFix%2FCopyFrost%2Fdev%2FSources%2FCopyFrostApp%2FResources%2FInfo.plist&query=%2F%2Fkey%5B.%3D%27CFBundleShortVersionString%27%5D%2Ffollowing-sibling%3A%3Astring%5B1%5D&label=version&color=blue)](Sources/CopyFrostCore/Resources/release-notes.json)
[![Last commit](https://img.shields.io/github/last-commit/VirtualVFix/CopyFrost/dev)](https://github.com/VirtualVFix/CopyFrost/commits/dev)
[![Commits](https://img.shields.io/github/commit-activity/m/VirtualVFix/CopyFrost/dev?label=commits)](https://github.com/VirtualVFix/CopyFrost/commits/dev)
[![macOS 15 or later](https://img.shields.io/badge/macOS-15%2B-black?logo=apple)](project.yml)
[![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)](Package.swift)
[![License](https://img.shields.io/github/license/VirtualVFix/CopyFrost)](LICENSE)

**Table of contents**:

> [Features](docs/features-copyfrost.md): what the app does, with the code and the build flag of each part  
> [Code structure](docs/engineering/code-structure.md): modules, folders and the way of a copy through the app  
> [Design](docs/ui/README.md): the interactive design studio, the gallery and pictures of the main screens  
> [Specifications](docs/specs): what every screen and every part has to do  
> [AI workflow](docs/engineering/ai-workflow.md): sessions, agents and skills, and how a change gets into `dev`  
> [Branches](docs/engineering/branches.md): what goes on `dev` and `main`, and the check of every commit  
> [The virtual Mac](docs/engineering/copyfrost-tart.md): where the app is built and tested  
> [Build features](docs/engineering/build-features.md): the flags, and how to add one  
> [All documents](docs/README.md): every guide, sorted by topic  
> [Open work](TODO.md): what is left before the first release, and later  
> [README on main](https://github.com/VirtualVFix/CopyFrost/blob/main/README.md): the pages for people who use the app  
> [Website source and build](website/README.md): the webpage, its tour, films and songs, and how to change, rebuild and publish them

CopyFrost is an open source clipboard manager for macOS 15 and later. It lives in the menu bar, encrypts the contents of what it saves and keeps them on the Mac. This branch holds the work: the app with its debug code, all tests, the design, the specifications and the notes.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/release/docs/images/history-dark.webp">
    <img src="docs/release/docs/images/history-light.webp" alt="Three views of the same history: the list with Swift code in the preview pane, the list with a Markdown note opened by Space, and the Quick strip with a code card selected">
  </picture>
</p>

## Branches
| Branch | Holds | How it changes |
|---|---|---|
| `dev` | Everything for development | Finished changes are merged into it |
| `main` | The app as a Release build ships it, and the pages for users | Only `scripts/build_main.py` writes it, from `dev` |
| `site` | The [website](https://virtualvfix.github.io/CopyFrost/): its webpages, pictures and films | Only `scripts/site.py publish` writes it. A push puts it online. |

The user pages of `main` are kept in [docs/release](docs/release). [Branches](docs/engineering/branches.md) explains the split, the check of every commit and how a release branch is made.

## Set up
1. Install Xcode and XcodeGen (`brew install xcodegen`). The tested versions are Xcode 26.3, Swift 6.2.4 and XcodeGen 2.46.0. The packages need Swift tools 6.1 or later.
2. Clone the repository and switch to `dev`.
3. Set your noreply address and install the hooks, as [Set up a Mac](docs/engineering/branches.md) shows. The hooks stop private data, keys and other licenses before they get into a commit, and a commit with another mail address.
4. Copy `.env.example` to `.env`. It holds the [feature flags](docs/engineering/build-features.md) and your signing team. Never commit it.

### VS Code
The repository has tasks, debug settings and recommended extensions in `.vscode`. After the steps above:

1. Open the folder in VS Code and install the recommended **Swift** extension (`swiftlang.swift-vscode`). It brings the LLDB debugger with it.
2. Create `.vscode/settings.json` with the lines below, so the extension doesn't add debug settings of its own. Git ignores this file.

   ```json
   {
     "swift.autoGenerateLaunchConfigurations": false,
     "swift.buildArguments": ["--build-tests"],
     "files.exclude": { "**/.build": true, "**/.swiftpm": true }
   }
   ```
3. Run `make dev-cert` once. It creates a local signing certificate. The debugger needs it, and macOS doesn't have to ask for the Keychain again after every build.

| To do this | Use |
|---|---|
| Build | **⇧⌘B**, which runs `make build` |
| Run all tests | **Terminal → Run Task → make: test** |
| Run or debug one test | The Testing sidebar |
| Debug the app | **F5** with **Run (Debug, standalone · no transform service)** |
| Anything else | **Terminal → Run Task** |

The tasks call `make`, so they follow the flags in `.env`. The Testing sidebar builds without `make` and uses the default flags.

All of this runs on the Mac where VS Code is open. The app then reads your real clipboard and keeps a history there, so use a second macOS account. The checks that count for a change run in the virtual Mac, and AI tools use nothing else.

## Build and test
The checks of a change run in a virtual Mac with made-up data, not on the Mac you work on. The scripts queue for it by themselves:

```sh
python3 -B scripts/guest_check.py unit --tree . --filter ClipStoreExpiryTests
python3 -B scripts/guest_check.py build --tree .
python3 -B scripts/guest_check.py ui --tree . --only HistoryPanelSmokeTests
python3 -B scripts/guest_check.py full --tree .
```

[The guest runbook](docs/engineering/copyfrost-tart.md) describes the virtual Mac, and [guest verification](docs/engineering/copyfrost-tests.md) the test suites. Inside it the plain commands work too:

| Command | Result |
|---|---|
| `make test` | All package tests |
| `make run` | The app without a bundle, for a quick look |
| `make app`, `make app-release` | The app in Debug or Release |
| `make help` | The full list |

Signed builds need a Mac with your Apple developer team, never the virtual one. `make app-signed` builds the sandboxed app that custom transforms need, and `make archive` the archive for the App Store. [Signed builds](docs/engineering/signed-build.md) has the steps.

The scripts and documents have checks of their own that run anywhere:

```sh
python3 -B scripts/test_docs.py
python3 -B scripts/test_build_main.py
python3 -B scripts/test_check_commits.py
python3 -B scripts/test_build_flags.py
```

## Rules that always hold
- Read the types on the clipboard first and skip concealed, transient and autogenerated copies. Only then read the content.
- Never log what somebody copied, never send it anywhere, and test with made-up data only.
- The design comes first. Every screen is in the [design studio](docs/ui/README.md), and its behavior in the [specifications](docs/specs). A design fault is fixed there and in the app in the same change.
- A new optional feature gets a [build flag](docs/engineering/build-features.md).
- Write the failing test before the code.
- Commit with `TZ=UTC git commit`, one change with its tests and docs per commit.

The full rules are in [CLAUDE.md](CLAUDE.md) and [AGENTS.md](AGENTS.md), for people and for AI tools.

## Look at the design
The design studio shows every screen of the app as a working page with made-up data. Click through a screen, or choose **Inspect** and select a control to see its behavior, size and colors, and the specification, code and tests behind it.

<p align="center">
  <a href="docs/ui/README.md">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="docs/ui/assets/studio/studio-dark.webp">
      <img src="docs/ui/assets/studio/studio-light.webp" alt="The design studio: a list of screens on the left, the History window on a desktop in the middle, and the workflow of its selected Transform button on the right">
    </picture>
  </a>
</p>

GitHub shows HTML files as text, so open them from your clone in a browser. The pages need no server:

```sh
open docs/ui/gallery.html
```

| Page | Shows |
|---|---|
| `docs/ui/gallery.html` | The way in to all design pages |
| `docs/ui/studio.html` | The studio |
| `docs/ui/copyfrost.html` | The app icons, the wallpapers and the menu bar symbols |
| `docs/ui/compare.html` | The design next to the real app. It's too large for the repository, and [its guide](docs/ui/frost/README.md) explains how to make it. |

[Design](docs/ui/README.md) describes each page, with pictures of the main screens.

## License
CopyFrost is licensed under the [GNU GPL v3 or later](LICENSE). [NOTICE](NOTICE) names the two bundled libraries, which keep their MIT licenses. The App Store version is published by the copyright holder under [separate terms](LICENSE-APPSTORE.md).
