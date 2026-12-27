# Code structure

**Related**:

> [Features](../features-copyfrost.md): which feature lives where  
> [design](../design.md): platform, capture, security and storage  
> [Component docs](../components/README.md): one part in detail

CopyFrost is a Swift package with three libraries and an app. XcodeGen wraps the app into a signed bundle. This page shows where things are and how a copy gets from the clipboard into History and back.

## Links
**Internal**:

- [Package.swift](../../Package.swift): libraries, app and package tests
- [project.yml](../../project.yml): app bundle, transform service, UI test host and UI tests
- [Makefile](../../Makefile): every build command

## Modules
```mermaid
flowchart TD
    App["CopyFrostApp<br/>starts the app and connects the parts"]
    UI["CopyFrostUI<br/>menu, History, preview, setup, Settings"]
    Core["CopyFrostCore<br/>capture, classifier, security, storage, transforms"]
    Service["CopyFrostTransformService<br/>sandboxed XPC service"]
    Runtime["CopyFrostTransformRuntime<br/>reads and runs recipes"]
    App --> UI
    App --> Core
    UI --> Core
    Core -. "custom transforms, over XPC" .-> Service
    Service --> Runtime
    Runtime --> Core
```

| Module | Rule |
|---|---|
| [CopyFrostCore](../../Sources/CopyFrostCore) | Decides what is saved, hidden, removed and pasted. It imports no UI, so every decision can be tested without a window. |
| [CopyFrostUI](../../Sources/CopyFrostUI) | Shows things and passes on what the person does. It holds no security policy. |
| [CopyFrostApp](../../Sources/CopyFrostApp) | `AppDelegate` and its extensions own the lifecycle, the key, the database and the windows. |
| [CopyFrostTransformService](../../Sources/CopyFrostTransformService) | Runs custom transforms in its own sandbox. The app never loads that code into itself. |

GRDB is the only library of the core, and KeyboardShortcuts the only one of the UI.

## CopyFrostCore
| Folder | Holds |
|---|---|
| `Capture` | Watching the clipboard and folders, the checks before a read, text recognition in images |
| `Classifier` | Recognizing secrets, personal details, code and other types |
| `Security` | Encryption, the key in the Keychain and the Secure Enclave, locking, masking, pasting |
| `Storage` | The database, search, expiry, order, cleanup and saved settings |
| `Files` | References to original files, and Save to File |
| `Transform` | Built-in transforms and the client of the transform service |
| `Notifications` | Notices with their actions and states |
| `Logging` | The local log. It never holds content. |
| `Models` | Records, settings, filters and shortcuts |
| `Updates`, `About` | Release notes and licenses |
| `Debug` | Usage counts for Debug builds |
| `Sync` | Left over from a plan for sync. Nothing uses it to send data. |

## CopyFrostUI
| Folder | Holds |
|---|---|
| `Panel` | History, rows, the preview pane, Quick strip, the lock view, delete and cleanup dialogs |
| `Settings` | Every page of Settings and its search |
| `Setup` | The setup guide and the What's New tour |
| `MenuBar` | The menu, the menu bar icon and its animations |
| `Preview`, `Media` | Reading and editing text, and images, PDFs, video and audio |
| `Transforms` | The transform editor, the review and the rules by app |
| `Support`, `About`, `Updates` | Help, forms, About and release notes |
| `Hotkey`, `LoginItem`, `Security`, `Notifications` | Shortcuts, start at login, protection from recording, notices |
| `Components`, `Brand` | Shared controls, colors and artwork |

## The way of a copy
```mermaid
flowchart TD
    Poll["PasteboardPoller sees a new change count"]
    Allowed{"Saving allowed?<br/>setup done, not paused,<br/>not locked, not full"}
    Types{"Marked as confidential,<br/>or from an ignored app?"}
    Read["Read the content once"]
    Classify["Classifier: secret, personal, code, link, ..."]
    Seal["CryptoBox encrypts the content"]
    Store["ClipStore saves it or moves the same item to the top"]
    Index["SearchIndex, in memory, without secrets"]
    Show["History, menu and Quick strip"]
    Skip["Nothing is read or saved"]
    Poll --> Allowed
    Allowed -- no --> Skip
    Allowed -- yes --> Types
    Types -- yes --> Skip
    Types -- no --> Read
    Read --> Classify
    Classify --> Seal
    Seal --> Store
    Store --> Index
    Index --> Show
```

The order matters: types and source are checked before any content is read. [capture-arch](../components/capture-arch.md) has every gate, and [storage-arch](../components/storage-arch.md) what happens to a repeated copy.

On the way back `AppDelegate.deliver` checks again that History is unlocked and the item is still there and unchanged. `PasteCoordinator` then checks that nothing else was copied meanwhile, marks protected items as concealed and for this Mac only, and writes the clipboard. `AutoPaster` presses ⌘V only when the person turned that on and macOS allows it. See [paste-delivery-arch](../components/paste-delivery-arch.md).

## Tests
| Path | Holds | Runs with |
|---|---|---|
| [Tests/CopyFrostCoreTests](../../Tests/CopyFrostCoreTests) | Decisions, storage, encryption, migrations | `guest_check.py unit` |
| [Tests/CopyFrostUITests](../../Tests/CopyFrostUITests) | View models, wording, layout rules | `guest_check.py unit` |
| [UITests](../../UITests) | Clicks and keys in real windows | `guest_check.py ui` |
| [UITestHost](../../UITestHost) | A separate app with made-up records for these tests and for screenshots | `guest_check.py ui` and `shots` |
| [scripts](../../scripts) | `test_*.py` for the tools themselves | `python3 -B` |

## Tools in scripts
| Script | Does |
|---|---|
| `guest_check.py` | Builds and tests a worktree in the virtual Mac and waits for its turn |
| `copyfrost-vm` | Starts and stops the virtual Mac |
| `check_commits.py` | Checks every commit for private data, keys, licenses and unlisted files |
| `build_main.py` | Makes the release branch from `dev` |
| `bump_version.py` | Raises the version in every place that holds it |
| `check_specs.py` | Checks the specifications against the studio and the code |
| `check-build-flags.py` | Reads the features out of a finished app and compares them with the expected ones |
| `test_build_flags.py` | Checks that every list knows the same feature flags |
| `test_docs.py` | Checks links and format of these documents |
