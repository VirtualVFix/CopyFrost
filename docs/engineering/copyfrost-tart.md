# CopyFrost test Mac

Run the Swift package suite, native UI tests, design screenshots and upgrade checks on `copyfrost-mac-test`. Its UI test host has a separate app identity and an in-memory store. A normal UI pass needs just this VM. The launcher always uses headless mode and retains a logged-in desktop inside the guest.

## Normal runs

Use `scripts/guest_check.py` for builds and tests. It queues for the single VM by itself.

| Command | Use |
|---|---|
| `unit --tree DIR --filter REGEX` | Fast package check. `--off COPYFROST_AUTO_PASTE` tests a build without that feature |
| `build --tree DIR` | Build only |
| `ui --tree DIR --only Class[/test]` | Selected native tests |
| `full --tree DIR` | Full check, once per batch |
| `products --tree DIR` | Build and check the unsigned Debug and Release apps without tests, and save both as archives |
| `flags --tree DIR --system swiftpm\|xcode --case NAME` | One feature flag combination built from an empty folder. `scripts/check-build-flags.py` lists the cases and checks what the product contains |
| `status` | Current state |

The manual start, staging and verification steps below describe what a run must satisfy. Follow them for work the tool does not cover: first launch in a clean profile, interactive checks, screenshots and diagnosis.

`scripts/copyfrost-vm` and the commands below call `~/.codex/skills/macos-sandbox/scripts/vm`. Despite the path, Claude sessions use it too. Keep it: it holds the VM slot lock shared with another project.

### When a UI run reports layout cycles
`ui` counts SwiftUI's "cycle detected" messages and names the launch they came from. The tests can still pass, but a cycle can grow into a freeze. Set `AG_PRINT_CYCLES=3` in the launch environment of the failing test: the app's console then names the views in the loop. A known cause is a `.buttonStyle(.link)` button that turns off while it has the keyboard focus. Take the focus away first, as `CleanupSelectionBar.press` does.

### When movie tests time out
After a long uptime the guest's virtual video device can stop answering. Every program that opens a movie then waits 15 seconds, and `CN83MediaActionTests.testChosenMovieTimeProducesOneDecodablePNGAtDisplaySize` fails with "unavailable" after about 30 seconds. `HistoryPanelSmokeTests.testProxyMenuRendersPhotoAndMovieThumbnails` fails on the movie row. Check it with Apple's `avconvert` on any system movie: a `sample` of it stands in `VTParavirtualizationIsRunningInGuest`. Stop the guest, start it again and repeat the test. Don't raise the deadline in the app.

## Recreate the test Mac if it is missing
The guest is the clean base plus one folder, `/Users/admin/copyfrost-job`. A saved copy of that folder is in `~/projects/CopyFrost-archive/test-mac/`: XcodeGen, offline Git copies of the dependencies, their Git configuration and the marker that `guest_check.py` looks for.

1. Check that the base is stopped, the VM slot is free and about 50 GB of disk is left. Then clone it. Without a name, `create` takes the clean base.

   ```sh
   vm="$HOME/.codex/skills/macos-sandbox/scripts/vm"
   "$vm" list
   df -h /System/Volumes/Data
   "$vm" create copyfrost-mac-test
   scripts/copyfrost-vm start
   ```
2. Copy the folder into the guest. Compare the checksum first.

   ```sh
   cd ~/projects/CopyFrost-archive/test-mac && shasum -a 256 -c copyfrost-job-deps.sha256
   tart="$HOME/.local/share/macos-sandbox/tart.app/Contents/MacOS/tart"
   "$tart" exec -i copyfrost-mac-test /bin/zsh -c 'umask 077; mkdir -p ~/copyfrost-job/work ~/copyfrost-job/trees ~/copyfrost-job/results; tar -xzf - -C ~/copyfrost-job' < copyfrost-job-deps.tar.gz
   ```
3. Check the tools. The last working guest had macOS 15.7.7 and Xcode 26.3 with Swift 6.2.4.

   ```sh
   "$tart" exec copyfrost-mac-test /bin/zsh -c 'sw_vers -productVersion; xcodebuild -version; cat ~/copyfrost-job/marker'
   ```
