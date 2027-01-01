# CopyFrost

**Visit <https://virtualvfix.github.io/CopyFrost/>**

[![Version](https://img.shields.io/badge/dynamic/xml?url=https%3A%2F%2Fraw.githubusercontent.com%2FVirtualVFix%2FCopyFrost%2Fmain%2FSources%2FCopyFrostApp%2FResources%2FInfo.plist&query=%2F%2Fkey%5B.%3D%27CFBundleShortVersionString%27%5D%2Ffollowing-sibling%3A%3Astring%5B1%5D&label=version&color=blue)](Sources/CopyFrostCore/Resources/release-notes.json)
[![macOS 15 or later](https://img.shields.io/badge/macOS-15%2B-black?logo=apple)](docs/building.md)
[![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)](Package.swift)
[![License](https://img.shields.io/github/license/VirtualVFix/CopyFrost)](LICENSE)
[![Last commit](https://img.shields.io/github/last-commit/VirtualVFix/CopyFrost/main)](https://github.com/VirtualVFix/CopyFrost/commits/main)
[![Open issues](https://img.shields.io/github/issues/VirtualVFix/CopyFrost)](https://github.com/VirtualVFix/CopyFrost/issues)

**Table of contents**:

> [Tutorial](docs/tutorial.md): from the first start to your own shortcuts  
> [Questions and answers](docs/faq.md): short answers to common questions  
> [Privacy policy](PRIVACY.md): what the app keeps and for how long  
> [Local history](docs/engineering/local-history.md): saving, expiry and recovery in detail  
> [Support](SUPPORT.md): how to report a problem  
> [Build and test](docs/building.md): what you need, the commands and how to sign the app  
> [Developer documentation](https://github.com/VirtualVFix/CopyFrost/blob/dev/README.md): features, code, design and workflow, on the `dev` branch

CopyFrost is an open source clipboard manager for your Mac. It lives in the menu bar, keeps a history of what you copy and finds it again when you need it. The history stays on your Mac, its contents are encrypted, and the app makes no network connections.

> **Under development.** CopyFrost isn't released yet and has no download. You can [build it yourself](docs/building.md), but it isn't ready for daily use. The history and the settings can still change between versions. The [`dev` branch](https://github.com/VirtualVFix/CopyFrost/blob/dev/README.md) has more features that aren't in this version yet, and the [instructions for AI tools](https://github.com/VirtualVFix/CopyFrost/blob/dev/docs/engineering/ai-workflow.md).

## How it looks
The menu shows your recent items. You can copy, pin, protect or delete them right there.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/menu-dark.webp">
    <img src="docs/images/menu-light.webp" width="400" alt="The CopyFrost menu with five recent items, buttons for Pause, Lock and Settings, and the command Open history">
  </picture>
</p>

You choose how History opens. On the left it has the preview beside the list, here with Swift code. On the right it's a plain list, and Space opens an item in place, here a Markdown note. At the bottom is the Quick strip, one row of cards.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/history-dark.webp">
    <img src="docs/images/history-light.webp" alt="Three views of the same history: the list with Swift code in the preview pane, the list with a Markdown note opened by Space, and the Quick strip with a code card selected">
  </picture>
</p>

The pictures show the real app with made-up items.

## What it does
- **Brings back what you copied.** Open History with ⌥⌘V and pick an item with the mouse, the arrow keys or ⌘1 to ⌘9. In a long list, search for a word, or use the filters for links, images, code and other types.
- **Copies or pastes.** At first CopyFrost only copies the item you pick, and you press ⌘V. You can let it paste for you, and make one click on a row enough.
- **Shows it first.** Preview text, Markdown, code, colors, images, PDFs, video and audio before you use them.
- **Keeps what matters.** Pin an item and it stays. Everything else expires after a time you choose. Only colors have no time limit at first.
- **Protects secrets.** Keys, card numbers and most random strings of 20 characters or more are hidden, and they expire after 10 minutes. Other passwords look like ordinary text, so protect them with the shield. Copies that a password manager marks as confidential are never saved.
- **Changes the format.** Turn a copy into plain text, format JSON, sort lines or convert a color. The original stays as it is unless you replace it.
- **Leaves you in charge.** Pause saving, lock the history with ⌃⌥⌘L or ignore an app.
- **Comes in twelve languages.** English, German, Japanese, French, Spanish, Simplified and Traditional Chinese, Korean, Russian, Italian, Portuguese (Brazil) and Dutch.

## Quick start
1. Start CopyFrost and go through the setup, or choose **Skip setup**. Nothing is saved before that.
2. Copy a few things in other apps.
3. Press **⌥⌘V** and copy an item: click it and then **Copy**, press **⌘1** to **⌘9**, or go to it with the arrow keys and press **Return**.
4. Press **⌘V** where you want it.

You don't have to type anything. The search is there for a long list.

Two choices in Settings make it shorter:

| Where | Choice | What it does |
|---|---|---|
| **General → Menu & paste** | **Paste into active app** | CopyFrost presses ⌘V for you. It's off at first, and macOS asks for a permission. |
| **View → Row actions** | **Copy on click** for **History** | One click on a row is enough. It's called **Paste on click** when CopyFrost pastes for you. In the Quick strip it's on from the start. |

The [tutorial](docs/tutorial.md) shows both, and explains the rest of the app.

## Privacy in short
- No account, no analytics, no ads, no sync.
- The contents of your copies are encrypted with AES-256-GCM. The key is stored in the Keychain and doesn't leave your Mac.
- Some facts are not encrypted by CopyFrost: the type, time, size and source app of a copy, the file name of some items, the settings and the app's log.
- Detection isn't perfect. Pause saving, or ignore an app, when you need to be sure.

The [privacy policy](PRIVACY.md) has the full list. [Local history](docs/engineering/local-history.md) describes in detail what is kept, when it's removed and what happens when something goes wrong.

## For developers
This branch holds the app as it's released. The work happens on the [`dev` branch](https://github.com/VirtualVFix/CopyFrost/tree/dev). There you find:

| On `dev` | What it has |
|---|---|
| [Developer README](https://github.com/VirtualVFix/CopyFrost/blob/dev/README.md) | The way in: setup, checks and rules |
| [Documentation index](https://github.com/VirtualVFix/CopyFrost/blob/dev/docs/README.md) | Every guide, sorted by topic |
| [Features](https://github.com/VirtualVFix/CopyFrost/blob/dev/docs/features-copyfrost.md) | Each feature with its code and its build flag |
| [Code structure](https://github.com/VirtualVFix/CopyFrost/blob/dev/docs/engineering/code-structure.md) | Modules, folders and how a copy travels through the app |
| [Development workflow](https://github.com/VirtualVFix/CopyFrost/blob/dev/docs/engineering/ai-workflow.md) | How a change is planned, built and reviewed with AI tools |
| [Design](https://github.com/VirtualVFix/CopyFrost/blob/dev/docs/ui/README.md) | The interactive design studio, with pictures of the main screens |
| [Specifications](https://github.com/VirtualVFix/CopyFrost/tree/dev/docs/specs) | What each screen and each part has to do |

## License
CopyFrost is licensed under the [GNU GPL v3 or later](LICENSE). See [NOTICE](NOTICE) for the two bundled libraries, GRDB.swift and KeyboardShortcuts, which keep their MIT licenses.

The App Store version will be published by the copyright holder under [separate terms](LICENSE-APPSTORE.md).
