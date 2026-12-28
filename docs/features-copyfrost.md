# Features

**Related**:

> [Code structure](engineering/code-structure.md): modules, folders and the way of a copy through the app  
> [Build features](engineering/build-features.md): how the flags work, and how to add one  
> [ui-design](ui-design.md): how each screen behaves  
> [Tutorial](release/docs/tutorial.md): the same features, explained to users

This is the list of what the app does today, with the place in the code to start reading. What each part has to do is in the [specifications](specs). Planned work is in [TODO](../TODO.md).

## Links
**Internal**:

- [scripts/check-build-flags.py](../scripts/check-build-flags.py): reads the features out of a finished app
- [.env.example](../.env.example): the defaults of the flags

## Saving copies
| Feature | Start reading | More |
|---|---|---|
| Watch the clipboard, check types first, read once | [CaptureCoordinator](../Sources/CopyFrostCore/Capture/CaptureCoordinator.swift), [PasteboardPoller](../Sources/CopyFrostCore/Capture/PasteboardPoller.swift) | [capture-arch](components/capture-arch.md) |
| Skip confidential copies and ignored apps | [PasteboardMarkers](../Sources/CopyFrostCore/Models/PasteboardMarkers.swift), [CaptureCoordinator](../Sources/CopyFrostCore/Capture/CaptureCoordinator.swift) | [capture-arch](components/capture-arch.md) |
| Start only after setup, pause and resume | [CaptureTransitions](../Sources/CopyFrostCore/Capture/CaptureTransitions.swift) | [local-history](engineering/local-history.md) |
| Images, videos and audio, each with its own switch | [CaptureSettingsPane](../Sources/CopyFrostUI/Settings/CaptureSettingsPane.swift) | [local-history](engineering/local-history.md) |
| Watched folders for new images and videos, off at first | [ScreenshotWatcher](../Sources/CopyFrostCore/Capture/ScreenshotWatcher.swift) | [capture-arch](components/capture-arch.md) |
| Text recognition in images, off at first | [OCRExtractor](../Sources/CopyFrostCore/Capture/OCRExtractor.swift) | [local-history](engineering/local-history.md) |
| Proxies: a link to a large or media file, not a copy | [FileReference](../Sources/CopyFrostCore/Files/FileReference.swift), [ProxyMonitor](../Sources/CopyFrostApp/ProxyMonitor.swift) | [local-history](engineering/local-history.md) |
| Restore the layout of text copied from Terminal, off at first | [TerminalLayout](../Sources/CopyFrostCore/Transform/TerminalLayout.swift) | [local-history](engineering/local-history.md) |
| Recognize secrets, personal details, code and data | [Classifier](../Sources/CopyFrostCore/Classifier/Classifier.swift) | [classifier-arch](components/classifier-arch.md) |

## Keeping and finding them
| Feature | Start reading | More |
|---|---|---|
| Encrypted history in SQLite | [ClipStore](../Sources/CopyFrostCore/Storage/ClipStore.swift), [CryptoBox](../Sources/CopyFrostCore/Security/CryptoBox.swift) | [storage-arch](components/storage-arch.md) |
| Key in the Keychain, wrapped by the Secure Enclave | [MasterKeyStoreFactory](../Sources/CopyFrostCore/Security/MasterKeyStoreFactory.swift) | [security-arch](components/security-arch.md) |
| Search in memory, with `*` and `?` | [SearchIndex](../Sources/CopyFrostCore/Storage/SearchIndex.swift), [HistoryTextMatch](../Sources/CopyFrostCore/Models/HistoryTextMatch.swift) | [storage-arch](components/storage-arch.md) |
| Pins, numbers 1 to 9 and own order | [HistoryOrder](../Sources/CopyFrostCore/Storage/HistoryOrder.swift) | [local-history](engineering/local-history.md) |
| Expiry by type and by item, limit of items | [Settings](../Sources/CopyFrostCore/Models/Settings.swift), [ClipStore](../Sources/CopyFrostCore/Storage/ClipStore.swift), [HistoryExpiryMaintenance](../Sources/CopyFrostCore/Storage/HistoryExpiryMaintenance.swift) | [local-history](engineering/local-history.md) |
| Clean Up History with a review before deleting | [HistoryCleanup](../Sources/CopyFrostCore/Storage/HistoryCleanup.swift), [HistoryCleanupPane](../Sources/CopyFrostUI/Settings/HistoryCleanupPane.swift) | [ui-design](ui-design.md) |
| Filters and activity sets | [ActivityFilterCatalog](../Sources/CopyFrostCore/Models/ActivityFilterCatalog.swift), [LibrarySettingsPane](../Sources/CopyFrostUI/Settings/LibrarySettingsPane.swift) | [ui-design](ui-design.md) |