4. Run a small check, then stop the guest. macOS may ask for permission to control the test host on the first UI run. Allow it inside the guest only.

   ```sh
   cd ~/projects/CopyFrost
   python3 -B scripts/guest_check.py unit --tree . --filter ReleaseNotesTests
   scripts/copyfrost-vm stop
   ```

A new version of GRDB, KeyboardShortcuts or XcodeGen needs new copies in that folder. After such a change, save it again to `test-mac` with a new checksum. If the base is missing too, the macos-sandbox skill says how to get one, and Xcode has to be installed in it before cloning.

## Recreate the optional UI guest only for first launch

The disposable `copyfrost-mac-ui` clone was removed on 20 December 2026 after the test evidence was saved. Leave it absent between jobs. Recreate it only when a test needs the **real app** in a clean macOS profile, for example to verify first launch and setup without disturbing the primary guest’s existing history and Keychain. An empty test folder or another build of the app does not reset a user profile.

If an unsigned build asks for a password to read an old vault, preserve the vault and verify the recovery path. Never enter a password or automatically trust a rebuilt binary. A new clone can exercise first launch. It cannot prove a signed upgrade preserves access to the existing vault.

For an authorized clean-profile check, confirm free space, an available shared slot, a stopped clean template and no existing `copyfrost-mac-ui` machine. If a VM with that name already exists, preserve its state and verify its ownership before use.

```sh
vm="$HOME/.codex/skills/macos-sandbox/scripts/vm"
"$vm" list
df -h /System/Volumes/Data
"$vm" status mac-base
"$vm" create copyfrost-mac-ui --from-base mac-base
scripts/copyfrost-vm status ui
scripts/copyfrost-vm start ui
```

The create command clones the stopped shared template. It leaves the template and all other project guests stopped. Use the launcher to start only the clone. In the isolation checks below set `guest=copyfrost-mac-ui`, omit the default start command and confirm the desktop, no default routes and no shares before staging any inputs. Recheck any guest-only permission prompts against the current authorization. Never replace a pinned SSH identity or change host permissions.

On completion, export and verify the sanitized evidence, quit the test app and use `scripts/copyfrost-vm stop ui` followed by `scripts/copyfrost-vm status ui`. The clone is no longer pristine after a product run. Follow the macos-sandbox removal procedure for the named stopped clone when authorized. Never remove the primary test guest or shared template as part of this cleanup.

## Host preparation

The manager checks the assignment, candidate and existing sessions. Use the single-VM lock, one heavy build and the guest's own Xcode. Leave the base pristine and other project guests alone. Inventory does not grant permission to start a VM.

```sh
"$HOME/.codex/skills/macos-sandbox/scripts/vm" list
scripts/copyfrost-vm status
df -h /System/Volumes/Data
```

For an authorized job with the slot free, record that you are starting the stopped guest. A busy result (75) defers the job. Preserve a pre-existing owner's running guest.

```sh
scripts/copyfrost-vm start
tart="$HOME/.local/share/macos-sandbox/tart.app/Contents/MacOS/tart"
guest=copyfrost-mac-test
"$tart" exec "$guest" /usr/bin/true
"$tart" exec "$guest" /usr/bin/stat -f %Su /dev/console
"$tart" exec "$guest" /sbin/route -n get default
"$tart" exec "$guest" /sbin/route -n get -inet6 default
"$tart" exec "$guest" /usr/sbin/scutil --nwi
"$tart" exec "$guest" /sbin/mount
"$tart" exec "$guest" /bin/df -h /System/Volumes/Data
```

Check the route commands individually. Both should report no applicable route. A transport failure proves nothing. Verify the isolated NIC, absence of host shares and disabled clipboard, audio and USB. Confirm a guest console user and WindowServer for UI. If either network path or account isolation is uncertain, do not transfer. Check free space rather than assuming capacity from the 50 GB logical disk.

## Snapshot and dependency preparation

