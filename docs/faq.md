# Questions and answers

**More help**:

> [Tutorial](tutorial.md): from the first start to your own shortcuts  
> [Support](../SUPPORT.md): how to report a problem  
> [Privacy policy](../PRIVACY.md): what the app keeps and for how long

## Getting started
**What is CopyFrost?**

A clipboard manager for the Mac. It keeps a history of the text, links, images and files you copy, and finds them again with ⌥⌘V. The history stays on your Mac, its contents are encrypted, and the app makes no network connections.

**How do I see the clipboard history on a Mac?**

On macOS 26 and later, press ⌘Space, then ⌘4. Spotlight shows your recent copies, and may ask for permission the first time. Earlier versions of macOS keep only the last copy. In the Finder, choose **Edit → Show Clipboard** to see it. With CopyFrost, on macOS 15 and later, press ⌥⌘V.

**Can I get back something I copied earlier?**

Only if something saved it at that time, because the clipboard itself holds just the last copy. CopyFrost saves what you copy after you finish or skip the setup. It can't bring back older copies.

**Is CopyFrost open source?**

Yes. The [source code](https://github.com/VirtualVFix/CopyFrost) is public under the GNU GPL v3 or later, and you can [build the app yourself](building.md). The App Store version will come under separate terms.

**Where can I download CopyFrost?**

There is no download yet. The app is planned for the App Store. Until then you can [build it yourself](building.md).

**Which Mac do I need?**

Any Mac with macOS 15 Sequoia or later, with Apple silicon or Intel.

**Which languages does it have?**

English, German, Japanese, French, Spanish, Simplified and Traditional Chinese, Korean, Russian, Italian, Portuguese (Brazil) and Dutch. CopyFrost uses the language of your Mac. To pick another one for CopyFrost alone, open **Settings → General → Setup & files**, choose it under **Language** and click **Restart Now**.

**How do I open the history without the menu?**

Press ⌥⌘V in any app. You can choose another shortcut in **Settings → Keyboard**.

## Copying and pasting
**CopyFrost copies the item but doesn't paste it. Why?**

This is the default. Press ⌘V in the app where you want it. To let CopyFrost press ⌘V for you, open **Settings → General → Menu & paste** and choose **Paste into active app** under **When I pick an item**. Then allow CopyFrost in System Settings → Privacy & Security → Accessibility.

**I turned that on and it still only copies.**

macOS hasn't allowed it yet. Open **Settings → Permissions** and check Accessibility. Until it's allowed, History shows an accessibility sign at the bottom. Point at it to read "Allow Accessibility to paste". A wide window shows the words themselves.

**How do I paste without formatting on a Mac?**

In many apps, ⌥⇧⌘V pastes text in the style of the text around it. From CopyFrost, press ⌥Return instead of Return, or use **Copy as text** in the preview.

**New copies don't appear in History. What can I check?**

1. Setup has to be finished or skipped.
2. The menu must not say **Paused** or **Locked**.
3. The app you copy from must not be in **Settings → Capture → Never capture from these apps**.
4. CopyFrost needs permission to read the clipboard. **Settings → Permissions** shows if it has it, under **Clipboard**.
5. The copy can be too large. The limits are in **Settings → Capture**.

Copies made while CopyFrost was paused or locked are not added later.

**Why are several files copied at once missing?**

CopyFrost skips a copy that holds several items. It would have to merge them into one, and that could lose something without telling you.

## Items that disappear
**An item is gone. What happened?**

Items that aren't pinned expire, except colors, and when History is full the oldest one makes room for a new one. Pin an item to keep it, or change the times in **Settings → Security** and the number of items in **Settings → Capture**.

**A picture or video says "Original unavailable".**

CopyFrost keeps a link to large files and to media files, not a second copy. If the original was moved to another disk, deleted or replaced, the item can't be used. Choose **Locate original…** to look for it. To keep copies of small media files instead, change **Settings → Capture → Proxy copy**.

**How do I delete everything?**

**Settings → Clean Up History** removes the items you choose, or all that aren't pinned. The [privacy policy](../PRIVACY.md) explains how to remove all data of the app.

## Passwords and privacy
**Is a clipboard manager safe for passwords?**

That depends on what it saves. Copies your password manager marks as confidential are never saved by CopyFrost. Keys, card numbers and most random strings of 20 characters or more are hidden, and they leave the history after 10 minutes. Other passwords look like ordinary text, so CopyFrost can miss them. Click the shield to protect one.

**Does CopyFrost send my data anywhere?**

No. It has no account, no sync and no analytics, and it makes no network connections. When you put an ordinary item back on the clipboard, macOS can share it with your other Apple devices through Handoff. CopyFrost asks macOS to keep protected items on your Mac.

**Why isn't a password from my password manager in History?**

Password managers mark such copies as confidential, and CopyFrost never saves them. The common password managers are also in the list of ignored apps.

**Something is hidden, but it isn't a secret.**

CopyFrost recognizes secrets by their form, so a long link or code can look like one. Show it with ⌘R, or choose **Move out of Secrets…** in its menu.

**A secret was saved as ordinary text.**

Keys, card numbers and most random strings of 20 characters or more are hidden, and they leave the history after 10 minutes. Other passwords look like ordinary text, so CopyFrost can miss them. Click the shield (**Move to Secrets**) to protect one, or delete it. If it comes from an app that you don't want in your history, choose **Never capture from** in the menu of the item.

**Is the history encrypted?**

The contents are, with AES-256-GCM and a key in the Keychain of your Mac. Some facts are not encrypted by CopyFrost: the type, time, size and source app of an item, the file name of some items, the settings and the app's log. FileVault protects them while your Mac is off.

**Can other people see my history during a screen share?**

CopyFrost asks macOS to leave its windows out of recordings, but some recorders ignore that. Lock CopyFrost, or use the masking in **Settings → Security → Screen recording**.

## When something goes wrong
**The menu says "History unavailable. Capture stopped."**

Choose **Retry** first. Don't delete the app's files or its entries in the Keychain, because the history can't be read without them. If you built the app yourself, a different signing team can be the reason.

**An item says "Can't read this item".**

Its data is damaged or belongs to another key. You can delete it. The other items are not affected.

**My question isn't here.**

[Support](../SUPPORT.md) explains where to ask. Please never send your own clipboard history.