## Windows
| Feature | Start reading | More |
|---|---|---|
| History with preview, Space peek or a plain list | [HistoryPanelView](../Sources/CopyFrostUI/Panel/HistoryPanelView.swift), [HistoryPanelViewModel](../Sources/CopyFrostUI/Panel/HistoryPanelViewModel.swift) | [ui-design](ui-design.md) |
| Quick strip with one to four rows | [QuickStripView](../Sources/CopyFrostUI/Panel/QuickStripView.swift) | [ui-design](ui-design.md) |
| Preview of text, Markdown, code, colors and media | [DetailPaneView](../Sources/CopyFrostUI/Panel/DetailPaneView.swift), [MediaPreview](../Sources/CopyFrostUI/Media/MediaPreview.swift) | [ui-design](ui-design.md) |
| Menu with recent items, Pause, Lock and Settings | [MenuBarPopoverContent](../Sources/CopyFrostUI/MenuBar/MenuBarPopoverContent.swift) | [ui-design](ui-design.md) |
| Three icon sets with eleven animated actions | [MenuIconArtwork](../Sources/CopyFrostUI/MenuBar/MenuIconArtwork.swift) | [ui-design](ui-design.md) |
| Setup in seven steps, and the What's New tour | [SetupView](../Sources/CopyFrostUI/Setup/SetupView.swift), [UpdateTour](../Sources/CopyFrostUI/Setup/UpdateTour.swift) | [ui-design](ui-design.md) |
| Appearance, fonts and the buttons on a row | [ViewSettingsControls](../Sources/CopyFrostUI/Settings/ViewSettingsControls.swift), [ViewRowButtonControls](../Sources/CopyFrostUI/Settings/ViewRowButtonControls.swift) | [ui-settings-arch](components/ui-settings-arch.md) |
| Settings with search | [SettingsView](../Sources/CopyFrostUI/Settings/SettingsView.swift), [SettingsSearch](../Sources/CopyFrostUI/Settings/SettingsSearch.swift) | [ui-settings-arch](components/ui-settings-arch.md) |
| Permissions and their real state | [PermissionsViewModel](../Sources/CopyFrostUI/Settings/PermissionsViewModel.swift) | [permission-deferral-arch](components/permission-deferral-arch.md) |
| Start at login | [LoginItemController](../Sources/CopyFrostUI/LoginItem/LoginItemController.swift) | [ui-design](ui-design.md) |
| Twelve languages, English for a text without a translation | [Localizable.xcstrings](../Sources/CopyFrostApp/Resources/Localizable.xcstrings), [check_translations.py](../scripts/check_translations.py) | [localization](engineering/localization.md) |
| A language for CopyFrost alone, in use after a restart | [AppLanguage](../Sources/CopyFrostCore/Models/AppLanguage.swift), [AppLanguageSettings](../Sources/CopyFrostUI/Settings/AppLanguageSettings.swift), [AppDelegate+Restart](../Sources/CopyFrostApp/AppDelegate+Restart.swift) | [ui-settings-arch](components/ui-settings-arch.md) |
| Notices with actions | [NoticeCenter](../Sources/CopyFrostCore/Notifications/NoticeCenter.swift) | [notifications-arch](components/notifications-arch.md) |