- Use the exact reviewed candidate, including new files needed by tests. A dirty working tree cannot be labeled with an unchanged HEAD. For uncommitted inputs record a private snapshot digest and file manifest, with the appropriate comparison base. Check filenames, modes, links, dependency code, build phases, tests and scripts. Refuse unexpected paths. Stage `Sources`, `Tests`, `UITestHost`, `UITests`, `LICENSE`, `Package.swift`, `project.yml`, the native test scripts and the reviewed lockfile. Include XcodeGen’s matching `share/xcodegen/SettingPresets` tree alongside its `bin` directory. Include other inputs only when the change needs them.
- Use a private, fresh guest directory. Verify first transfer with a harmless fixture and a SHA-256 comparison. Transfer a reviewed archive over `tart exec -i`. Verify the received bytes, then compare the extracted file IDs and modes. Never share a host folder, clipboard, socket, `.git`, home, signing material, `.env` or unrelated archive. Do not execute returned code on the host.
- Keep the audited package pins and their Git trees available offline. Include GRDB's SQLiteLib submodule even when linking the ordinary SQLite product. Reuse job-scoped, verified file URL mirrors with `-scmProvider system`. Never enable the default Tart network for a missing package. Compare the resolved lockfile and checked-out revisions for both SwiftPM and Xcode.
- Keep SwiftPM and Xcode build directories guest-local. For a warm iteration, reuse a stable source path only after the previous test has ended and evidence has been saved. Reconcile removed files, dependency hashes and all new input files. Verify a fresh independent snapshot at candidate freeze. No concurrent writers in a running job.

## Reuse the reviewed guest setup

For a new snapshot, run the staging command in the source checkout. Without an argument it prints the selected file names and SHA-256 values for review. It includes uncommitted source and tests, rejects links and unexpected file types and leaves the VM stopped. Keep the output and manifest in a private host job directory. Choose an unused archive name.

```sh
umask 077
job=$(mktemp -d)
python3 -I -B scripts/stage-guest.py > "$job/expected.sha256"
python3 -I -B scripts/stage-guest.py "$job/candidate.tar.gz"
tar -xOzf "$job/candidate.tar.gz" inputs.sha256 | cmp "$job/expected.sha256" -
```

Inspect the selected inputs and compare both the manifest and archive digest on transfer. After isolation checks, use `tart exec -i` to feed the archive over stdin into a new guest-local folder. Extract it under the private guest job directory `$G`. Verify `shasum -a 256 -c inputs.sha256` before running anything. The archive contains only inputs for the product and tests. The offline mirrors, Git configuration and verified XcodeGen distribution are separate prerequisites.

Inside the verified guest, use `$G/offline.gitconfig` with the reviewed mirrors, `$G/bin/xcodegen` and `$G/share/xcodegen/SettingPresets`. From the extracted source directory, run one of these commands. The first is for iteration, the second includes everything from the first plus both app builds and the native test. Keep CopyFrost closed during the native test. When using the UI clone substitute `copyfrost-mac-ui` for the opt-in below.

```sh
TEST_RUNNER_COPYFROST_UI_GUEST=copyfrost-mac-test /usr/bin/python3 -I -B scripts/verify-guest.py "$G"
TEST_RUNNER_COPYFROST_UI_GUEST=copyfrost-mac-test /usr/bin/python3 -I -B scripts/verify-guest.py "$G" --full
```

