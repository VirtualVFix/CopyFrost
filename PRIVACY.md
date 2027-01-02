# CopyFrost privacy policy

Effective 1 January 2027. This policy covers the CopyFrost app for Mac from the App Store and Release builds made from this repository.

> [SUPPORT.md](SUPPORT.md): How to get help  
> [docs/engineering/local-history.md](docs/engineering/local-history.md): Technical details of the local history

**CopyFrost collects no data.** Your clipboard history stays on your Mac. The app has no account, no analytics, no ads and no sync, and it makes no network connections. The developer can't see what you copy, and nothing is shared with or sold to anyone.

## What CopyFrost keeps on your Mac

| What | Details |
|---|---|
| Copies | Text, links, images, videos, audio and files that you copy after setup, within the limits you choose. For large files and media the app can keep a link to the original instead of a copy. |
| Facts about a copy | Its type, time, size and expiration, the app it came from and, for some items, a file name. |
| Settings | Your choices, custom filters and transforms, shortcuts, ignored apps and permission to read folders you selected. |
| A local log | Times and types of app events, such as an error or a notice, without the contents of your copies. |

- The contents of copies are encrypted with AES-256-GCM. The key is stored in the Keychain and doesn't leave your Mac.
- The facts about a copy, the settings and the log aren't encrypted by CopyFrost. Other protections of your Mac, such as FileVault, still apply to them.
- Search, detection of secrets and personal details, and reading text in images all run on your Mac.

## What CopyFrost skips

- Nothing is saved before you finish or skip setup, while you pause saving, or while the app is locked.
- Copies that an app marks as concealed, temporary or automatically generated are skipped. Password managers use these marks.
- Copies from ignored apps are skipped. The list starts with common password managers, and you can change it.

Detection isn't perfect. An app can leave out the marks, and CopyFrost can miss a secret. Pause saving or add the app to the ignored apps when you need to be sure.

## Permissions

| Permission | Why | Required |
|---|---|---|
| Clipboard | To save new copies. macOS can ask you about it. | Yes, for new copies |
| Accessibility | To press ⌘V for you after you pick an item. **Paste into active app** is off until you turn it on, and CopyFrost doesn't read other apps' windows or your typing. | No |
| Screen Recording | To notice some screen recorders and hide your items. CopyFrost doesn't record the screen. | No |
| Files and folders | To save a file where you choose, or to watch a folder you selected for new images and videos. | No |

You can take back a permission at any time in System Settings → Privacy & Security.

## How long data stays and how to delete it

- Items that aren't pinned expire, except colors, which start at Never. Secrets start at 10 minutes, images, videos and audio at 24 hours, text at seven days, links and files at 30 days. You can change these times, also to Never. Pinned items stay until you delete or unpin them.
- Delete a single item in History, or several in **Settings → Clean Up History**.
- Deleting the app may leave its data on your Mac. To remove everything, quit CopyFrost and delete the folder `~/Library/Containers/ai.copyfrost.CopyFrost`. The encryption key stays in the Keychain and is of no use without that folder.
- Time Machine and other backup tools can include the app's folder. Those copies follow the rules of your backup tool.

## When data leaves the app

Data leaves CopyFrost only when you or macOS move it:

- When you copy or paste an item, macOS and the other app receive it. With Handoff turned on, macOS can offer an ordinary copy to your other Apple devices. CopyFrost asks macOS to keep protected items on your Mac.
- When you save an item or the log as a file, that file is yours to manage.
- When you open a link, such as Support, your browser opens the website and that website's privacy policy applies.
- If you share analytics with app developers in macOS, Apple can send the developer crash reports. Apple's privacy policy covers this.

## The website

The CopyFrost website sets no cookies and loads nothing from other servers. GitHub, which hosts it, logs the IP addresses of visitors.

The page changes with the seasons. Your browser keeps the last seasons that you saw and when they began and ended, so your next visit goes on from there. This stays in your browser and is sent nowhere. It's gone when you delete the data of the website.

## Children

CopyFrost collects no data from anyone, including children.

## Changes and contact

Changes to this policy appear on this page with a new date, and the history of the page shows every earlier version. If a later version of the app starts to collect data, this policy will say so before that version ships.

Questions about privacy: see [SUPPORT.md](SUPPORT.md).
