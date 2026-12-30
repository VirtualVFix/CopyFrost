# Branches and the check of every commit

**Related**:

> [Delivery](copyfrost-delivery.md): how a package gets into dev  
> [Build features](build-features.md): the flags that decide what a Release build has  
> [Signed build](signed-build.md): how to build and archive the app

The public repository has two branches for the app and one for the website. Everything else stays on your Mac.

## Links
- [scripts/check_commits.py](../../scripts/check_commits.py)
- [scripts/build_main.py](../../scripts/build_main.py)
- [scripts/branch-files.json](../../scripts/branch-files.json)

## What each branch holds
| Branch | Holds | Who writes it |
|---|---|---|
| `dev` | The app, tests, design, specs, work notes and the [source of the website](../../website/README.md) | Accepted packages are merged into it |
| `main` | The app as a Release build ships it: no debug code, no code of features that Release leaves out, no notes about development or AI tools. Its pages are for people who use the app. | Only `build_main.py` |
| `site` | The [website](site.md): its webpages, pictures and films. It shares no history with the other two. A push puts it online. | Only `site.py publish`, after the owner's word |

`scripts/branch-files.json` lists the files and folders each branch may hold. A new top-level file or `docs/` folder needs a line there, or the commit stops. `.github/` is not on the list, because releases are built on the Mac and GitHub runs nothing. Package branches (`claude/<package>`) are never pushed. Curators commit there, and the manager merges each finished change into `dev` and pushes it. [Delivery](copyfrost-delivery.md) has the rules.

## The documents of each branch
| Pages | On `dev` | On `main` |
|---|---|---|
| Readme | `README.md`, for developers | `README.md`, for users, from `docs/release/README.md` |
| Tutorial, answers, build guide, screenshots | `docs/release/docs/` | `docs/` |
| Support, privacy policy, licenses, notice | The same file at the root | The same file at the root |
| [Local history](local-history.md) | With the parts for developers | Without the marked parts |
| Design, specifications, plans, guides, AI workflow | `docs/`, see the [index](../README.md) | Only links to `dev` |

Everything in `docs/release/` goes to the root of `main` and replaces the file of the same name there. Links in those pages are written for their place on `main`, so some of them don't work on `dev`. `test_build_main.py` checks them in their final place, and `test_docs.py` checks the pages of `dev`. A new page needs a line for `main` in `branch-files.json`.

The screenshots are put together from pictures of the real app with made-up records. Take new ones when a shown window changes, and look at them before the commit:

```sh
python3 -B docs/ui/frost/refresh.py readme-shots
python3 -B docs/ui/frost/refresh.py readme
```

## Set up a Mac
1. Use the noreply address of the GitHub account and its exact login name.

   ```sh
   git config user.name LOGIN
   git config user.email ID+LOGIN@users.noreply.github.com
   ```
2. Install the hooks. One time covers every worktree. Run it again after a change to the script, because git runs a copy.

   ```sh
   python3 scripts/check_commits.py install
   ```
3. Store the words that must never be public, one on each line: mail addresses, names of clients and other projects. A line with a slash is a path that must never be in the repository. They go into the login Keychain and nowhere else. A word needs 4 letters or more. This replaces the old list.

   ```sh
   python3 scripts/check_commits.py private < list.txt
   ```

## Commit
Commit with `TZ=UTC git commit ...`. Without it git writes your time zone into the commit, and the hook stops it.

| Moment | What is checked |
|---|---|
| `git commit`, `git merge` | The files that the commit adds, the author and the time zone. AI trailers are removed from the message. |
| `dev`, `main` or `site` moves | Every new commit in full, also after `--no-verify`, a rebase or a reset |
| `git push` | Every commit that GitHub doesn't have yet, again with the private words of today. Only `dev`, `main`, `site` and release tags such as `v1.0` may go out. The first push of a branch takes about a minute. |