The command checks the virtual hardware, console user, route results, mounts, manifest and resolved revisions. It prints durations and test counts. Each run keeps its logs in a new private `checks.*` directory in the guest. The full pass checks both architectures, the XPC bundle and requested service entitlements, the assembled resources, the absence of the private JavaScript watchdog, Debug usage controls and launch switches, and the named XCUITest. Run the [extended selection](copyfrost-tests.md#visual-fixtures) as a separate desktop check. Compare the printed manifest against the host digest. These checks complement the manager's guest identity and isolation checks.

The manifest includes the Makefile, project generator and [bundle checker](../../scripts/check-transform-app.py) with its synthetic tests. The full guest run checks the result parser and the checker using synthetic metadata. Keep signing identities, private configuration and production profiles off the test VM. The [signed-build steps](signed-build.md) apply separately on a provisioned Mac.

## Guest test order

Use the package root in the guest. The example uses a previously prepared offline package configuration. Select only real tests for the assigned feature. Treat zero selected tests as missing evidence.

```sh
swift package resolve --force-resolved-versions
swift test list
swift test --disable-automatic-resolution --jobs 2 --filter 'PasteCoordinatorTests|HistoryQueryPasteRequestTests'
swift build --disable-automatic-resolution --jobs 2
swift test --disable-automatic-resolution --jobs 2
swift test -c release --disable-automatic-resolution --jobs 2
```

For the wrapper, generate from `project.yml` with the verified XcodeGen binary and place the same reviewed lockfile in the generated workspace’s shared SwiftPM directory. In zsh, set `G` to the absolute private guest job directory.

```sh
xcodegen generate
mkdir -p CopyFrost.xcodeproj/project.xcworkspace/xcshareddata/swiftpm
cp Package.resolved CopyFrost.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved
xc=( -project CopyFrost.xcodeproj -scheme CopyFrost -derivedDataPath "$G/dd"
     -scmProvider system -disableAutomaticPackageResolution
     -onlyUsePackageVersionsFromResolvedFile -skipPackageUpdates -jobs 2
     -destination 'generic/platform=macOS' CODE_SIGNING_ALLOWED=NO )
xcodebuild "${xc[@]}" -configuration Debug build
xcodebuild "${xc[@]}" -configuration Release build
exe="$G/dd/Build/Products/Release/CopyFrost.app/Contents/MacOS/CopyFrost"
lipo "$exe" -verify_arch arm64 x86_64
```

Run the [native fixture](copyfrost-tests.md) in the same isolated guest when practical. A passing fixture checks the production views against synthetic data. Launch the shipping app separately for capture start, Keychain and clipboard acceptance. Inspect Release symbols for private APIs, effective bundle resources and debug-only flags. Keep unsigned builds distinct from signed sandbox and hardware results.

## Native checks

Use a dedicated **guest** account and synthetic fixtures. A fresh task directory does not reset macOS defaults, permissions, history or Keychain state. Detect existing app state before launch. Reserve a separate clean profile for first-run checks. Never discard unknown state, change the host's permissions or approve new system prompts without authorization.

1. Launch the Debug bundle inside the guest. Use `open -n "$G/dd/Build/Products/Debug/CopyFrost.app" --args -CopyFrostDebugAllowScreenCapture YES` only for synthetic visual evidence. Verify the process, status item, real screen dimensions and labels before input. Use the guest's Accessibility tree or guest System Events, then window screenshots. Do not hard-code screen coordinates from another run.
2. Compare the approved [single page](../ui/initial-design.html#swift-review/latest) and [implementation notes](../ui/swift-review-notes.md) to actual windows. Preserve older screenshots as dated baselines. Check empty, populated and filtered history, peek, strip, actions, all relevant settings and notices. Use both appearances. Verify arrow selection, keyboard focus, literal search, quick numbers, Escape and plain/full paste. Never send text into an unknown target.
3. On the guest board, check normal text, all three excluded markers, URL representation, image-only and mixed formats, source exclusion, pause/resume, expiry, pin, manual protection, lock, cancelled authentication and relaunch. Check both the resulting content state and UI without logging payloads. Validate the highest-risk transitions again after integration.
4. Check the actual capture policy on a fresh process with every override absent. Recording tools and supported OS versions need their own evidence. Keep permanent Keychain migration, successful authentication, VoiceOver, login item, signed folder grants, notarization and external distribution separate from offline Debug results.

## Cleanup

Quit only instances started for this job. Restore guest appearance and temporary preferences. Verify no app process and no persistent capture override. Save a [sanitized receipt](../prompts/copyfrost-delivery.md), including exact input, counts, exit codes, reviewed screenshots and remaining limitations. Stop an owned guest even on test failure. Do not force-stop, resize or delete a VM without authorization.

```sh
scripts/copyfrost-vm stop
scripts/copyfrost-vm status
"$HOME/.codex/skills/macos-sandbox/scripts/vm" list
```

Record `stopped` only after observing it. This releases the shared slot for other projects.
