# CopyFrost tutorial

**More help**:

> [Questions and answers](faq.md): short answers to common questions  
> [README](../README.md): what CopyFrost is, with screenshots  
> [Support](../SUPPORT.md): how to report a problem

This guide takes you from the first start to your own shortcuts. It takes about ten minutes. Shortcuts are the defaults, and you can change them in **Settings → Keyboard**.

## 1. Set up the app
CopyFrost opens its setup the first time you start it. It has seven steps:

| Step | What you choose |
|---|---|
| Activities | What you use the clipboard for, such as code, writing or design. This suggests filters and transforms. |
| Filters | The filters above your history |
| Transforms | The format changes you want close at hand |
| Layout | How History opens, and the icon in the menu bar |
| Capture | Which media to keep, and if CopyFrost pastes for you |
| Privacy | When History locks, and how secrets and screen recordings are handled |
| Review | A summary, and the switch for starting CopyFrost at login, which is on |

Choose **Finish setup** at the end. **Skip setup** starts with the default choices instead: it leaves out what you chose in the guide and doesn't start CopyFrost at login. CopyFrost saves nothing before you do one or the other. If you close the window instead, choose **Continue setup** in the menu later.

You can change every choice later in Settings, or open the setup again with **Set Up CopyFrost…** in the menu.

> macOS may ask if CopyFrost can read the clipboard. It needs this to save new copies.

## 2. Copy something and find it again
1. Copy a few things in other apps: a sentence, a link, a picture.
2. Press **⌥⌘V**. History opens with the newest copies. Pinned items come first.
3. Type a word to search. CopyFrost looks in the text of your items, in file names and in app names.
4. Select an item with **↑** and **↓**, then press **Return**. The item is on the clipboard again.
5. Go to your document and press **⌘V**.

| Key | What it does |
|---|---|
| Return | Copy the selected item |
| ⌥Return | Copy it as plain text |
| ⌘1 to ⌘9 | Copy one of the nine numbered items |
| ⌘F | Go back to the search field |
| ⌘. | Open the menu of the item |

In a search `*` stands for any text and `?` for one character. A search with one of them has to match the whole text, so use `*invoice*` to find the word anywhere.

Two things a search doesn't find. A hidden item comes up only for the name of its app, and never with `*` or `?`. And when one of your words has just one or two letters, CopyFrost looks only at the beginning of each item.

## 3. Let CopyFrost paste for you
CopyFrost only copies the item you choose, and you press ⌘V. To skip that step:

1. Open **Settings → General → Menu & paste**. Under **When I pick an item**, choose **Paste into active app**.
2. macOS asks for the Accessibility permission. Allow CopyFrost in System Settings.

From now on, choosing an item pastes it into the app you came from. The buttons say **Paste** instead of **Copy**.

## 4. Choose how History looks
**Settings → View** has four ways to open History:

| View | Good for |
|---|---|
| Side preview | Reading an item beside the list. This is the default. |
| Space peek | A narrow window. Click an item, or move to it, to open it in place. |
| List only | A plain list. Press Space when you want to see an item. |
| Quick strip | Cards in one to four rows. Click a card to copy it, or press Space to look at it first. **Full history** opens the list. |

You can resize the History window from every edge, the Quick strip only from the left or right. The line between the list and the preview moves too.

## 5. Use the menu
Click the CopyFrost icon in the menu bar. You see five items, the pinned ones first and then the newest, with buttons to copy, pin, protect or delete them. **Settings → General → Menu & paste** changes the number, from 0 to 15.

Below the items:

- **Pause** stops saving new copies until you choose **Resume**. Your history stays available.
- **Lock** hides the history and stops saving until you unlock it with Touch ID or your Mac password.
- **Capture media** turns saving of images, videos and audio on or off.

Nothing you copy while CopyFrost is paused or locked is added later.

## 6. Keep, sort and delete
- **Pin** an item with **⌘P**. Pinned items stay at the top and don't expire.
- **Move** an item by dragging it, or with ⌥↑ and ⌥↓.
- **Delete** an item with **⌫**. CopyFrost asks first.
- **Set expiration** in the menu of an item gives it a time of its own.

While the cursor is in the search field, ⌫ and the ⌥ arrows change your search text. Click the item first.