A commit stops for:
- a private word or path from the Keychain, the names and home folder of this Mac
- a mail address that isn't a noreply or example one
- a key, a token or a file such as `.env`
- an AI trailer, a link to an AI session, or an AI tool as the author
- an author without the noreply address, or a time zone other than UTC
- a missing or changed `LICENSE`, a license tag other than GPL-3.0, or source code with the header of another license
- the place where a picture or a movie was taken
- a binary file other than a picture or a movie, such as a zip or a PDF, because nobody can read what is in it. The website may have fonts that `branch-files.json` names one by one.
- a merge of a signed tag, because git copies the author of the tag. Merge the commit instead: `git merge 'v1.0^{commit}'`.
- a file that `branch-files.json` doesn't list for the branch
- on `main` and `site`, debug code or a note about development or AI tools

The message names the file, the line and the kind of finding, never the value. A made-up key, address or home path of somebody else passes with `private-data: ok` on its line. Nothing else passes that way.

Keep old paths in `branch-files.json` when a file goes away. The first push of a branch checks every old commit, and those still have the file.

The check reads text. It can't see words drawn in a screenshot, a value split over two lines, or a name that nobody put on the list. Look at new pictures yourself.

The hooks run on your Mac only. GitHub checks nothing here, so a clone without the hooks isn't covered. Turn on **Push protection** in the repository settings and **Block command line pushes that expose my email** in the account settings as a second net.

## Raise the version
```sh
make bump PART=patch
```

| Part | From 0.1.0 (1) |
|---|---|
| `patch` | 0.1.1 (2) |
| `minor` | 0.2.0 (2) |
| `major` | 1.0.0 (2) |
| `0.9.1` | 0.9.1 (2), any exact version that is higher |
| `build` | 0.1.0 (2), for another upload of the same version |

The command changes both `Info.plist` files and adds an empty entry to `release-notes.json`. Write What's New there: the unit tests fail until it has text. The build number never starts again, because App Store Connect takes each number once. Nothing is committed.

`python3 -B scripts/bump_version.py check` says if `dev` is ready. `build_main.py --commit` runs the same check and stops when the two files differ, when What's New is empty or when the version is not newer than the last release tag. Tag the commit on `main` after each release (`v0.9.1`), or the check has nothing to compare with.

## Make a release branch
1. Finish the work on `dev` and raise the version, except for the first release.
2. Look at the files first. This writes them to a new folder.

   ```sh
   python3 scripts/build_main.py --out /path/to/new-folder
   ```
3. Test them in the virtual Mac. `main` has none of the scripts for that, so make a worktree of `dev` and replace `Sources`, `Tests`, `UITestHost`, `Package.swift`, `project.yml` and `Makefile` in it with the new files. Remove what isn't in the new folder.

   ```sh
   python3 -B scripts/guest_check.py unit --tree /path/to/worktree
   python3 -B scripts/guest_check.py products --tree /path/to/worktree
   ```
4. Put them on `main` as one commit named after the version. Nothing is pushed.

   ```sh
   python3 scripts/build_main.py --commit
   ```
5. Build and archive the app from `main`, so the published source and the app are the same.

The script removes `#if DEBUG` code and the code of features that are off in Release. A feature that `.env.example` sets to `1` stays. In other files, mark what `main` must not have:

| Mark | Effect on main |
|---|---|
| `# dev only >>>` to `# <<< dev only` | The lines are left out |
| a line that ends in `# dev only` | The line is left out |
| `# main only: TEXT` | Becomes `TEXT` |

Use `//` in Swift and `<!-- -->` in Markdown. `main` gets its own `AGENTS.md` from [agents-main.md](agents-main.md). It isn't in `docs/release/`, because AI tools would follow it there while they work on `dev`.

## Check a branch by hand
```sh
python3 scripts/check_commits.py branch dev dev
python3 scripts/check_commits.py branch main main
python3 scripts/check_commits.py branch site site
python3 -B scripts/test_check_commits.py
python3 -B scripts/test_build_main.py
python3 -B scripts/test_docs.py
```

`test_check_commits.py` takes about five minutes, so run it in the background. The others are done in under a minute.
