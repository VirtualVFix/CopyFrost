# Infra 06 · Paste as a choice, privacy policy and support page

**Track:** Infra  **Order:** 56  **Status:** Design and Swift done 2026-12-26, signed app checks open  **Depends on:** nothing open

> [infra-05](infra-05-appstore-submission-prep.md): The rest of the App Store preparation  
> [paste-delivery-arch](../components/paste-delivery-arch.md): How paste works in the app  
> [PRIVACY.md](../../PRIVACY.md): Privacy policy  
> [SUPPORT.md](../../SUPPORT.md): Support page

Owner decisions of 26 December 2026: automatic paste is off by default, setup offers it, the app gets a privacy policy, and the GitHub project page is the support page.

## Why

- App review has rejected clipboard managers that ask for Accessibility control to paste. Clipbara was accepted after it asked only for permission to send key presses and left paste off by default.
- Reviewers aren't consistent. ClipRaven was rejected with the same narrow permission and shipped only after it removed paste. So the app needs a way to build without it.
- An app that asks for nothing until someone wants the feature is easier to trust.
- App Store Connect needs a privacy policy address and a support address. The policy must also be easy to reach in the app.

## Design

Done in the studio: [Capture step](../ui/studio.html#setup-4), [switch on](../ui/studio.html#setup-delivery), [Review](../ui/studio.html#setup-6), [History](../ui/studio.html#match-history), [Permissions](../ui/studio.html#preferences-permissions-macos), [Help](../ui/studio.html#help-menu) and [About](../ui/studio.html#about). The rules are in the records `app.delivery.paste`, `app.lifecycle.setup`, `ui.security.permissions` and `ui.help.menu`.

```mermaid
flowchart TD
    Pick["Person picks an item"] --> Copy["CopyFrost copies it"]
    Copy --> On{"Paste into active app on?"}
    On -- no --> Manual["Person presses ⌘V"]
    On -- yes --> Allowed{"macOS allows key presses?"}
    Allowed -- no --> Manual
    Allowed -- yes --> Send["CopyFrost presses ⌘V in the last app"]
    Switch["Switch turned on in Settings, or Finish in setup"] --> Ask["macOS asks once"]
```

## Steps in Swift

1. **Default.** Set `autoPasteEnabled` to `false` in `Settings.default`. A saved choice stays as it is. Reset All Settings, damaged settings and settings without the key give off.
2. **Setup.** Replace the menu "Use a saved item" in `SetupPreferences` with the switch "Paste into active app" and the notes from the design. Move "Using saved items" to the top of the Capture step and of its guide in `SetupHelp`, and put its Review line before the History limit.
3. **When to ask.** Ask after Finish with the switch on, and when the switch or the radio button is turned on in Settings. Remove the request from the paste path (`promptForAccessibilityOnce`). A paste without permission still copies and shows the hint in History.
4. **Permission.** Use `CGPreflightPostEventAccess` and `CGRequestPostEventAccess` instead of `AXIsProcessTrusted` and `AXIsProcessTrustedWithOptions`. The app only sends ⌘V and reads nothing from other apps. Check in the signed app that an existing Accessibility grant still counts and which list in System Settings shows the app.
5. **Permissions page.** Show "Not needed" and a disabled Request while the switch is off.
6. **Labels.** The Row buttons table already says Copy. Use the copy icon there, for Copy in the row menu (`RowMenuModel`) and in the preview button, and "Copy on click" in the Layout step while paste is off. In Settings, Keyboard, the heading "Numbered paste" becomes "Numbered copy".
7. **Links.** Add Support and Privacy Policy to Help and Privacy Policy to About. `AboutLinks` already points at `https://github.com/VirtualVFix/CopyFrost`. No build flag, because every build needs them.
8. **Build flag.** Put the paste code behind `COPYFROST_AUTO_PASTE`, included in Debug and Release by default. Without it the app has no switch, no Accessibility row and no key press code. Use it only if review rejects the first upload. Follow the flag rules in [build features](../engineering/build-features.md). The studio already has it: turn off Automatic paste in the build preview. The record `app.build.features` lists what such a build leaves out.
9. **Docs.** Update `paste-delivery-arch.md`, `settings-arch.md`, `ui-settings-arch.md` and `ui-design.md` with the code.

Write the tests first for steps 1, 3 and 4: a new install pastes nothing and asks for nothing, Finish asks once, Skip never asks, a saved "on" survives an update, a refused request still copies, and a build without the flag contains no key press code.

## Steps for the owner

1. Done on 26 December 2026: the public `CopyFrost` repository, with `PRIVACY.md` and `SUPPORT.md` on `main`.
2. Done: Issues are on in that repository.
3. Choose a public contact email that isn't a private address and add it to `SUPPORT.md`. Issues need a GitHub account, and Apple expects an easy way to contact you.
4. Read `PRIVACY.md` and confirm that you agree with every sentence. It is a public promise.

## App Store Connect fields

| Field | Value |
|---|---|
| Privacy Policy URL | `https://github.com/VirtualVFix/CopyFrost/blob/main/PRIVACY.md` |
| Support URL | `https://github.com/VirtualVFix/CopyFrost/blob/main/SUPPORT.md` |
| Marketing URL (optional) | `https://github.com/VirtualVFix/CopyFrost` |
| App Privacy | Data Not Collected. Data that stays on the device doesn't count as collected. |

**Notes for the reviewer (draft):**

```text
CopyFrost is a clipboard history that stays on the Mac. It has no account and
makes no network connections, so no demo login is needed.

By default the app only copies the item you pick, and you paste with Command-V.
"Paste into active app" is optional and off by default. If you turn it on in
setup or in Settings > General > Menu & paste, the app asks for permission to
send key presses (CGRequestPostEventAccess) and sends a single Command-V to the
app you used last. It does not read other apps' windows or keyboard input.
Without the permission every feature still works, and you press Command-V.

To test: finish setup, copy some text, press Option-Command-V, choose the item
and press Command-V in TextEdit.
```

## Open point

Help still has entries that open a "Link coming soon" window: Getting Started, Frequently Asked Questions, Website and Rate on the App Store. Review can reject unfinished content, so a store build needs real pages or no entry. Recommendation: open `docs/tutorial.md` on `main` for Getting Started and `docs/faq.md` for the questions, and hide Website and Rate until they have an address. Both pages exist since 27 December 2026.

## Done when

- The Swift tests above pass in the guest, and the signed app shows the system request only after the switch is turned on.
- Both links open existing public pages from Help, and the policy also from About.
- The policy still matches the app. Check it again before every release that changes storage, permissions or network use.