Items that aren't pinned expire, except colors. Text, code and data go after seven days, links and files after 30 days, images, videos and audio after 24 hours, and secrets after 10 minutes. Something that is hidden only to be careful, such as a long link, keeps the time of its own type. Change this in **Settings → Security → Expiration by type**.

History keeps 25 items plus your pins. When it's full, the oldest item makes room for the new one. Change the number in **Settings → Capture → History size**.

To delete many items at once, open **Settings → Clean Up History**. You can filter by time, type, app or text, and you see the list before anything is deleted.

## 7. Narrow the list with filters
The filters above the list show one kind of item, such as Links, Images or Code. A filter with nothing to show is hidden.

The button on the left of the filters switches between **activity sets**. Each one has filters and transforms for one kind of work: Code, AI & prompts, Documents, Writing, Data, Design, Video, Audio, Media, or the Basic set. You can build your own selection in **Settings → Filters**.

## 8. Change an item with a transform
A transform makes a new version of a copy:

1. Select an item and choose **Transform**.
2. Pick one, for example **Strip rich text (plain text)**, **JSON pretty-print** or **Sort lines**.
3. Look at the original and the result, then copy or paste the result.

Your saved item doesn't change unless you choose **Replace item…** and confirm it. **⌥⌘Return** repeats the last transform. The transforms are listed in **Settings → Transforms**, where you can also pin the ones you like.

## 9. Edit an item or save it to a file
- The pencil in the preview edits text, Markdown and code. ⌘S saves and ⌘Z undoes a change.
- **Save to File…** in the menu of an item, or **⇧⌘S**, saves it as a file. Choose the folder and the usual text format in **Settings → General → Save to File**.

Large files, and images, videos and audio files you copy in Finder, are kept as a **proxy**. That is a link to the original, not a second copy. If you delete the original, the item can't be used anymore. **Go to Folder** shows the original in Finder. You can change this in **Settings → Capture → Proxy copy**.

## 10. Protect secrets
Keys, card numbers and most random strings of 20 characters or more are hidden, and they leave the history after 10 minutes. You find them under **Secrets**. You see dots, and the last characters if you keep the default mask.

- **⌘R** or the eye shows a hidden item. macOS can ask who you are.
- The shield, **Move to Secrets**, protects any other item.
- **Settings → Security** sets the mask, when History locks and what happens during a screen recording.
- **⌃⌥⌘L** locks CopyFrost at once, from any app.

Copies that an app marks as confidential, as password managers do, are never saved. Neither are copies from the apps in **Settings → Capture → Never capture from these apps**. To add an app, choose **+ Add app…** there, or **Never capture from** in the menu of one of its items.

Other passwords look like ordinary text, so CopyFrost can miss them. Click the shield to protect one. Some recorders can still show the windows of CopyFrost. Pause saving, or lock the app, when you need to be sure.

## 11. Save new files from a folder
CopyFrost can watch a folder and add new pictures or videos to your history, for example the folder of your screenshots:

1. Open **Settings → Capture** and turn on **Watch folders for images** or **Watch folders for videos**.
2. Choose the folder. CopyFrost reads only the folders you choose.

Files that are already there are not added. **Search text in new images** in the same place lets you find a picture by the words in it. The text is read on your Mac.

## All shortcuts
| Shortcut | What it does |
|---|---|
| ⌥⌘V | Open History, from any app |
| ⌃⌥⌘L | Lock CopyFrost, from any app |
| ↑ ↓ | Select an item |
| Return | Copy or paste the item |
| ⌥Return | The same as plain text |
| ⌘1 to ⌘9 | Copy or paste a numbered item |
| ⌥⌘1 to ⌥⌘9 | The same as plain text |
| ⌥⌘Return | Repeat the last transform |
| Space | Open or close an item in the list, when the side preview is off and the search field is empty |
| ⌘F | Search |
| ⌘P | Pin or unpin |
| ⌘R | Show a hidden item |
| ⌘. | Open the menu of the item |
| ⌥↑ ⌥↓ | Move the item, when the cursor isn't in the search field |
| ⌫ | Delete the item, when the cursor isn't in the search field |
| ⇧⌘S | Save the item to a file |