## Using an item
| Feature | Start reading | More |
|---|---|---|
| Copy with all formats or as plain text | [PasteCoordinator](../Sources/CopyFrostCore/Security/PasteCoordinator.swift) | [paste-delivery-arch](components/paste-delivery-arch.md) |
| Paste into the active app, off at first | [AutoPaster](../Sources/CopyFrostCore/Security/AutoPaster.swift) | [paste-delivery-arch](components/paste-delivery-arch.md) |
| Edit text, Markdown and code | [PreviewEditor](../Sources/CopyFrostUI/Preview/PreviewEditor.swift), [HistoryEditing](../Sources/CopyFrostCore/Storage/HistoryEditing.swift) | [local-history](engineering/local-history.md) |
| Save to File | [HistoryExportWriter](../Sources/CopyFrostCore/Files/HistoryExportWriter.swift), [HistoryExportPanel](../Sources/CopyFrostUI/Panel/HistoryExportPanel.swift) | [local-history](engineering/local-history.md) |
| Built-in transforms and a review of the result | [TransformEngine](../Sources/CopyFrostCore/Transform/TransformEngine.swift), [ActivityTransformText](../Sources/CopyFrostCore/Transform/ActivityTransformText.swift) | [local-history](engineering/local-history.md) |
| Rules that offer a transform for items of one app | [TransformsSettingsPane](../Sources/CopyFrostUI/Transforms/TransformsSettingsPane.swift) | [ui-design](ui-design.md) |
| Size, media details and a still frame of a video | [ActivityMediaActions](../Sources/CopyFrostUI/Media/ActivityMediaActions.swift) | [specifications](specs) |
| Custom transforms in a separate sandbox | [Service](../Sources/CopyFrostTransformService/Service.swift), [TransformEditor](../Sources/CopyFrostUI/Transforms/TransformEditor.swift) | [signed-build](engineering/signed-build.md) |
| Shortcuts. All but a few fixed ones, such as ⇧⌘S and Esc, can be changed | [ShortcutPreferences](../Sources/CopyFrostCore/Models/ShortcutPreferences.swift), [GlobalHotkey](../Sources/CopyFrostUI/Hotkey/GlobalHotkey.swift) | [ui-design](ui-design.md) |

## Protecting them
| Feature | Start reading | More |
|---|---|---|
| Lock, also after a restart, and auto-lock | [HistorySession](../Sources/CopyFrostCore/Security/HistorySession.swift), [LockView](../Sources/CopyFrostUI/Panel/LockView.swift) | [local-history](engineering/local-history.md) |
| Hidden secrets and Reveal with authentication | [SecretMaskPolicy](../Sources/CopyFrostCore/Security/SecretMaskPolicy.swift), [AuthGate](../Sources/CopyFrostCore/Security/AuthGate.swift) | [security-arch](components/security-arch.md) |
| Move to Secrets and back | [ClipStore](../Sources/CopyFrostCore/Storage/ClipStore.swift), [HistoryEditing](../Sources/CopyFrostCore/Storage/HistoryEditing.swift) | [move-to-secure-arch](components/move-to-secure-arch.md) |
| Windows left out of recordings, masking | [ScreenCaptureExclusion](../Sources/CopyFrostUI/Security/ScreenCaptureExclusion.swift), [ScreenRecordingDetector](../Sources/CopyFrostCore/Security/ScreenRecordingDetector.swift) | [screen-capture-exclusion-arch](components/screen-capture-exclusion-arch.md) |
| Local log without content | [LogStore](../Sources/CopyFrostCore/Logging/LogStore.swift) | [logging-arch](components/logging-arch.md) |

## Features with a build flag
Each flag is a line in `.env`. `debug` puts the feature into Debug builds only, `1` also into Release and `0` into no build.

| Flag | Feature | Release by default |
|---|---|---|
| `COPYFROST_AUTO_PASTE` | Paste into active app | Yes |
| `COPYFROST_NEW_FILTER` | New Filter | No |
| `COPYFROST_NEW_TRANSFORM` | New Transform | No |
| `COPYFROST_LOGS` | Logs page in Settings | No |
| `COPYFROST_FEEDBACK` | Help, Send Feedback | No |
| `COPYFROST_BUG_REPORT` | Help, Report a Bug | No |
| `COPYFROST_FEATURE_REQUEST` | Help, Suggest a Feature | No |
| `COPYFROST_TELEMETRY` | Usage counts on this Mac | Never |
| `COPYFROST_CODE_TOOLS` | Code editor for transforms and filters | Never |

`build_main.py` removes the code of every feature that is off in Release, so `main` holds only what ships. [Build features](engineering/build-features.md) has the rules for a new flag.
